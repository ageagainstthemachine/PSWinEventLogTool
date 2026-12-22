# Automation

With any selection parameter, the script never opens a menu. Invalid input fails straight away instead of waiting for an answer.

## Exit codes

| Code | Meaning | Files left behind |
|---|---|---|
| 0 | Success | The archive |
| 1 | Invalid input, or a setup problem such as an output folder that can't be created | None |
| 2 | A log could not be exported | None. If one of several logs fails, no archive is created, unless you use `-ContinueOnError`. |
| 3 | The archive could not be created | The exported logs. The error message says where. |
| 4 | Something is missing: a log, with `-ContinueOnError`, or a CSV copy, with `-Csv` | An archive with everything else. `Export_Summary.json` in it says what failed and why. |

## From another PowerShell script

The script returns the archive's full path:

```powershell
$archive = .\PSWinEventLogTool.ps1 -LogName System -Last 1 -Unit Days -OutputPath D:\Exports
if ($LASTEXITCODE -ne 0) { throw "Event log export failed with exit code $LASTEXITCODE" }
Copy-Item $archive \\server\share
```

To accept a partial result, add `-ContinueOnError` and treat exit code 4 as usable too:

```powershell
$archive = .\PSWinEventLogTool.ps1 -LogName All -Last 2 -Unit Hours -ContinueOnError -IncludeComputerName
if (0, 4 -notcontains $LASTEXITCODE) { throw "Event log export failed with exit code $LASTEXITCODE" }
```

## From a command prompt or other tools

```bat
powershell.exe -NoProfile -ExecutionPolicy Bypass -File C:\Tools\PSWinEventLogTool.ps1 -LogName Security,System -Last 1 -Unit Days
```

`Launch-PSWinEventLogTool.cmd` accepts the same parameters and returns the same exit codes. If it isn't already elevated it shows an administrator prompt, so call the `.ps1` directly in unattended jobs.

## Scheduled task

This exports the Security log every night at 1:00. Run it from an elevated PowerShell on Windows 8 / Server 2012 or later:

```powershell
$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument '-NoProfile -ExecutionPolicy Bypass -File "C:\Tools\PSWinEventLogTool.ps1" -LogName Security -Last 1 -Unit Days -OutputPath "D:\Exports"'
$trigger = New-ScheduledTaskTrigger -Daily -At 1am
Register-ScheduledTask -TaskName 'Export Security log' -Action $action -Trigger $trigger -User 'SYSTEM' -RunLevel Highest
```

- **Protect the script:** this task runs with full system rights, so keep the script in a folder that only administrators can change.
- **Clean up:** archives are never deleted automatically. To remove those older than 30 days:

  ```powershell
  Get-ChildItem D:\Exports -Filter Windows_Event_Log_Export_*.zip | Where-Object { $_.LastWriteTime -lt (Get-Date).AddDays(-30) } | Remove-Item
  ```
