#Builds the release files into dist: the zip, its checksum and the release notes.
#The version comes from the script itself, and CHANGELOG.md must have a section for it.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$dist = Join-Path $root 'dist'

$found = Select-String -Path (Join-Path $root 'PSWinEventLogTool.ps1') -Pattern '^Version: (\d+\.\d+\.\d+)$'
if (@($found).Count -ne 1) { throw 'PSWinEventLogTool.ps1 must have exactly one line like "Version: 1.2.3".' }
$version = $found.Matches[0].Groups[1].Value

#The notes are everything between this version's heading and the next one
$changelog = (Get-Content (Join-Path $root 'CHANGELOG.md')) -join "`n"
$section = [regex]::Match($changelog, "(?ms)^## \[$([regex]::Escape($version))\][^\n]*\n(.*?)(?=^## \[|\z)")
$notes = $section.Groups[1].Value.Trim()
if (-not $notes) { throw "CHANGELOG.md needs a section with notes for version $version." }

if (Test-Path $dist) { Remove-Item $dist -Recurse -Force }
$name = "PSWinEventLogTool-$version"
$staging = Join-Path $dist $name
$null = New-Item -ItemType Directory -Path $staging
foreach ($item in 'PSWinEventLogTool.ps1', 'Launch-PSWinEventLogTool.cmd', 'README.md', 'CHANGELOG.md', 'LICENSE', 'CONTRIBUTING.md', 'SECURITY.md', 'docs')
{
    Copy-Item (Join-Path $root $item) $staging -Recurse
}
$zip = Join-Path $dist "$name.zip"
Compress-Archive -Path $staging -DestinationPath $zip
Remove-Item $staging -Recurse -Force

$hash = (Get-FileHash $zip -Algorithm SHA256).Hash.ToLowerInvariant()
Set-Content (Join-Path $dist 'SHA256SUMS.txt') "$hash  $name.zip"
Set-Content (Join-Path $dist 'notes.md') $notes
Set-Content (Join-Path $dist 'version.txt') $version
Write-Host "Built $name.zip ($hash)"
