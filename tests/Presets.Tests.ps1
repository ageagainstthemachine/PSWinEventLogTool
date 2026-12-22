BeforeAll { . (Join-Path $PSScriptRoot 'TestHelpers.ps1') }

Describe 'Presets' {
    BeforeEach { $script:folder = Initialize-ToolFolder }
    AfterEach { Clear-ToolFolder $folder }

    It '<Name> exports <Logs>' -ForEach @(
        @{ Name = 'Crash'; Logs = 'System', 'Application'; Id = 6008 }
        @{ Name = 'Logons'; Logs = @('Security'); Id = 4625 }
        @{ Name = 'PowerShell'; Logs = 'Windows PowerShell', 'Microsoft-Windows-PowerShell/Operational' }
    ) {
        $run = Invoke-Tool $folder "-Preset $Name -Last 1 -Unit Days"
        $run.ExitCode | Should -Be 0
        @($run.Calls | ForEach-Object { $_.Split('|')[1] }) | Should -Be $Logs
        $run.Calls[0] | Should -Match 'timediff'
        if ($Id) { $run.Calls[0] | Should -Match "EventID=$Id\b" } else { $run.Calls[0] | Should -Not -Match 'EventID' }
        $run.Summary.Selection.Preset | Should -Be $Name
    }

    It 'rejects "<Arguments>"' -ForEach @(
        @{ Arguments = '-Preset Crash -LogName System' }
        @{ Arguments = '-Preset Crash -EventId 1' }
        @{ Arguments = '-Preset Crash -Level Error' }
    ) {
        $run = Invoke-Tool $folder $Arguments
        $run.ExitCode | Should -Be 1
        $run.Calls.Count | Should -Be 0
    }

    It 'has a crash query Windows accepts' {
        (Invoke-Tool $folder '-Preset Crash -Last 30 -Unit Days' -Real).ExitCode | Should -Be 0
    }
}

Describe 'Presets on real protected logs' -Tag 'Elevated' {
    BeforeEach { $script:folder = Initialize-ToolFolder }
    AfterEach { Clear-ToolFolder $folder }

    It 'exports logons with a CSV copy' {
        $run = Invoke-Tool $folder '-Preset Logons -Last 1 -Unit Hours -Csv' -Real
        $run.ExitCode | Should -Be 0
        $rows = @(Get-ZipText $run.Zips[0].FullName 'Security_Last_1_Hours_Filtered.csv' | ConvertFrom-Csv)
        $rows.Count | Should -BeGreaterThan 0
        $rows.Count | Should -Be $run.Summary.Logs[0].Events
    }
}
