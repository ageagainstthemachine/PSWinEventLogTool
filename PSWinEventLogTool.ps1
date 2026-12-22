<#
.SYNOPSIS
Exports Windows event logs and compresses them into a zip file.

.DESCRIPTION
Run without parameters to choose the logs and time range from menus, or use parameters to automate it.
Everything is exported with wevtutil, which is built into Windows.

The Security log, and some others, can only be exported from an elevated PowerShell.

The archive is named Windows_Event_Log_Export_<timestamp>.zip and its path is written to the pipeline.
It includes Export_Summary.json, which describes the machine, the selection and each exported log.

Exit codes: 0 = success, 1 = invalid input or setup problem, 2 = a log could not be exported,
3 = the archive could not be created, 4 = the archive was created but some logs are missing from it.

.PARAMETER LogName
One or more logs to export, such as Security or "Microsoft-Windows-PowerShell/Operational".
All means Application, System and Security.

.PARAMETER Last
Export only the last so many minutes, hours, days or weeks. Needs -Unit.

.PARAMETER Unit
The unit for -Last: Minutes, Hours, Days or Weeks.

.PARAMETER StartTime
Export only events from this local time on. Use a format like "2026-01-31 14:00".

.PARAMETER EndTime
Export only events up to this local time. Use a format like "2026-01-31 15:00".

.PARAMETER EventId
Export only events with these IDs.

.PARAMETER Level
Export only events with these levels: Critical, Error, Warning, Information or Verbose.

.PARAMETER OutputPath
The folder for the archive. It is created if needed. The default is the folder this script is in.

.PARAMETER ContinueOnError
If a log cannot be exported, still archive the others. The exit code is then 4.

.PARAMETER IncludeComputerName
Put the computer's name in the archive's name.

.PARAMETER param_evt_log
Older numbered form of -LogName: 1 = Application, 2 = System, 3 = Security, 4 = all three.

.PARAMETER param_time_unit
Older numbered form of -Unit: 1 = minutes, 2 = hours, 3 = days, 4 = weeks, 5 = all time.

.PARAMETER param_time_how_much
Older form of -Last.

.EXAMPLE
.\PSWinEventLogTool.ps1
Choose what to export from menus.

.EXAMPLE
.\PSWinEventLogTool.ps1 -LogName All -Last 2 -Unit Hours
Export the last two hours of the Application, System and Security logs.

.EXAMPLE
.\PSWinEventLogTool.ps1 -LogName Security -EventId 4624,4625 -StartTime "2026-01-31 14:00" -OutputPath D:\Exports
Export logons and failed logons since a point in time to another folder.

.NOTES
Author: Julian McConnell
Version: 1.1.0
License: LGPL-2.1

.LINK
https://github.com/ageagainstthemachine/PSWinEventLogTool
#>

#Requires -Version 3.0

[CmdletBinding(PositionalBinding = $false)]
param (
    #These lists are text because "powershell -File" passes 1,2 as a single value. They are split and checked below.
    [string[]] $LogName,
    [int] $Last,
    [ValidateSet('Minutes', 'Hours', 'Days', 'Weeks')] [string] $Unit,
    [datetime] $StartTime,
    [datetime] $EndTime,
    [string[]] $EventId,
    [string[]] $Level,
    [string] $OutputPath,
    [switch] $ContinueOnError,
    [switch] $IncludeComputerName,

    [int] $param_evt_log,
    [int] $param_time_unit,
    [int] $param_time_how_much
)

$ErrorActionPreference = 'Stop'

$standardLogs = @('Application', 'System', 'Security')
$timeUnits = @('Minutes', 'Hours', 'Days', 'Weeks')
$invariant = [Globalization.CultureInfo]::InvariantCulture

#Stop with an error message and a failing exit code
function Exit-WithError ([string] $Message, [int] $ExitCode = 1)
{
    Write-Host "ERROR: $Message" -ForegroundColor Red
    exit $ExitCode
}

