BeforeAll { . (Join-Path $PSScriptRoot 'TestHelpers.ps1') }

Describe 'Input handling' {
    BeforeEach { $script:folder = Initialize-ToolFolder }
    AfterEach { Remove-Item $folder -Recurse -Force }

    It 'rejects "<Arguments>" without opening a menu' -ForEach @(
        @{ Arguments = '-param_evt_log 9 -param_time_unit 1 -param_time_how_much 5' }
        @{ Arguments = '-param_evt_log 1 -param_time_unit 6 -param_time_how_much 5' }
        @{ Arguments = '-param_evt_log 1 -param_time_unit 1' }
        @{ Arguments = '-param_evt_log 1 -param_time_unit 1 -param_time_how_much -3' }
        @{ Arguments = '-param_evt_log 1' }
        @{ Arguments = '-param_time_unit 5' }
    ) {
        $run = Invoke-Tool $folder $Arguments
        $run.Output | Should -Not -Match 'UNEXPECTED PROMPT'
        $run.Output | Should -Match 'ERROR: -param_'
        $run.ExitCode | Should -Be 1
        $run.Calls.Count | Should -Be 0
    }

    It 'asks again until the amount is a whole number of 1 or more' {
        $run = Invoke-Tool $folder -Answers '1', '1', '', '0', '-5', 'abc', '10', '1'
        $run.ExitCode | Should -Be 0
        $run.Entries | Should -Be @('Application_Last_10_Minutes.evtx')
    }

    It 'includes the unit in automated file names' {
        $run = Invoke-Tool $folder '-param_evt_log 4 -param_time_unit 3 -param_time_how_much 2'
        $run.Entries | Should -Be @('Application_Last_2_Days.evtx', 'Security_Last_2_Days.evtx', 'System_Last_2_Days.evtx')
    }

    It 'uses a fixed-width timestamp' {
        $run = Invoke-Tool $folder '-param_evt_log 1 -param_time_unit 5' -Setup @'
function global:Get-Date { param($Format) $d = [datetime]'2023-01-02T03:04:05.006'; if ($Format) { $d.ToString($Format) } else { $d } }
'@
        $run.Zips[0].Name | Should -Be 'Windows_Event_Log_Export_20230102-030405006.zip'
    }
}

Describe 'Launcher' -Tag 'Elevated' {
    BeforeEach {
        $script:folder = Join-Path (Initialize-ToolFolder) 'with space (x86)'
        $null = New-Item -ItemType Directory $folder
        $root = Split-Path -Parent $PSScriptRoot
        Copy-Item (Join-Path $root 'PSWinEventLogTool.ps1'), (Join-Path $root 'Launch-PSWinEventLogTool.cmd') $folder
        $script:launcher = Join-Path $folder 'Launch-PSWinEventLogTool.cmd'
    }
    AfterEach { Remove-Item (Split-Path -Parent $folder) -Recurse -Force }

    It 'passes arguments on and returns success' {
        $null = & $launcher -param_evt_log 1 -param_time_unit 2 -param_time_how_much 1
        $LASTEXITCODE | Should -Be 0
        @(Get-ChildItem $folder -Filter *.zip).Count | Should -Be 1
    }

    It 'returns the exit code of a failed run' {
        $null = & $launcher -param_evt_log 9
        $LASTEXITCODE | Should -Be 1
        @(Get-ChildItem $folder -Filter *.zip).Count | Should -Be 0
    }
}
