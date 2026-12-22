# Usage

## Menus

Run `Launch-PSWinEventLogTool.cmd`, or run `.\PSWinEventLogTool.ps1` without parameters. You choose:

1. **A log:** Application, System, Security, or all three.
2. **A time unit:** minutes, hours, days, weeks, or all time.
3. **An amount**, unless you chose all time.

The launcher asks for administrator rights and bypasses the execution policy for this one run only. It must be on a local drive. You can add `-OutputPath`, `-ContinueOnError` or `-IncludeComputerName` to either one and still use the menus.

## Parameters

| Parameter | What it does | Example |
|---|---|---|
| `-LogName` | One or more logs. `All` means Application, System and Security. | `-LogName Security,Setup` |
| `-Last` and `-Unit` | Only the last so many `Minutes`, `Hours`, `Days` or `Weeks` | `-Last 30 -Unit Minutes` |
| `-StartTime` | Only events from this local time on | `-StartTime "2026-01-31 14:00"` |
| `-EndTime` | Only events up to this local time | `-EndTime "2026-01-31 15:00"` |
| `-EventId` | Only these event IDs | `-EventId 4624,4625` |
| `-Level` | Only these levels: `Critical`, `Error`, `Warning`, `Information`, `Verbose` | `-Level Critical,Error` |
| `-OutputPath` | Folder for the archive, created if needed. The default is the script's folder. | `-OutputPath D:\Exports` |
| `-ContinueOnError` | If a log can't be exported, still archive the others | |
| `-IncludeComputerName` | Put the computer's name in the archive's name | |

- `-LogName` is required with any of the others, except `-OutputPath`, `-ContinueOnError` and `-IncludeComputerName`.
- Without a time range, the whole log is exported.
- `-Last` can't be combined with `-StartTime` or `-EndTime`.
- `-EventId` and `-Level` can be combined: events must match both.
- Windows limits how complex a filter can be. In testing, 23 event IDs worked and 24 failed, and levels count towards that. `Information` counts as two.
- `Information` includes events without a level, as in Event Viewer. That covers most Security events.

`Get-Help .\PSWinEventLogTool.ps1 -Full` shows the same information offline.

### Finding a log's name

```powershell
Get-WinEvent -ListLog *PowerShell* | Select-Object LogName, RecordCount
```

Put names with spaces or slashes in quotes: `-LogName "Microsoft-Windows-PowerShell/Operational"`.

## Older numbered parameters

Existing scripts that use these keep working. They can't be combined with the parameters above, except `-OutputPath`, `-ContinueOnError` and `-IncludeComputerName`.

| Parameter | Values |
|---|---|
| `-param_evt_log` | 1 = Application, 2 = System, 3 = Security, 4 = all three |
| `-param_time_unit` | 1 = minutes, 2 = hours, 3 = days, 4 = weeks, 5 = all time |
| `-param_time_how_much` | The amount. Not needed when the unit is 5. |

```powershell
.\PSWinEventLogTool.ps1 -param_evt_log 1 -param_time_unit 1 -param_time_how_much 15
```

## What's in the archive

One `.evtx` file per log, named after what you selected:

| Selection | File name |
|---|---|
| All time | `System_All.evtx` |
| `-Last 2 -Unit Hours` | `System_Last_2_Hours.evtx` |
| `-StartTime` and `-EndTime` | `System_From_20260131-140000_To_20260131-150000.evtx` |
| With `-EventId` or `-Level` | `System_All_Filtered.evtx` |

### Summary file

Each archive also has `Export_Summary.json`, which you can open in any text editor. It records:

- The computer name, Windows version, time zone, and who ran the export
- The export time, time range, filters and exact query. These times are in UTC.
- For each log: its file name, number of events, size and SHA-256 hash, or why it could not be exported

To check that an extracted log is unchanged, compare its hash with the one in the summary:

```powershell
Get-FileHash .\System_All.evtx -Algorithm SHA256
```

This catches accidental changes. It is not proof against tampering, because someone could change the summary too. For evidence, also record the hash of the whole zip somewhere safe.

### Reading the logs

To read one, extract it and double-click it to open it in Event Viewer, or use PowerShell:

```powershell
Get-WinEvent -Path .\System_Last_2_Hours.evtx
```

Exported logs often contain sensitive details. See [handling exported logs](../SECURITY.md#handling-exported-logs).

## Disk space

Logs are first exported uncompressed to a temporary folder next to the archive, so the output drive needs room for both. The folder is removed when the archive is complete.