#Show a menu until a valid number is chosen. The last option always exits the script.
function Read-MenuChoice ([string] $Question, [string[]] $Options)
{
    Clear-Host
    Write-Host $Question
    for ($i = 1; $i -le $Options.Count; $i++)
    {
        Write-Host "Press $i For $($Options[$i - 1])"
    }
    Write-Host "Press $($Options.Count + 1) To Exit Script"

    $choice = Read-WholeNumber 'Please type a selection...' ($Options.Count + 1)
    if ($choice -gt $Options.Count) { exit 0 }
    $choice
}

#Ask until the answer is a whole number from 1 to the maximum
function Read-WholeNumber ([string] $Prompt, [int] $Maximum = [int]::MaxValue)
{
    $number = 0
    while (-not [int]::TryParse((Read-Host $Prompt), [ref] $number) -or $number -lt 1 -or $number -gt $Maximum)
    {
        if ($Maximum -eq [int]::MaxValue) { Write-Host 'Please enter a whole number of 1 or more.' }
        else { Write-Host "Please enter a number from 1 to $Maximum." }
    }
    $number
}

#Turn 'a,b','c' into 'a','b','c' without blanks or duplicates
function Split-List ([string[]] $Items)
{
    $Items | ForEach-Object { $_ -split ',' } | ForEach-Object { $_.Trim() } | Where-Object { $_ } | Select-Object -Unique
}

function Get-RangeInMillisecond ([int] $Amount, [string] $UnitName)
{
    #Int64, because an Int32 overflows after about 24.8 days
    [int64] $minutes = @{ Minutes = 1; Hours = 60; Days = 1440; Weeks = 10080 }[$UnitName]
    $minutes * 60000 * $Amount
}

function Format-QueryTime ([datetime] $Time)
{
    $Time.ToUniversalTime().ToString("yyyy-MM-dd'T'HH:mm:ss.fff'Z'", $invariant)
}

#Build the event log query (XPath). Returns nothing if everything should be exported.
function Get-EventQuery ($Selection)
{
    $conditions = @()

    if ($Selection.Levels)
    {
        #Like Event Viewer, count events without a level (0) as Information
        $numbers = @{ Critical = 1; Error = 2; Warning = 3; Information = 4, 0; Verbose = 5 }
        $conditions += '(' + (($Selection.Levels | ForEach-Object { $numbers[$_] } | ForEach-Object { "Level=$_" }) -join ' or ') + ')'
    }
    if ($Selection.EventIds.Count)
    {
        $conditions += '(' + (($Selection.EventIds | ForEach-Object { "EventID=$_" }) -join ' or ') + ')'
    }

    $times = @()
    if ($Selection.Last)
    {
        $times += 'timediff(@SystemTime) <=' + (Get-RangeInMillisecond $Selection.Last $Selection.Unit)
    }
    if ($Selection.StartTime) { $times += "@SystemTime>='$(Format-QueryTime $Selection.StartTime)'" }
    if ($Selection.EndTime) { $times += "@SystemTime<='$(Format-QueryTime $Selection.EndTime)'" }
    if ($times) { $conditions += 'TimeCreated[' + ($times -join ' and ') + ']' }

    if ($conditions) { '*[System[' + ($conditions -join ' and ') + ']]' }
}

#Describe the selection for use in file names
function Get-FileSuffix ($Selection)
{
    $suffix = ''
    if ($Selection.Last) { $suffix += "_Last_$($Selection.Last)_$($Selection.Unit)" }
    if ($Selection.StartTime) { $suffix += '_From_' + $Selection.StartTime.ToString('yyyyMMdd-HHmmss', $invariant) }
    if ($Selection.EndTime) { $suffix += '_To_' + $Selection.EndTime.ToString('yyyyMMdd-HHmmss', $invariant) }
    if (-not $suffix) { $suffix = '_All' }
    if ($Selection.Levels -or $Selection.EventIds.Count) { $suffix += '_Filtered' }
    $suffix
}

#Export one log to a file and return wevtutil's exit code
function Export-Log ([string] $Name, [string] $Path, [string] $Query)
{
    #wevtutil's own error messages must not stop the script: the exit code decides
    $ErrorActionPreference = 'Continue'
    $arguments = @('epl', $Name)
    if ($Query) { $arguments += "/q:$Query" }
    $arguments += $Path
    wevtutil @arguments | Out-Host
    $LASTEXITCODE
}

