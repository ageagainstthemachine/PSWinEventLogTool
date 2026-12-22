#Runs the Pester tests. Real event log exports are only tested when elevated.
param (
    [switch] $RequireElevated,
    #Which test files to run, so that files can run side by side
    [string] $Filter = '*.Tests.ps1'
)
$ErrorActionPreference = 'Stop'
Import-Module Pester -MinimumVersion 6.0

$identity = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
$elevated = $identity.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if ($RequireElevated -and -not $elevated)
{
    throw 'These tests must run elevated.'
}

$config = New-PesterConfiguration
$config.Run.Path = @(Get-ChildItem (Join-Path (Split-Path -Parent $PSScriptRoot) 'tests') -Filter $Filter | ForEach-Object { $_.FullName })
$config.Run.Throw = $true
#Not used here, and its shared registry key makes simultaneous runs collide
$config.TestRegistry.Enabled = $false
$config.Output.Verbosity = 'Detailed'
if (-not $elevated)
{
    Write-Host 'Not elevated: skipping tests that export real event logs.'
    $config.Filter.ExcludeTag = 'Elevated'
}
Write-Host "PowerShell $($PSVersionTable.PSVersion)"
Invoke-Pester -Configuration $config
