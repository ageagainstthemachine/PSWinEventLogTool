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
3 = the archive could not be created, 4 = the archive was created but some logs or CSV copies are missing from it.

.PARAMETER LogName
One or more logs to export, such as Security or "Microsoft-Windows-PowerShell/Operational".
All means Application, System and Security.

.PARAMETER Preset
A ready-made choice of logs and event IDs, instead of -LogName, -EventId and -Level:
Crash = application crashes and hangs, blue screens, shutdowns and restarts.
Logons = logons, failed logons, logoffs, lockouts and Remote Desktop connections.
PowerShell = everything in the PowerShell logs.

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

.PARAMETER Csv
Add a CSV copy of each log, for spreadsheets. This can take a while for large logs.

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

.EXAMPLE
.\PSWinEventLogTool.ps1 -Preset Crash -Last 1 -Unit Days -Csv
Export the last day of crashes and restarts, with CSV copies.

.NOTES
Author: Julian McConnell
Version: 1.2.0
License: LGPL-2.1

.LINK
https://github.com/ageagainstthemachine/PSWinEventLogTool
#>

#Requires -Version 3.0

[CmdletBinding(PositionalBinding = $false)]
param (
    #These lists are text because "powershell -File" passes 1,2 as a single value. They are split and checked below.
    [string[]] $LogName,
    [ValidateSet('Crash', 'Logons', 'PowerShell')] [string] $Preset,
    [int] $Last,
    [ValidateSet('Minutes', 'Hours', 'Days', 'Weeks')] [string] $Unit,
    [datetime] $StartTime,
    [datetime] $EndTime,
    [string[]] $EventId,
    [string[]] $Level,
    [string] $OutputPath,
    [switch] $Csv,
    [switch] $ContinueOnError,
    [switch] $IncludeComputerName,

    [int] $param_evt_log,
    [int] $param_time_unit,
    [int] $param_time_how_much
)

$ErrorActionPreference = 'Stop'

$standardLogs = @('Application', 'System', 'Security')
$timeUnits = @('Minutes', 'Hours', 'Days', 'Weeks')
$levelNames = @('Critical', 'Error', 'Warning', 'Information', 'Verbose')
$invariant = [Globalization.CultureInfo]::InvariantCulture

$presets = @{
    #System: 41 and 6008 = unexpected restart, 1001 = blue screen, 1074 = shutdown requested, 6005 and 6006 = startup and shutdown
    #Application: 1000 = crash, 1001 = error report, 1002 = hang, 1026 = .NET crash
    Crash      = @{ Logs = @('System', 'Application'); EventIds = @(41, 1000, 1001, 1002, 1026, 1074, 6005, 6006, 6008) }
    #4624 = logon, 4625 = failed logon, 4634 and 4647 = logoff, 4648 = logon with other credentials,
    #4672 = administrator logon, 4740 = lockout, 4778 and 4779 = Remote Desktop reconnect and disconnect
    Logons     = @{ Logs = @('Security'); EventIds = @(4624, 4625, 4634, 4647, 4648, 4672, 4740, 4778, 4779) }
    PowerShell = @{ Logs = @('Windows PowerShell', 'Microsoft-Windows-PowerShell/Operational'); EventIds = @() }
}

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

#Check a list of event IDs
function ConvertTo-EventId ([string[]] $Items)
{
    foreach ($item in @(Split-List $Items))
    {
        $id = 0
        if (-not [int]::TryParse($item, [ref] $id) -or $id -lt 0 -or $id -gt 65535) { throw "Event IDs must be numbers from 0 to 65535, not '$item'." }
        $id
    }
}