#Get-FileHash needs PowerShell 4.0. This class also works where Windows only allows FIPS-approved ones.
function Get-Sha256 ([string] $Path)
{
    $sha256 = New-Object System.Security.Cryptography.SHA256CryptoServiceProvider
    $stream = [IO.File]::OpenRead($Path)
    try { [BitConverter]::ToString($sha256.ComputeHash($stream)).Replace('-', '').ToLowerInvariant() }
    finally { $stream.Dispose(); $sha256.Dispose() }
}

#Describe one log for the summary file
function Get-LogRecord ([string] $Name, [string] $Path, [string] $Problem)
{
    $record = [ordered] @{ Log = $Name; File = $null; Events = $null; SizeBytes = $null; Sha256 = $null; Error = $null }
    if ($Problem)
    {
        $record.Error = $Problem
    }
    else
    {
        $record.File = Split-Path -Leaf $Path
        $record.SizeBytes = (Get-Item -LiteralPath $Path).Length
        $record.Sha256 = Get-Sha256 $Path
        #A missing count is no reason to fail the export
        try
        {
            $session = [Diagnostics.Eventing.Reader.EventLogSession]::GlobalSession
            $record.Events = $session.GetLogInformation($Path, [Diagnostics.Eventing.Reader.PathType]::FilePath).RecordCount
        }
        catch { Write-Verbose "Could not count the events in ${Path}: $($_.Exception.Message)" }
    }
    $record
}

#Describe the whole export, so the archive still makes sense later and on another machine
function Get-Summary ($Selection, [string] $Query, [datetime] $Time, $Records)
{
    #WMI can be broken on a machine in trouble, so don't depend on it
    $windows = [Environment]::OSVersion.VersionString
    try
    {
        $system = Get-CimInstance Win32_OperatingSystem -OperationTimeoutSec 15
        $windows = "$($system.Caption) ($($system.Version))"
    }
    catch { Write-Verbose "Could not read the Windows edition: $($_.Exception.Message)" }

    $zone = [TimeZoneInfo]::Local
    [ordered] @{
        Tool         = 'https://github.com/ageagainstthemachine/PSWinEventLogTool'
        ToolVersion  = (Select-String -LiteralPath $PSCommandPath -Pattern '^Version: (.+)$' | Select-Object -First 1).Matches[0].Groups[1].Value
        ExportedAt   = Format-QueryTime $Time
        ExportedBy   = "$env:USERDOMAIN\$env:USERNAME"
        ComputerName = $env:COMPUTERNAME
        Windows      = $windows
        TimeZone     = $zone.Id
        UtcOffset    = $Time.ToString('zzz', $invariant)
        Selection    = [ordered] @{
            Last      = $(if ($Selection.Last) { "$($Selection.Last) $($Selection.Unit)" })
            StartTime = $(if ($Selection.StartTime) { Format-QueryTime $Selection.StartTime })
            EndTime   = $(if ($Selection.EndTime) { Format-QueryTime $Selection.EndTime })
            EventIds  = @($Selection.EventIds)
            Levels    = @($Selection.Levels)
            Query     = $(if ($Query) { $Query } else { '*' })
        }
        Logs         = @($Records)
    }
}

#Delete the working folder. Another program, such as a virus scanner, may briefly hold a file open, so try
#a few times. A leftover folder is worth a warning, but it does not make the export a failure.
function Clear-ExportFolder ([string] $Folder)
{
    for ($attempt = 1; $attempt -le 5; $attempt++)
    {
        try
        {
            Remove-Item -LiteralPath $Folder -Recurse -Force
            return
        }
        catch { Start-Sleep -Milliseconds 300 }
    }
    Write-Host "WARNING: Could not delete the temporary folder $Folder. It contains exported logs, so please delete it yourself." -ForegroundColor Yellow
}

