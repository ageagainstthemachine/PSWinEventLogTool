#Runs PSScriptAnalyzer over the repository and fails on any finding
#Requires -Modules PSScriptAnalyzer
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$findings = @(Invoke-ScriptAnalyzer -Path $root -Recurse -Settings (Join-Path $root 'PSScriptAnalyzerSettings.psd1'))
if ($findings.Count -gt 0)
{
    $findings | Format-Table -AutoSize RuleName, Severity, ScriptName, Line, Message | Out-String -Width 200 | Write-Host
    throw "PSScriptAnalyzer reported $($findings.Count) finding(s)."
}
Write-Host 'PSScriptAnalyzer: no findings.'
