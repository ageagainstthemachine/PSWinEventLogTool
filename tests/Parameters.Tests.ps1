BeforeAll { . (Join-Path $PSScriptRoot 'TestHelpers.ps1') }

Describe 'Named parameters' {
    BeforeEach { $script:folder = Initialize-ToolFolder }
    AfterEach { Remove-Item $folder -Recurse -Force }

    It 'builds the query and file name for "<Arguments>"' -ForEach @(
        @{ Arguments = '-LogName Security -Last 2 -Unit Hours'; File = 'Security_Last_2_Hours.evtx'
            Query = '*[System[TimeCreated[timediff(@SystemTime) <=7200000]]]' }
        @{ Arguments = '-LogName System -Level Error,Critical'; File = 'System_All_Filtered.evtx'
            Query = '*[System[(Level=2 or Level=1)]]' }
        @{ Arguments = '-LogName System -Level Information -EventId 7036'; File = 'System_All_Filtered.evtx'
            Query = '*[System[(Level=4 or Level=0) and (EventID=7036)]]' }
        @{ Arguments = '-LogName System -EventId 0'; File = 'System_All_Filtered.evtx'
            Query = '*[System[(EventID=0)]]' }
        #What "powershell -File" passes for a list
        @{ Arguments = '-LogName Security -EventId "4624,4625"'; File = 'Security_All_Filtered.evtx'
            Query = '*[System[(EventID=4624 or EventID=4625)]]' }
        @{ Arguments = '-LogName System -StartTime "2026-01-31T14:00:00Z" -EndTime "2026-01-31T15:00:00Z"'; File = 'System_From_*_To_*.evtx'
            Query = "*[System[TimeCreated[@SystemTime>='2026-01-31T14:00:00.000Z' and @SystemTime<='2026-01-31T15:00:00.000Z']]]" }
    ) {
        $run = Invoke-Tool $folder $Arguments
        $run.ExitCode | Should -Be 0
        $run.Calls[0].Split('|')[2] | Should -Be "/q:$Query"
        $run.Entries[0] | Should -BeLike $File
    }

    It 'exports several logs, including names with a slash' {
        $run = Invoke-Tool $folder '-LogName Setup,"Microsoft-Windows-PowerShell/Operational"'
        $run.Entries | Should -Be @('Microsoft-Windows-PowerShell-Operational_All.evtx', 'Setup_All.evtx')
    }

    It 'expands All without duplicates' {
        (Invoke-Tool $folder '-LogName All,System').Calls.Count | Should -Be 3
    }

    It 'creates the output folder and returns the archive path' {
        $run = Invoke-Tool $folder "-LogName System -OutputPath '$folder\new folder\[x]'"
        $run.ExitCode | Should -Be 0
        $zip = @(Get-ChildItem -LiteralPath "$folder\new folder\[x]")
        $zip.Count | Should -Be 1
        $run.Output.Split("`n") | Should -Contain $zip[0].FullName
        $run.Zips.Count | Should -Be 0
    }

    It 'rejects "<Arguments>"' -ForEach @(
        @{ Arguments = '-Last 2 -Unit Hours' }
        @{ Arguments = '-LogName System -Last 2' }
        @{ Arguments = '-LogName System -Unit Hours' }
        @{ Arguments = '-LogName System -Last 0 -Unit Hours' }
        @{ Arguments = '-LogName System -Last 1 -Unit Hours -EndTime 2026-01-01' }
        @{ Arguments = '-LogName System -StartTime 2026-01-02 -EndTime 2026-01-01' }
        @{ Arguments = '-LogName System -EventId abc' }
        @{ Arguments = '-LogName System -Level Loud' }
        @{ Arguments = '-LogName System -param_time_unit 5' }
    ) {
        $run = Invoke-Tool $folder $Arguments
        $run.Output | Should -Match 'ERROR: '
        $run.ExitCode | Should -Be 1
        $run.Calls.Count | Should -Be 0
    }

    It 'explains how to fix access denied' {
        $run = Invoke-Tool $folder '-LogName Security' -FailLog 'Security'
        $run.Output | Should -Match 'elevated PowerShell'
        $run.ExitCode | Should -Be 2
    }

    It 'fails instead of looping when it cannot prompt' {
        $run = Invoke-Tool $folder -Setup 'function global:Read-Host { throw "no console" }'
        $run.ExitCode | Should -Be 1
    }
}

Describe 'Real exports without elevation' {
    BeforeEach { $script:folder = Initialize-ToolFolder }
    AfterEach { Remove-Item $folder -Recurse -Force }

    It 'has a query Windows accepts: "<Arguments>"' -ForEach @(
        @{ Arguments = '-LogName Application -Last 30 -Unit Days -Level Error,Warning,Information -EventId 1000,1001,16384' }
        @{ Arguments = '-LogName Application -StartTime 2026-01-01 -EndTime 2026-01-02' }
    ) {
        $run = Invoke-Tool $folder $Arguments -Real
        $run.ExitCode | Should -Be 0
        $run.Entries.Count | Should -Be 1
    }

    It 'fails for a log that does not exist' {
        $run = Invoke-Tool $folder '-LogName No-Such-Log' -Real
        $run.ExitCode | Should -Be 2
        $run.Zips.Count | Should -Be 0
    }
}
