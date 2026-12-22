# PSWinEventLogTool

[![CI](https://github.com/ageagainstthemachine/PSWinEventLogTool/actions/workflows/ci.yml/badge.svg)](https://github.com/ageagainstthemachine/PSWinEventLogTool/actions/workflows/ci.yml)

A PowerShell script that exports Windows event logs and compresses them into one zip file, ready to take off the machine and analyze.

If a server crashed an hour ago, you can export just the last hour or two instead of the whole log. That keeps the file small and quick to transfer. Use the menus, or parameters for scripts and scheduled tasks. It has nothing to install: exports use `wevtutil`, which is built into Windows.

## Quick start

1. Download the zip from the [latest release](https://github.com/ageagainstthemachine/PSWinEventLogTool/releases/latest) and extract it to a local drive.
2. Double-click `Launch-PSWinEventLogTool.cmd` and accept the administrator prompt.
3. Choose a log and a time range, then **Export Now**.

The archive, named like `Windows_Event_Log_Export_20260131-140000123.zip`, appears in the same folder.

## Using parameters

From an elevated PowerShell:

```powershell
# The last 2 hours of the Application, System and Security logs
.\PSWinEventLogTool.ps1 -LogName All -Last 2 -Unit Hours

# Errors from the System log in the last week, saved to another folder
.\PSWinEventLogTool.ps1 -LogName System -Last 1 -Unit Weeks -Level Critical,Error -OutputPath D:\Exports

# Crashes, blue screens and restarts in the last day, with CSV copies for a spreadsheet
.\PSWinEventLogTool.ps1 -Preset Crash -Last 1 -Unit Days -Csv

# Logons and failed logons during one hour
.\PSWinEventLogTool.ps1 -LogName Security -EventId 4624,4625 -StartTime "2026-01-31 14:00" -EndTime "2026-01-31 15:00"
```

## Requirements

| | |
|---|---|
| Windows | Windows 7 / Server 2008 R2 or later |
| PowerShell | 3.0 or later. Windows 7 and Server 2008 R2 need a [PowerShell update](docs/troubleshooting.md#windows-7-and-server-2008-r2) |
| .NET Framework | 4.5 or later, for Windows PowerShell |
| Permissions | Administrator for the Security log and some others |

Every change is tested on Windows PowerShell 5.1 and PowerShell 7, on Windows Server 2022 and 2025. PowerShell 3.0 and 4.0 are only checked for compatible syntax, so support for them is best effort.

## Documentation

- [Usage](docs/usage.md): menus, all parameters, and what's in the archive
- [Automation](docs/automation.md): scheduled tasks, exit codes and calling it from scripts
- [Troubleshooting](docs/troubleshooting.md): common errors and older versions of Windows
- [Changelog](CHANGELOG.md)
- [Contributing](CONTRIBUTING.md) and [releasing](docs/releasing.md)
- [Security](SECURITY.md): reporting a vulnerability, and handling exported logs safely

## Help and feedback

Found a bug, or have an idea? [Open an issue](https://github.com/ageagainstthemachine/PSWinEventLogTool/issues).

## License

Released under the GNU Lesser General Public License, version 2.1. See [LICENSE](LICENSE). It comes without any warranty, so run it at your own risk.
