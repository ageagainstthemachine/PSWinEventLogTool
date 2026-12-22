BeforeAll { . (Join-Path $PSScriptRoot 'TestHelpers.ps1') }

Describe 'Export safety' {
    BeforeEach { $script:folder = Initialize-ToolFolder }
    AfterEach { Clear-ToolFolder $folder }

    It 'leaves existing .evtx files alone and out of the archive' {
        Set-Content (Join-Path $folder 'mine.evtx') 'keep me'
        Set-Content (Join-Path $folder 'Application_All.evtx') 'from an earlier run'
        $run = Invoke-Tool $folder '-param_evt_log 1 -param_time_unit 5'
        $run.ExitCode | Should -Be 0
        $run.Entries | Should -Be @('Application_All.evtx')
        Get-Content (Join-Path $folder 'mine.evtx') | Should -Be 'keep me'
        Get-Content (Join-Path $folder 'Application_All.evtx') | Should -Be 'from an earlier run'
    }

    It 'removes its working folder after success' {
        $null = Invoke-Tool $folder '-param_evt_log 4 -param_time_unit 5'
        @(Get-ChildItem $folder | Where-Object { $_.PSIsContainer }).Count | Should -Be 0
    }

    It 'fails without an archive when an export fails' {
        $run = Invoke-Tool $folder '-param_evt_log 4 -param_time_unit 5' -FailLog 'Security'
        $run.ExitCode | Should -Be 2
        $run.Output | Should -Match 'Could not export the Security log'
        $run.Output | Should -Not -Match 'Complete!'
        $run.Zips.Count | Should -Be 0
        @(Get-ChildItem $folder | Where-Object { $_.PSIsContainer }).Count | Should -Be 0
    }

    It 'keeps the exported logs when compression fails' {
        #An export that is still locked cannot be zipped
        $lock = 'function global:Out-Host { process { } end { $global:lock = [IO.File]::Open((Get-ChildItem "' + $folder + '" -Recurse -Filter Application_All.evtx).FullName, "Open", "ReadWrite", "None") } }'
        $run = Invoke-Tool $folder '-param_evt_log 1 -param_time_unit 5' -Setup $lock
        $run.ExitCode | Should -Be 3
        $run.Output | Should -Match 'Could not create the archive'
        @(Get-ChildItem $folder -Recurse -Filter 'Application_All.evtx').Count | Should -Be 1
    }

    It 'still succeeds, with a warning, when the temporary folder cannot be deleted' {
        #Others may read this file, so it can be zipped, but it cannot be deleted
        $lock = 'function global:Out-Host { process { } end { $global:lock = [IO.File]::Open((Get-ChildItem "' + $folder + '" -Recurse -Filter System_All.evtx).FullName, "Open", "Read", "Read") } }'
        $run = Invoke-Tool $folder '-LogName System' -Setup $lock
        $run.ExitCode | Should -Be 0
        $run.Entries | Should -Be @('System_All.evtx')
        $run.Output | Should -Match 'Could not delete the temporary folder'
    }

    It 'does not wait for wevtutil processes started by other programs' {
        $setup = 'function global:Get-Process { "wevtutil" }; function global:Start-Sleep { [Environment]::Exit(98) }'
        $run = Invoke-Tool $folder '-param_evt_log 1 -param_time_unit 5' -Setup $setup
        $run.ExitCode | Should -Be 0
        $run.Entries | Should -Be @('Application_All.evtx')
    }
}