#Check a list of levels
function ConvertTo-Level ([string[]] $Items)
{
    foreach ($item in @(Split-List $Items))
    {
        if ($levelNames -notcontains $item) { throw "Levels must be from this list: $($levelNames -join ', '). '$item' is not." }
        $item
    }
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

#Event text can come from untrusted programs. Stop spreadsheets from running it as a formula.
function Protect-CsvText ([string] $Text)
{
    if ($Text -match '^\s*[=+\-@]') { "'$Text" } else { $Text }
}

#Read an exported log event by event. .NET is used because Get-WinEvent reports errors for events it can't describe.
function Read-ExportedEvent ([string] $Path)
{
    $names = @('Information') + $levelNames
    $reader = New-Object Diagnostics.Eventing.Reader.EventLogReader ($Path, [Diagnostics.Eventing.Reader.PathType]::FilePath)
    try
    {
        while ($item = $reader.ReadEvent())
        {
            #The text is missing if the program that logged the event is no longer installed
            $text = $null
            try { $text = $item.FormatDescription() } catch { Write-Verbose "No description for record $($item.RecordId)" }
            if (-not $text) { $text = @($item.Properties | ForEach-Object { $_.Value }) -join '; ' }

            [pscustomobject] @{
                TimeUtc  = $(if ($item.TimeCreated) { Format-QueryTime $item.TimeCreated })
                Level    = $(if ($null -eq $item.Level) { 'Information' } elseif ($item.Level -lt $names.Count) { $names[$item.Level] } else { $item.Level })
                EventId  = $item.Id
                Source   = Protect-CsvText $item.ProviderName
                Message  = Protect-CsvText $text
                Computer = Protect-CsvText $item.MachineName
                UserSid  = $item.UserId
                Log      = Protect-CsvText $item.LogName
                RecordId = $item.RecordId
            }
            $item.Dispose()
        }
    }
    finally { $reader.Dispose() }
}

#Write a CSV copy next to an exported log. Returns the problem, if there was one.
function Export-CsvCopy ([string] $Path)
{
    $target = [IO.Path]::ChangeExtension($Path, '.csv')
    try
    {
        Read-ExportedEvent $Path | Export-Csv -LiteralPath $target -NoTypeInformation -Encoding UTF8
        #Without events there is nothing to take the column names from. The file is then empty, or only a 3-byte UTF-8 marker.
        if (-not (Test-Path -LiteralPath $target) -or (Get-Item -LiteralPath $target).Length -le 3)
        {
            Set-Content -LiteralPath $target '"TimeUtc","Level","EventId","Source","Message","Computer","UserSid","Log","RecordId"' -Encoding UTF8
        }
    }
    catch
    {
        if (Test-Path -LiteralPath $target) { Remove-Item -LiteralPath $target -Force }
        "Could not create the CSV copy: $($_.Exception.GetBaseException().Message)"
    }
}

#Describe one log for the summary file
function Get-LogRecord ([string] $Name, [string] $Path, [string] $Problem, [string] $CsvProblem)
{
    $record = [ordered] @{ Log = $Name; File = $null; Events = $null; SizeBytes = $null; Sha256 = $null; Error = $null }
    if ($Csv -and -not $Problem) { $record.CsvError = $(if ($CsvProblem) { $CsvProblem }) }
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
            Preset    = $(if ($Selection.Preset) { $Selection.Preset })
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
    $missing = @()
    foreach ($log in $Selection.Logs)
    {
        Write-Host "Exporting the $log log..."
        $file = ($log -replace '[\\/:*?"<>|]', '-') + $suffix + '.evtx'
        $path = Join-Path $folder $file
        $result = Export-Log $log $path $query
        if ($result -eq 0)
        {
            $csvProblem = $null
            if ($Csv)
            {
                Write-Host "Creating a CSV copy of the $log log..."
                $csvProblem = Export-CsvCopy $path
                if ($csvProblem)
                {
                    Write-Host "WARNING: $csvProblem" -ForegroundColor Yellow
                    $missing += "the CSV copy of $log"
                }
            }
            $attempts += @{ Log = $log; Path = $path; Problem = $null; CsvProblem = $csvProblem }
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
        $missing += "the $log log"
    }
    if ($failed.Count -eq @($Selection.Logs).Count)
    {
        Clear-ExportFolder $folder
        Exit-WithError 'None of the logs could be exported. No archive was created.' 2
    }

    Write-Host 'Compressing log files...'
    try
    {
        $records = @($attempts | ForEach-Object { Get-LogRecord $_.Log $_.Path $_.Problem $_.CsvProblem })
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
    if ($missing)
    {
        Write-Host "Archive created, but WITHOUT: $($missing -join ', ')" -ForegroundColor Yellow
        $archive
        exit 4
    }
    Write-Host 'Complete!'
    $archive
}

#Ask for a log until it is one that exists
function Read-LogName
{
    $known = @()
    try { $known = @([Diagnostics.Eventing.Reader.EventLogSession]::GlobalSession.GetLogNames()) }
    catch { Write-Verbose "Could not list the logs: $($_.Exception.Message)" }
    while ($true)
    {
        $names = @(Split-List (Read-Host 'Please type one or more log names, separated by commas...'))
        $unknown = @($names | Where-Object { $known -and $known -notcontains $_ })
        if ($names -and -not $unknown) { return $names }
        if ($unknown) { Write-Host "There is no log named: $($unknown -join ', ')" }
    }
}

#Ask for a date and time until it is valid. Returns nothing if the answer is blank.
function Read-Time ([string] $Prompt)
{
    $formats = [string[]] @('yyyy-MM-dd HH:mm', 'yyyy-MM-dd HH:mm:ss', 'yyyy-MM-dd')
    $time = [datetime]::MinValue
    while ($true)
    {
        $answer = "$(Read-Host $Prompt)".Trim()
        if (-not $answer) { return }
        if ([datetime]::TryParseExact($answer, $formats, $invariant, 'AssumeLocal', [ref] $time)) { return $time }
        Write-Host 'Please use a format like 2026-01-31 14:00'
    }
}

#Ask for a list until the check accepts it
function Read-CheckedList ([string] $Prompt, [scriptblock] $Check)
{
    while ($true)
    {
        try { return @(& $Check (Read-Host $Prompt)) }
        catch [Management.Automation.RuntimeException]
        {
            #Only show our own messages. Anything else, such as having no console, must stop the script.
            if ($_.Exception -isnot [Management.Automation.RuntimeException] -or -not $_.Exception.WasThrownFromThrowStatement) { throw }
            Write-Host $_.Exception.Message
        }
    }
}

#Describe the selection for the last menu
function Get-SelectionText ($Selection)
{
    $time = if ($Selection.Last) { "the last $($Selection.Last) $($Selection.Unit.ToLowerInvariant())" }
    elseif ($Selection.StartTime -and $Selection.EndTime) { "$($Selection.StartTime) to $($Selection.EndTime)" }
    elseif ($Selection.StartTime) { "from $($Selection.StartTime)" }
    elseif ($Selection.EndTime) { "up to $($Selection.EndTime)" }
    else { 'all time' }
    @(
        'Ready to export:'
        "  Logs:      $($Selection.Logs -join ', ')"
        "  Time:      $time"
        "  Levels:    $(if ($Selection.Levels) { $Selection.Levels -join ', ' } else { 'all' })"
        "  Event IDs: $(if ($Selection.EventIds.Count) { $Selection.EventIds -join ', ' } else { 'all' })"
        "  CSV copy:  $(if ($Csv) { 'yes' } else { 'no' })"
    ) -join "`n"
}

#Choose the logs, time range and options from menus
function Read-Selection ($Selection)
{
    $choice = Read-MenuChoice 'Which event log would you like to export and compress?' @(
        'Application Log', 'System Log', 'Security Log', 'All Logs', 'A Preset (Crash, Logons Or PowerShell)', 'Another Log')
    if ($choice -le 3) { $Selection.Logs = @($standardLogs[$choice - 1]) }
    elseif ($choice -eq 4) { $Selection.Logs = $standardLogs }
    elseif ($choice -eq 5)
    {
        $names = @('Crash', 'Logons', 'PowerShell')
        $choice = Read-MenuChoice 'What would you like to look into?' @('Crashes And Restarts', 'Logons And Lockouts', 'PowerShell Activity')
        Use-Preset $Selection $names[$choice - 1]
    }
    else { $Selection.Logs = @(Read-LogName) }

    $choice = Read-MenuChoice 'What is the desired timeframe/unit for this export?' ($timeUnits + 'All Time' + 'A Date Range')
    if ($choice -le $timeUnits.Count)
    {
        $Selection.Unit = $timeUnits[$choice - 1]
        Clear-Host
        Write-Host 'How much of the specific time unit chosen would you like to export?'
        Write-Host "(In $($Selection.Unit))"
        $Selection.Last = Read-WholeNumber 'Please enter amount...'
    }
    elseif ($choice -eq 6)
    {
        while ($true)
        {
            $Selection.StartTime = Read-Time 'Start, like 2026-01-31 14:00 (blank for no start)...'
            $Selection.EndTime = Read-Time 'End, like 2026-01-31 15:00 (blank for no end)...'
            if (-not $Selection.StartTime -and -not $Selection.EndTime) { Write-Host 'Please enter a start, an end, or both.' }
            elseif ($Selection.StartTime -and $Selection.EndTime -and $Selection.StartTime -gt $Selection.EndTime) { Write-Host 'The start must be before the end.' }
            else { break }
        }
    }

    while ($true)
    {
        $csvOption = if ($Csv) { 'No CSV Copy' } else { 'A CSV Copy Too' }
        $choice = Read-MenuChoice (Get-SelectionText $Selection) @('Export Now', 'Only Some Levels', 'Only Some Event IDs', $csvOption)
        switch ($choice)
        {
            1 { return }
            2 { $Selection.Levels = @(Read-CheckedList "Levels, separated by commas: $($levelNames -join ', ') (blank for all)..." ${function:ConvertTo-Level}) }
            3
            {
                $Selection.EventIds = @(Read-CheckedList 'Event IDs, separated by commas (blank for all)...' ${function:ConvertTo-EventId})
                $Selection.Preset = ''
            }
            4 { $script:Csv = -not $Csv }
        }
    }
}

#Use a preset's logs and event IDs
function Use-Preset ($Selection, [string] $Name)
{
    $Selection.Preset = $Name
    $Selection.Logs = $presets[$Name].Logs
    $Selection.EventIds = $presets[$Name].EventIds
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
    if ($Given.ContainsKey('Preset'))
    {
        if ($Given.ContainsKey('LogName') -or $Given.ContainsKey('EventId') -or $Given.ContainsKey('Level')) { Exit-WithError '-Preset cannot be combined with -LogName, -EventId or -Level.' }
        Use-Preset $Selection $Preset
    }
    else
    {
        $logs = @(Split-List $LogName)
        if (-not $logs) { Exit-WithError '-LogName or -Preset is required, for example: -LogName Security' }
        $Selection.Logs = @($logs | ForEach-Object { if ($_ -eq 'All') { $standardLogs } else { $_ } } | Select-Object -Unique)
    }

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
        $Selection.EventIds = @(ConvertTo-EventId $EventId)
        if (-not $Selection.EventIds.Count) { Exit-WithError '-EventId needs at least one number.' }
    }
    if ($Given.ContainsKey('Level'))
    {
        $Selection.Levels = @(ConvertTo-Level $Level)
        if (-not $Selection.Levels) { Exit-WithError "-Level needs at least one of: $($levelNames -join ', ')." }
    }
}

try
{
    $selection = @{
        Logs = @(); Preset = ''; Last = 0; Unit = ''; StartTime = $null; EndTime = $null; EventIds = @(); Levels = @(); OutputPath = $PSScriptRoot
    }

    $numbered = @($PSBoundParameters.Keys | Where-Object { $_ -like 'param_*' })
    $named = @($PSBoundParameters.Keys | Where-Object { @('LogName', 'Preset', 'Last', 'Unit', 'StartTime', 'EndTime', 'EventId', 'Level') -contains $_ })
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
