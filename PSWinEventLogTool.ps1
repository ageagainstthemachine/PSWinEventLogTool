#PowerShell Windows Event Log Export And Compression Tool Script by Julian McConnell
#https://julianmcconnell.com
#Version 20230809a


#Does require admin privileges due to the security log option
#Requires -RunAsAdministrator

#Experimental parameters support (by request)
#$param_evt_log = which event log (follows the integers in the selection menu)
#$param_time_unit = which time unit (follows the integers in the selection menu)
#$param_time_how_much = how much of the specific time unit (except if all time was selected for $param_time_unit)
param ([int] $param_evt_log, $param_time_unit, $param_time_how_much)

#Date and time setup
[String]$day = (get-date).day
[String]$month = (get-date).month
[String]$year = (get-date).year
[String]$hour = (get-date).hour
[String]$minute = (get-date).minute
[String]$second = (get-date).second
[String]$ms = (get-date).millisecond

#Let's make a timestamp format
[String]$timestampformat = $year + $month + $day + '-' + $hour + $minute + $second + $ms

#Everything this run exports goes in this folder, which then becomes the zip
[String]$exportfolder = "${PSScriptRoot}\Windows_Event_Log_Export_$timestampformat"

#Event log selection menu
function EventLogSelectionMenu 
{
    #Basic menu for selections
    Clear-Host
    Write-Host 'Which event log would you like to export and compress?'
    Write-Host 'Press 1 For Application Log'
    Write-Host 'Press 2 For System Log'
    Write-Host 'Press 3 For Security Log'
    Write-Host 'Press 4 For All Logs'
    Write-Host 'Press 5 To Exit Script'
    
    #User input prompt for the selection
    [int]$selectionmenuselection = Read-Host 'Please type a selection...'
    
    #Selections
    #1 = Application
    If ($selectionmenuselection -eq '1')
    {
        [String]$selectedlog = 'Application'
        TimeFrameSelectionMenu
    }
    #2 = System
    ElseIf ($selectionmenuselection -eq '2')
    {
        $selectedlog = 'System'
        TimeFrameSelectionMenu
    }
    #3 = Security
    ElseIf ($selectionmenuselection -eq '3')
    {
        $selectedlog = 'Security'
        TimeFrameSelectionMenu
    }
    #4 = All
    ElseIf ($selectionmenuselection -eq '4')
    {
        $selectedlog = 'All'
        TimeFrameSelectionMenu
    }
    #If the selection was 5, let's quit
    ElseIf ($selectionmenuselection -eq '5')
    {
        exit
    }
    #Catch-all for if there's an invalid choice entered (return to top of menu)
    else 
    {
        #Warn user about invalid entry
        Write-Host 'Invalid entry. Please try again!'

        #Pause
        Pause

        #Return to previous menu to try again
        EventLogSelectionMenu
    }
}

#Time unit selection menu
function TimeFrameSelectionMenu 
{
    #Basic menu for timeframe selection
    Clear-Host
    Write-Host 'What is the desired timeframe/unit for this export?'
    Write-Host 'Press 1 For Minutes'
    Write-Host 'Press 2 For Hours'
    Write-Host 'Press 3 For Days'
    Write-Host 'Press 4 For Weeks'
    Write-Host 'Press 5 For All Time'
    Write-Host 'Press 6 To Exit Script'
    
    #User input prompt for the timeframe selection
    [int]$timeframemenuselection = Read-Host 'Please type a selection...'
    
    #Selections
    #1 = Minutes
    If ($timeframemenuselection -eq '1')
    {
        [String]$unitoftime = 'Minutes'
        SpecificTimeSelection
    }
    #2 = Hours
    ElseIf ($timeframemenuselection -eq '2')
    {
        [String]$unitoftime = 'Hours'
        SpecificTimeSelection
    }
    #3 = Days
    ElseIf ($timeframemenuselection -eq '3')
    {
        [String]$unitoftime = 'Days'
        SpecificTimeSelection
    }
    #4 = Weeks
    ElseIf ($timeframemenuselection -eq '4')
    {
        [String]$unitoftime = 'Weeks'
        SpecificTimeSelection
    }
    #5 = All Time
    ElseIf ($timeframemenuselection -eq '5')
    {
        #
        [String]$unitoftime = 'All Time'
        CheckOptionsToProceed
    }
    #If the selection was 6, let's quit
    ElseIf ($timeframemenuselection -eq '6')
    {
        exit
    }
    #Otherwise, proceed
    else 
    {
        #Proceed to time selection menu
        TimeFrameSelectionMenu
    }
}

