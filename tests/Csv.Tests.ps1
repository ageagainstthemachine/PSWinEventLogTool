BeforeAll { . (Join-Path $PSScriptRoot 'TestHelpers.ps1') }

Describe 'CSV copies' {
    BeforeEach { $script:folder = Initialize-ToolFolder }
    AfterEach { Remove-Item $folder -Recurse -Force }

    It 'has one row for each event of a real log' {
        $run = Invoke-Tool $folder '-LogName Application -Last 30 -Unit Days -Level Critical,Error -Csv' -Real
        $run.ExitCode | Should -Be 0
        $csv = Get-ZipText $run.Zips[0].FullName 'Application_Last_30_Days_Filtered.csv'
        $rows = @($csv | ConvertFrom-Csv)
        $rows.Count | Should -Be $run.Summary.Logs[0].Events
        ($csv -split "`n")[0] | Should -Match 'TimeUtc.*Level.*EventId.*Source.*Message'
        @($rows | Where-Object { 'Critical', 'Error' -notcontains $_.Level }).Count | Should -Be 0
        @($rows | Where-Object { $_.TimeUtc -notmatch '^\d{4}-\d\d-\d\dT[\d:.]+Z$' }).Count | Should -Be 0
    }

    It 'still has column names when there are no events' {
        $run = Invoke-Tool $folder '-LogName Application -EventId 64999 -Csv' -Real
        $run.ExitCode | Should -Be 0
        Get-ZipText $run.Zips[0].FullName 'Application_All_Filtered.csv' | Should -Match 'TimeUtc'
    }

    It 'keeps the log and returns 4 when the CSV copy fails' {
        #The stand-in's exports are not real logs, so they cannot be read
        $run = Invoke-Tool $folder '-LogName System -Csv'
        $run.ExitCode | Should -Be 4
        $run.Entries | Should -Be @('System_All.evtx')
        $run.Output | Should -Match 'WITHOUT: the CSV copy of System'
        $run.Summary.Logs[0].CsvError | Should -Match 'Could not create the CSV copy'
    }

    It 'makes <Text> safe for spreadsheets' -ForEach @(
        @{ Text = '=cmd|calc'; Safe = "'=cmd|calc" }
        @{ Text = '  @SUM(1)'; Safe = "'  @SUM(1)" }
        @{ Text = '+1'; Safe = "'+1" }
        @{ Text = '-1'; Safe = "'-1" }
        @{ Text = 'The service stopped = ok'; Safe = 'The service stopped = ok' }
    ) {
        . (Get-ToolFunction 'Protect-CsvText')
        Protect-CsvText $Text | Should -Be $Safe
    }
}
