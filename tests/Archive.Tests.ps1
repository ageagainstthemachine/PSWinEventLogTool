BeforeAll { . (Join-Path $PSScriptRoot 'TestHelpers.ps1') }

Describe 'ContinueOnError' {
    BeforeEach { $script:folder = Initialize-ToolFolder }
    AfterEach { Clear-ToolFolder $folder }

    It 'archives the logs that worked and returns 4' {
        $run = Invoke-Tool $folder '-LogName All -ContinueOnError' -FailLog 'Security'
        $run.ExitCode | Should -Be 4
        $run.Entries | Should -Be @('Application_All.evtx', 'System_All.evtx')
        $run.Output | Should -Match 'WITHOUT: the Security log'
        $run.Output | Should -Not -Match 'Complete!'
        $run.Output.Split("`n") | Should -Contain $run.Zips[0].FullName
        $security = $run.Summary.Logs | Where-Object { $_.Log -eq 'Security' }
        $security.Error | Should -Match 'Access was denied'
        $security.File | Should -BeNullOrEmpty
    }

    It 'fails without an archive when every log fails' {
        $run = Invoke-Tool $folder '-LogName System,Security -ContinueOnError' -FailLog 'System', 'Security'
        $run.ExitCode | Should -Be 2
        $run.Zips.Count | Should -Be 0
        @(Get-ChildItem $folder | Where-Object { $_.PSIsContainer }).Count | Should -Be 0
    }

    It 'returns 0 when nothing fails' {
        (Invoke-Tool $folder '-LogName All -ContinueOnError').ExitCode | Should -Be 0
    }

    It 'still opens the menus on its own' {
        $run = Invoke-Tool $folder '-ContinueOnError -IncludeComputerName' -Answers '4', '5', '1' -FailLog 'System'
        $run.ExitCode | Should -Be 4
        $run.Entries.Count | Should -Be 2
    }
}

Describe 'Archive name and summary' {
    BeforeEach { $script:folder = Initialize-ToolFolder }
    AfterEach { Clear-ToolFolder $folder }

    It 'only includes the computer name when asked' {
        $run = Invoke-Tool $folder '-LogName System -IncludeComputerName'
        $run.Zips[0].Name | Should -Match "^Windows_Event_Log_Export_$([regex]::Escape($env:COMPUTERNAME))_\d{8}-\d{9}\.zip$"
        Remove-Item $run.Zips[0].FullName
        (Invoke-Tool $folder '-LogName System').Zips[0].Name | Should -Match '^Windows_Event_Log_Export_\d{8}-\d{9}\.zip$'
    }

    It 'describes the selection' {
        $run = Invoke-Tool $folder '-LogName System -Last 2 -Unit Hours -Level Error -EventId 41'
        $run.Summary.ComputerName | Should -Be $env:COMPUTERNAME
        $run.Summary.ToolVersion | Should -Match '^\d+\.\d+\.\d+$'
        $run.Summary.Windows | Should -Match 'Windows'
        $run.Summary.UtcOffset | Should -Match '^[+-]\d\d:\d\d$'
        $run.Summary.Selection.Last | Should -Be '2 Hours'
        $run.Summary.Selection.EventIds | Should -Be @(41)
        $run.Summary.Selection.Levels | Should -Be @('Error')
        "/q:$($run.Summary.Selection.Query)" | Should -Be $run.Calls[0].Split('|')[2]
        @($run.Summary.Logs).Count | Should -Be 1
    }

    It 'still exports when Windows details and event counts are unavailable' {
        $run = Invoke-Tool $folder '-LogName System' -Setup 'function global:Get-CimInstance { throw "WMI is broken" }'
        $run.ExitCode | Should -Be 0
        $run.Summary.Windows | Should -Match 'Windows'
        $run.Summary.Logs[0].Events | Should -BeNullOrEmpty
    }

    It 'has the right event count, size and hash for a real log' {
        $run = Invoke-Tool $folder '-LogName Application -Last 30 -Unit Days' -Real
        $run.ExitCode | Should -Be 0
        @(Get-ChildItem $folder | Where-Object { $_.PSIsContainer }).Count | Should -Be 0
        [IO.Compression.ZipFile]::ExtractToDirectory($run.Zips[0].FullName, "$folder\out")
        $log = $run.Summary.Logs[0]
        $file = Get-Item "$folder\out\$($log.File)"
        $log.SizeBytes | Should -Be $file.Length
        $log.Sha256 | Should -Be (Get-FileHash $file.FullName -Algorithm SHA256).Hash
        $log.Events | Should -BeGreaterThan 0
        #Count in another process: on some systems, Get-WinEvent keeps the file open until its process ends
        $count = & (Get-Process -Id $PID).Path -NoProfile -Command "@(Get-WinEvent -Path '$($file.FullName)').Count"
        $log.Events | Should -Be $count
    }
}
