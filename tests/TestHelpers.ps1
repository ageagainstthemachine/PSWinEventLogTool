#Runs the real script in a child process, from its own temporary folder.
#By default wevtutil and the console prompts are replaced by stand-ins, so no admin rights are needed.

function Initialize-ToolFolder
{
    $folder = Join-Path ([IO.Path]::GetTempPath()) ('pswel-' + [guid]::NewGuid().ToString('N'))
    $null = New-Item -ItemType Directory -Path $folder
    $folder
}

#Windows can hold a file open for a moment after it was used, so try for up to 10 seconds
function Clear-ToolFolder
{
    param ([string] $Folder)
    for ($attempt = 1; $attempt -le 20; $attempt++)
    {
        try { Remove-Item -LiteralPath $Folder -Recurse -Force -ErrorAction Stop; return }
        catch { if ($attempt -eq 20) { throw }; Start-Sleep -Milliseconds 500 }
    }
}

function Invoke-Tool
{
    param (
        [Parameter(Mandatory = $true)] [string] $Folder,
        [string] $Arguments = '',
        #Answers for Read-Host, in order. Asking for more than this is an error.
        [string[]] $Answers = @(),
        #Logs whose export should fail
        [string[]] $FailLog = @(),
        #Script text to run in the child before the tool, for extra stand-ins
        [string] $Setup = '',
        [switch] $Real
    )

    $source = Join-Path (Split-Path -Parent $PSScriptRoot) 'PSWinEventLogTool.ps1'
    $script = Join-Path $Folder 'PSWinEventLogTool.ps1'
    $callFile = Join-Path $Folder 'calls.txt'
    $driver = Join-Path $Folder 'driver.ps1'

    if ($Real)
    {
        Copy-Item $source $script
        $body = "& '$script' $Arguments`r`nexit `$LASTEXITCODE"
    }
    else
    {
        Copy-Item $source $script
        $quote = { param($items) '@(' + ((@($items) | Where-Object { $_ -ne $null } | ForEach-Object { "'$_'" }) -join ',') + ')' }
        $body = @"
`$global:answers = New-Object System.Collections.Queue
$(& $quote $Answers) | ForEach-Object { `$global:answers.Enqueue(`$_) }
`$global:failLogs = $(& $quote $FailLog)
function global:Clear-Host { }
function global:Pause { }
function global:Read-Host
{
    if (`$global:answers.Count -eq 0) { [Console]::Out.WriteLine('UNEXPECTED PROMPT'); [Environment]::Exit(99) }
    `$global:answers.Dequeue()
}
function global:wevtutil
{
    Add-Content '$callFile' (`$args -join '|')
    `$target = @(`$args | Where-Object { `$_ -like '*.evtx' })[-1]
    if (`$global:failLogs -contains `$args[1]) { `$global:LASTEXITCODE = 5; return }
    if (Test-Path -LiteralPath `$target) { `$global:LASTEXITCODE = 80; return }
    Set-Content -LiteralPath `$target ('fake export of ' + `$args[1])
    `$global:LASTEXITCODE = 0
}
$Setup
& '$script' $Arguments
exit `$LASTEXITCODE
"@
    }
    Set-Content $driver $body

    #The tool may write to stderr. That is output to check, not a reason to stop.
    $ErrorActionPreference = 'Continue'
    $engine = (Get-Process -Id $PID).Path
    $output = & $engine -NoProfile -NonInteractive -ExecutionPolicy Bypass -File $driver 2>&1 | ForEach-Object { "$_" }
    $exitCode = $LASTEXITCODE

    $calls = @()
    if (Test-Path $callFile) { $calls = @(Get-Content $callFile) }
    $zips = @(Get-ChildItem $Folder -Filter *.zip)
    New-Object PSObject -Property @{
        ExitCode = $exitCode
        Output   = $output -join "`n"
        Calls    = $calls
        Zips     = $zips
        #The exported logs. The summary file is in every archive, so it is returned separately.
        Entries  = @($zips | ForEach-Object { Get-ZipEntryName $_.FullName } | Where-Object { $_ -ne 'Export_Summary.json' })
        Summary  = $(if ($zips.Count -eq 1) { Get-ZipText $zips[0].FullName 'Export_Summary.json' | ConvertFrom-Json })
    }
}

function Get-ZipText
{
    param ([string] $Path, [string] $Entry)
    $zip = [IO.Compression.ZipFile]::OpenRead($Path)
    try
    {
        $reader = New-Object IO.StreamReader ($zip.GetEntry($Entry).Open())
        $reader.ReadToEnd()
        $reader.Dispose()
    }
    finally { $zip.Dispose() }
}

function Get-ZipEntryName
{
    param ([string] $Path)
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    $zip = [IO.Compression.ZipFile]::OpenRead($Path)
    try { $zip.Entries | ForEach-Object { $_.FullName } | Sort-Object } finally { $zip.Dispose() }
}

#Get one function out of the script, to test it directly
function Get-ToolFunction
{
    param ([string] $Name)
    $source = Join-Path (Split-Path -Parent $PSScriptRoot) 'PSWinEventLogTool.ps1'
    $ast = [Management.Automation.Language.Parser]::ParseFile($source, [ref] $null, [ref] $null)
    $functions = $ast.FindAll({ param($node) $node -is [Management.Automation.Language.FunctionDefinitionAst] }, $true)
    $found = $functions | Where-Object { $_.Name -eq $Name }
    [scriptblock]::Create($found.Extent.Text)
}
