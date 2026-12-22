BeforeAll { . (Join-Path $PSScriptRoot 'TestHelpers.ps1') }

Describe 'Menus' {
    BeforeEach { $script:folder = Initialize-ToolFolder }
    AfterEach { Remove-Item $folder -Recurse -Force }

    It 'exports a preset' {
        $run = Invoke-Tool $folder -Answers '5', '2', '3', '7', '1'
        $run.Summary.Selection.Preset | Should -Be 'Logons'
        $run.Summary.Selection.Last | Should -Be '7 Days'
    }

    It 'asks again for a log that does not exist' {
        $run = Invoke-Tool $folder -Answers '6', '', 'No-Such-Log', 'Setup, Microsoft-Windows-PowerShell/Operational', '5', '1'
        $run.Output | Should -Match 'There is no log named: No-Such-Log'
        $run.Entries | Should -Be @('Microsoft-Windows-PowerShell-Operational_All.evtx', 'Setup_All.evtx')
    }

    It 'asks again until the date range is valid' {
        $answers = '2', '6', '', '', '2026-01-02', '2026-01-01', 'yesterday', '2026-01-31 14:00', '2026-01-31 15:00', '1'
        $run = Invoke-Tool $folder -Answers $answers
        $run.ExitCode | Should -Be 0
        $run.Entries | Should -Be @('System_From_20260131-140000_To_20260131-150000.evtx')
    }

    It 'accepts a range without an end' {
        $run = Invoke-Tool $folder -Answers '2', '6', '2026-01-31', '', '1'
        $run.Entries | Should -Be @('System_From_20260131-000000.evtx')
    }

    It 'adds filters, asking again after a mistake' {
        $run = Invoke-Tool $folder -Answers '2', '5', '2', 'Loud', 'error,Critical', '3', 'x', '41, 1001', '1'
        $run.Calls[0] | Should -Match ([regex]::Escape('(Level=2 or Level=1) and (EventID=41 or EventID=1001)'))
    }

    It 'removes a filter with a blank answer' {
        $run = Invoke-Tool $folder -Answers '2', '5', '3', '41', '3', '', '1'
        $run.Entries | Should -Be @('System_All.evtx')
    }

    It 'turns the CSV copy on and off' {
        (Invoke-Tool $folder -Answers '2', '5', '4', '1').Output | Should -Match 'Creating a CSV copy'
        (Invoke-Tool $folder -Answers '2', '5', '4', '4', '1').Output | Should -Not -Match 'Creating a CSV copy'
    }

    It 'exits from every menu without exporting' -ForEach @(
        @{ Answers = @('7') }, @{ Answers = '5', '4' }, @{ Answers = '1', '7' }, @{ Answers = '1', '5', '5' }
    ) {
        $run = Invoke-Tool $folder -Answers $Answers
        $run.ExitCode | Should -Be 0
        $run.Calls.Count | Should -Be 0
    }
}