#Specific time input menu
function SpecificTimeSelection
{
    #Basic input for specific time selection
    Clear-Host
    Write-Host 'How much of the specific time unit chosen would you like to export?'
    
    #Previously-selected options drive the write-host text
    If ($timeframemenuselection -eq '1')
    {
        Write-Host '(In Minutes)'
    }

    ElseIf ($timeframemenuselection -eq '2')
    {
        Write-Host '(In Hours)'
    }
    
    ElseIf ($timeframemenuselection -eq '3')
    {
        Write-Host '(In Days)'
    }
    
    ElseIf ($timeframemenuselection -eq '4')
    {
        Write-Host '(In Weeks)'
    }

    #User input prompt for the amount (how much time)
    [int]$howmuchtime = Read-Host 'Please enter amount...'
    
    #If nothing was entered, go down this path
    if ($null -eq $howmuchtime)
    {
        #Warn user that there was no value entered
        Write-Host 'No value entered!'

        #Pause
        Pause

        #Return to menu
        SpecificTimeSelection
    }
    #Otherwise, proceed
    else
    {
        #Move along to calculate the time differential
        CalculateTimeDiff
    }
    
}

#Calculate the time differential
function CalculateTimeDiff
{
    #Driven from previous timeframe menu selections in TimeFrameSelectionMenu
    If ($timeframemenuselection -eq '1')
    {
        #Calculate total time differential and then proceed to check options
        [Int64]$totaltime = 60000 * $howmuchtime
        CheckOptionsToProceed
    }
    
    ElseIf ($timeframemenuselection -eq '2')
    {
        #Calculate total time differential and then proceed to check options
        [Int64]$totaltime = 3600000 * $howmuchtime
        CheckOptionsToProceed
    }
    
    ElseIf ($timeframemenuselection -eq '3')
    {
        #Calculate total time differential and then proceed to check options
        [Int64]$totaltime = 86400000 * $howmuchtime
        CheckOptionsToProceed
    }
    
    ElseIf ($timeframemenuselection -eq '4')
    {
        #Calculate total time differential and then proceed to check options
        [Int64]$totaltime = 604800000 * $howmuchtime
        CheckOptionsToProceed
    }
    else 
    {
        #Just in case!
        CheckOptionsToProceed
    }
}

function CheckOptionsToProceed
{
    #We need to check what we're doing to go forward

    #If selection is all logs and all time
    If ($selectionmenuselection -eq '4' -and $timeframemenuselection -eq '5')
    {
        #Proceed
        ExportAllLogsForAllTime
    }
    
    #If selection is all logs and specific time
    ElseIf ($selectionmenuselection -eq '4' -and $timeframemenuselection -ne '5')
    {
        #Proceed
        ExportAllLogsForSpecificTime
    }

    #If selection is specific log and all time
    ElseIf ($selectionmenuselection -ne '4' -and $timeframemenuselection -eq '5')
    {
        #Proceed
        ExportSpecificLogForAllTime
    }
    
    #If selection is specific log and specific time
    ElseIf ($selectionmenuselection -ne '4' -and $timeframemenuselection -ne '5')
    {
        #Proceed
        ExportSpecificLogForSpecificTime
    }


}

#Stop with an error message and a failing exit code
function FailScript ([String]$message)
{
    Write-Host "ERROR: $message" -ForegroundColor Red
    exit 1
}

#Create a new folder for this run, so files that were already here are never zipped or deleted
function CreateExportFolder
{
    New-Item -ItemType Directory -Path $exportfolder -ErrorAction SilentlyContinue | Out-Null
    If (-not (Test-Path -LiteralPath $exportfolder))
    {
        FailScript "Could not create the folder $exportfolder"
    }
}

#Export one log into this run's folder, and stop if that fails
function ExportLog ([String]$logname, [String]$filename, [String]$query)
{
    #wevtutil only returns once the export has finished
    If ($query)
    {
        wevtutil epl $logname "/q:$query" "$exportfolder\$filename"
    }
    else
    {
        wevtutil epl $logname "$exportfolder\$filename"
    }

    If ($LASTEXITCODE -ne 0)
    {
        [int]$exportexitcode = $LASTEXITCODE
        #The events are still in Windows, so don't leave a partial export behind
        Remove-Item -LiteralPath $exportfolder -Recurse -Force
        FailScript "Could not export the $logname log (wevtutil exit code $exportexitcode). No archive was created."
    }
}