#Export every selected log into a new folder, zip that folder, and return the archive's path
function Export-Selection ($Selection)
{
    #Needs .NET Framework 4.5 or later. Check before exporting anything.
    try { Add-Type -AssemblyName System.IO.Compression.FileSystem }
    catch { Exit-WithError 'This script needs .NET Framework 4.5 or later to create the archive.' }

    #A new folder for each run, so files that were already there are never zipped or deleted
    $time = Get-Date
    $name = 'Windows_Event_Log_Export_'
    if ($IncludeComputerName) { $name += "${env:COMPUTERNAME}_" }
    $folder = Join-Path $Selection.OutputPath ($name + $time.ToString('yyyyMMdd-HHmmssfff', $invariant))
    $archive = "$folder.zip"
    try { $null = New-Item -ItemType Directory -Path $folder }
    catch { Exit-WithError "Could not create the folder ${folder}: $($_.Exception.Message)" }

    $query = Get-EventQuery $Selection
    $suffix = Get-FileSuffix $Selection
    $attempts = @()
    $failed = @()
    foreach ($log in $Selection.Logs)
    {
        Write-Host "Exporting the $log log..."
        $file = ($log -replace '[\\/:*?"<>|]', '-') + $suffix + '.evtx'
        $path = Join-Path $folder $file
        $result = Export-Log $log $path $query
        if ($result -eq 0)
        {
            $attempts += @{ Log = $log; Path = $path; Problem = $null }
            continue
        }

        $problem = "Could not export the $log log (wevtutil exit code $result)."
        if ($result -eq 5) { $problem += ' Access was denied: run this from an elevated PowerShell, or use the launcher.' }

        #The events are still in Windows, so don't leave a partial export behind
        if (-not $ContinueOnError)
        {
            Clear-ExportFolder $folder
            Exit-WithError "$problem No archive was created." 2
        }
        if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force }
        Write-Host "WARNING: $problem" -ForegroundColor Yellow
        $attempts += @{ Log = $log; Path = $path; Problem = $problem }
        $failed += $log
    }
    if ($failed.Count -eq @($Selection.Logs).Count)
    {
        Clear-ExportFolder $folder
        Exit-WithError 'None of the logs could be exported. No archive was created.' 2
    }

    Write-Host 'Compressing log files...'
    try
    {
        $records = @($attempts | ForEach-Object { Get-LogRecord $_.Log $_.Path $_.Problem })
        $summary = Get-Summary $Selection $query $time $records
        $summary | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath (Join-Path $folder 'Export_Summary.json') -Encoding UTF8
        [IO.Compression.ZipFile]::CreateFromDirectory($folder, $archive)
    }
    catch
    {
        $reason = $_.Exception.GetBaseException().Message
        if (Test-Path -LiteralPath $archive) { Remove-Item -LiteralPath $archive -Force }
        Exit-WithError "Could not create the archive: $reason The exported logs were kept in $folder" 3
    }

    #Only clean up once the archive exists
    Clear-ExportFolder $folder
    if ($failed)
    {
        Write-Host "Archive created, but WITHOUT these logs: $($failed -join ', ')" -ForegroundColor Yellow
        $archive
        exit 4
    }
    Write-Host 'Complete!'
    $archive
}

#Choose the logs and time range from menus
function Read-Selection ($Selection)
{
    $choice = Read-MenuChoice 'Which event log would you like to export and compress?' @('Application Log', 'System Log', 'Security Log', 'All Logs')
    $Selection.Logs = if ($choice -eq 4) { $standardLogs } else { @($standardLogs[$choice - 1]) }

    $choice = Read-MenuChoice 'What is the desired timeframe/unit for this export?' ($timeUnits + 'All Time')
    if ($choice -le $timeUnits.Count)
    {
        $Selection.Unit = $timeUnits[$choice - 1]
        Clear-Host
        Write-Host 'How much of the specific time unit chosen would you like to export?'
        Write-Host "(In $($Selection.Unit))"
        $Selection.Last = Read-WholeNumber 'Please enter amount...'
    }
}

