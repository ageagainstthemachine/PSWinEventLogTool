# Troubleshooting

## "Access was denied"

The Security log and some others need administrator rights. Use `Launch-PSWinEventLogTool.cmd`, or right-click PowerShell and choose **Run as administrator**.

## "Running scripts is disabled on this system"

The launcher avoids this. To run the script directly, allow it for one run:

```powershell
powershell.exe -ExecutionPolicy Bypass -File .\PSWinEventLogTool.ps1
```

If your organization sets the execution policy through Group Policy, that setting wins. Ask your administrator.

## "This file was started from a network location"

The launcher only works from a local drive. Copy the folder to one, such as `C:\Tools`.

## wevtutil exit codes

When an export fails, `wevtutil`'s own message appears above the script's error. Common codes:

| Code | Meaning | What to do |
|---|---|---|
| 5 | Access denied | Run as administrator |
| 15001 | Invalid query | Use fewer event IDs or levels: Windows limits how many one filter can have |
| 15007 | Log not found | [Check the log's name](usage.md#finding-a-logs-name) |

## The exported log is empty

No events matched. That is not treated as an error. Check the time range and filters. Older events may also be gone, because Windows overwrites them when a log is full.

## "Could not create the archive"

Usually the disk is full. The exported logs were kept, and the message says where. Free some space and zip that folder yourself, or delete it and run the script again with `-OutputPath` on another drive.

## Windows 7 and Server 2008 R2

These come with PowerShell 2.0, which is too old. Install:

1. .NET Framework 4.5.2 or later
2. Windows Management Framework 5.1, which includes PowerShell 5.1

Both are available from Microsoft. Run `$PSVersionTable.PSVersion` to check your version.

## Still stuck?

[Open an issue](https://github.com/ageagainstthemachine/PSWinEventLogTool/issues) with the command you ran, the full output, and your Windows and PowerShell versions. Don't attach exported logs: issues are public.