#Export all logs for all time
function ExportAllLogsForAllTime
{
    CreateExportFolder
    ExportLog 'Application' 'Application_All.evtx'
    ExportLog 'System' 'System_All.evtx'
    ExportLog 'Security' 'Security_All.evtx'
    CompressLogs
}

#Export all logs for a specific timeframe
function ExportAllLogsForSpecificTime
{
    [String]$query = "*[System[TimeCreated[timediff(@SystemTime) <=" + [String]$totaltime + "]]]"
    [String]$suffix = "_Last_" + [String]$howmuchtime + "_" + $unitoftime + ".evtx"

    CreateExportFolder
    ExportLog 'Application' "Application$suffix" $query
    ExportLog 'System' "System$suffix" $query
    ExportLog 'Security' "Security$suffix" $query
    CompressLogs
}

#Get the name of the selected log
function GetSelectedLogName
{
    If ($selectionmenuselection -eq '1') { 'Application' }
    ElseIf ($selectionmenuselection -eq '2') { 'System' }
    ElseIf ($selectionmenuselection -eq '3') { 'Security' }
}

#Export specific logs for all time
function ExportSpecificLogForAllTime
{
    [String]$logname = GetSelectedLogName

    CreateExportFolder
    ExportLog $logname "${logname}_All.evtx"
    CompressLogs
}

#Export specific logs for specific time
function ExportSpecificLogForSpecificTime
{
    [String]$logname = GetSelectedLogName
    [String]$query = "*[System[TimeCreated[timediff(@SystemTime) <=" + [String]$totaltime + "]]]"

    CreateExportFolder
    ExportLog $logname ("${logname}_Last_" + [String]$howmuchtime + "_" + $unitoftime + ".evtx") $query
    CompressLogs
}

#Compress the logs
function CompressLogs
{
    #Time to compress what we exported
    Write-Host 'Compressing log files...'
    try
    {
        Compress-Archive -Path "$exportfolder\*.evtx" -DestinationPath "$exportfolder.zip" -ErrorAction Stop
    }
    catch
    {
        FailScript "Could not create the archive: $($_.Exception.Message) The exported logs were kept in $exportfolder"
    }

    #Only clean up once the archive exists
    Remove-Item -LiteralPath $exportfolder -Recurse -Force

    #Quit when finished
    quitscript
}

#Quit the script
function quitscript
{
    Write-Host 'Complete!'
    Exit
}


#bypass menus if a proper combo of parameters were passed along
#if $param_evt_log was greater than or equal to 1 or less than or equal to 4, and $param_time_unit was greater than or equal to 1 or less than or equal to 4, and $param_time_how_much was greater than or equal to 1
If ((($param_evt_log -ge '1') -and ($param_evt_log -le '4')) -and (($param_time_unit -ge '1') -and ($param_time_unit -le '4')) -and ($param_time_how_much -ge '1'))
{
    #set three things via this path - the log selection, the time unit, and how much time to export
    #set $selectionmenuselection from $param_evt_log
    $selectionmenuselection = $param_evt_log
    #set $timeframemenuselection from $param_time_unit
    $timeframemenuselection = $param_time_unit
    #set $howmuchtime from $param_time_how_much
    $howmuchtime = $param_time_how_much

    #skip ahead with the new stuff, just as we would via a menu walk-through
    CalculateTimeDiff
}
#elseif $param_evt_log is greater than or equal to 1, and less than or equal to 4, and $param_time_unit is equal to 5 (all events in the selected log/all time equivalent)
ElseIf ((($param_evt_log -ge '1') -and ($param_evt_log -le '4')) -and ($param_time_unit -eq '5'))
{
    #set two things via this path - the log selection and the time unit, and how much time to export
    #set $selectionmenuselection from $param_evt_log
    $selectionmenuselection = $param_evt_log
    #set $timeframemenuselection from $param_time_unit
    $timeframemenuselection = $param_time_unit
    
    #skip ahead with the new stuff, just as we would via a menu walk-through
    CheckOptionsToProceed
}

#Call the first menu
EventLogSelectionMenu