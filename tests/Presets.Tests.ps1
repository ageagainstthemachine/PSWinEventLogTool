BeforeAll { . (Join-Path $PSScriptRoot 'TestHelpers.ps1') }

Describe 'Presets' {
    BeforeEach { $script:folder = Initialize-ToolFolder }
    AfterEach { Remove-Item $folder -Recurse -Force }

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