#Use the older numbered parameters
function Resolve-NumberedSelection ($Selection)
{
    if ($param_evt_log -lt 1 -or $param_evt_log -gt 4) { Exit-WithError '-param_evt_log must be a number from 1 to 4.' }
    if ($param_time_unit -lt 1 -or $param_time_unit -gt 5) { Exit-WithError '-param_time_unit must be a number from 1 to 5.' }

    $Selection.Logs = if ($param_evt_log -eq 4) { $standardLogs } else { @($standardLogs[$param_evt_log - 1]) }
    if ($param_time_unit -ne 5)
    {
        if ($param_time_how_much -lt 1) { Exit-WithError '-param_time_how_much must be 1 or more, unless -param_time_unit is 5 (all time).' }
        $Selection.Unit = $timeUnits[$param_time_unit - 1]
        $Selection.Last = $param_time_how_much
    }
}

#Use the named parameters
function Resolve-NamedSelection ($Selection, $Given)
{
    $logs = @(Split-List $LogName)
    if (-not $logs) { Exit-WithError '-LogName is required, for example: -LogName Security' }
    $Selection.Logs = @($logs | ForEach-Object { if ($_ -eq 'All') { $standardLogs } else { $_ } } | Select-Object -Unique)

    if ($Given.ContainsKey('Last') -ne $Given.ContainsKey('Unit')) { Exit-WithError '-Last and -Unit must be used together, for example: -Last 2 -Unit Hours' }
    if ($Given.ContainsKey('Last'))
    {
        if ($Last -lt 1) { Exit-WithError '-Last must be 1 or more.' }
        if ($Given.ContainsKey('StartTime') -or $Given.ContainsKey('EndTime')) { Exit-WithError '-Last cannot be combined with -StartTime or -EndTime.' }
        $Selection.Last = $Last
        $Selection.Unit = $Unit
    }
    if ($Given.ContainsKey('StartTime')) { $Selection.StartTime = $StartTime }
    if ($Given.ContainsKey('EndTime')) { $Selection.EndTime = $EndTime }
    if ($Selection.StartTime -and $Selection.EndTime -and $StartTime -gt $EndTime) { Exit-WithError '-StartTime must be before -EndTime.' }

    if ($Given.ContainsKey('EventId'))
    {
        $Selection.EventIds = @(Split-List $EventId | ForEach-Object {
                $id = 0
                if (-not [int]::TryParse($_, [ref] $id) -or $id -lt 0 -or $id -gt 65535) { Exit-WithError "-EventId must be numbers from 0 to 65535, not '$_'." }
                $id
            })
        if (-not $Selection.EventIds.Count) { Exit-WithError '-EventId needs at least one number.' }
    }
    if ($Given.ContainsKey('Level'))
    {
        $known = 'Critical', 'Error', 'Warning', 'Information', 'Verbose'
        $Selection.Levels = @(Split-List $Level)
        if (-not $Selection.Levels) { Exit-WithError "-Level needs at least one of: $($known -join ', ')." }
        foreach ($item in $Selection.Levels)
        {
            if ($known -notcontains $item) { Exit-WithError "-Level must be one of $($known -join ', '), not '$item'." }
        }
    }
}

try
{
    $selection = @{
        Logs = @(); Last = 0; Unit = ''; StartTime = $null; EndTime = $null; EventIds = @(); Levels = @(); OutputPath = $PSScriptRoot
    }

    $numbered = @($PSBoundParameters.Keys | Where-Object { $_ -like 'param_*' })
    $named = @($PSBoundParameters.Keys | Where-Object { @('LogName', 'Last', 'Unit', 'StartTime', 'EndTime', 'EventId', 'Level') -contains $_ })
    if ($numbered -and $named) { Exit-WithError 'The param_* parameters cannot be combined with the named ones.' }

    #Never open a menu in an automated run
    if ($numbered) { Resolve-NumberedSelection $selection }
    elseif ($named) { Resolve-NamedSelection $selection $PSBoundParameters }
    else { Read-Selection $selection }

    if ($OutputPath)
    {
        $selection.OutputPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($OutputPath)
        if (-not (Test-Path -LiteralPath $selection.OutputPath -PathType Container)) { $null = New-Item -ItemType Directory -Path $selection.OutputPath }
    }

    Export-Selection $selection
}
catch
{
    Exit-WithError $_.Exception.Message
}
exit 0
