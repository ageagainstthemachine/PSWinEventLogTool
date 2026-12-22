BeforeAll { . (Join-Path $PSScriptRoot 'TestHelpers.ps1') }

Describe 'Exports' {
    BeforeEach { $script:folder = Initialize-ToolFolder }
    AfterEach { Remove-Item $folder -Recurse -Force }

    It 'exports <Log> for the last 15 minutes' -ForEach @(
        @{ Choice = 1; Log = 'Application' }
        @{ Choice = 2; Log = 'System' }
        @{ Choice = 3; Log = 'Security' }
    ) {
        $run = Invoke-Tool $folder "-param_evt_log $Choice -param_time_unit 1 -param_time_how_much 15"
        $run.Calls.Count | Should -Be 1
        $run.Calls[0] | Should -BeLike "epl|$Log|*"
        $run.Calls[0].Contains('*[System[TimeCreated[timediff(@SystemTime) <=900000]]]') | Should -BeTrue
        $run.Entries.Count | Should -Be 1
        $run.Entries[0] | Should -BeLike "${Log}_Last_15_*.evtx"
    }

    It 'exports <Log> for all time' -ForEach @(
        @{ Choice = 1; Log = 'Application' }
        @{ Choice = 2; Log = 'System' }
        @{ Choice = 3; Log = 'Security' }
    ) {
        $run = Invoke-Tool $folder "-param_evt_log $Choice -param_time_unit 5"
        $run.Entries | Should -Be @("${Log}_All.evtx")
    }

    It 'exports all three logs' {
        $run = Invoke-Tool $folder '-param_evt_log 4 -param_time_unit 5'
        $run.Entries | Should -Be @('Application_All.evtx', 'Security_All.evtx', 'System_All.evtx')
    }

    It 'converts <Amount> of unit <Unit> to <Ms> ms' -ForEach @(
        @{ Unit = 1; Amount = 1; Ms = 60000 }
        @{ Unit = 2; Amount = 2; Ms = 7200000 }
        @{ Unit = 3; Amount = 3; Ms = 259200000 }
        @{ Unit = 4; Amount = 1; Ms = 604800000 }
        #These do not fit in an Int32
        @{ Unit = 3; Amount = 25; Ms = 2160000000 }
        @{ Unit = 4; Amount = 4; Ms = 2419200000 }
        @{ Unit = 4; Amount = 520; Ms = 314496000000 }
    ) {
        $run = Invoke-Tool $folder "-param_evt_log 1 -param_time_unit $Unit -param_time_how_much $Amount"
        $run.Calls[0].Contains("<=$Ms]") | Should -BeTrue
    }

    It 'exports through the menus' {
        $run = Invoke-Tool $folder -Answers '1', '2', '3', '1'
        $run.Entries | Should -Be @('Application_Last_3_Hours.evtx')
    }
}

Describe 'Real exports' -Tag 'Elevated' {
    BeforeEach { $script:folder = Initialize-ToolFolder }
    AfterEach { Remove-Item $folder -Recurse -Force }

    It 'exports all logs from this machine' {
        $run = Invoke-Tool $folder '-param_evt_log 4 -param_time_unit 2 -param_time_how_much 1' -Real
        $run.ExitCode | Should -Be 0
        $run.Entries.Count | Should -Be 3
    }
}
