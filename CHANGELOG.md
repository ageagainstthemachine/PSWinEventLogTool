# Changelog

Versions follow [Semantic Versioning](https://semver.org/).

## [1.2.0]

### Added

- `-Preset Crash`, `Logons` or `PowerShell` picks the logs and event IDs for common investigations. (#33)
- `-Csv` adds a CSV copy of each log, for spreadsheets. (#34)
- The menus now offer presets, other logs, date ranges, level and event ID filters, and CSV copies. (#35)

### Changed

- The menus end with a screen that shows your choices, where you confirm the export. The number for exiting the first two menus is now 7.

## [1.1.0]

### Added

- `-ContinueOnError` archives the logs that worked when others fail, and returns exit code 4. (#30)
- Every archive has an `Export_Summary.json` file describing the machine, the selection and each log, with event counts and SHA-256 hashes. (#31)
- `-IncludeComputerName` puts the computer's name in the archive's name. (#32)

## [1.0.0]

The first numbered release. Earlier versions were only dated.

### Added

- Named parameters: `-LogName`, `-Last`, `-Unit`, `-StartTime`, `-EndTime`, `-EventId`, `-Level` and `-OutputPath`. The older `param_*` parameters still work. (#15, #16)
- Export any event log by name, not just Application, System and Security. (#16)
- The archive's path is returned, and each kind of failure has its own exit code. (#15)
- Support for PowerShell 3.0 and 4.0, as best effort. (#14)
- Built-in help: `Get-Help .\PSWinEventLogTool.ps1 -Full`

### Changed

- Administrative privileges are only needed for logs that require them, such as Security.
- Each run exports into its own new folder, which is removed once the archive exists.
- Archive names have a fixed-width timestamp, so they sort by date. (#11)
- The launcher passes on its arguments, returns the script's exit code, and no longer uses VBScript. With arguments, it does not pause at the end. (#8)

### Fixed

- Exporting only the Security log did nothing but reported success. (#3)
- Time ranges of 25 days or more failed. (#4)
- Any `.evtx` file in the script's folder was added to the archive and then deleted. (#5)
- Failed exports and failed compression were reported as success. (#6)
- Invalid parameters opened the menu, which could hang an automated run. (#7)
- An empty, zero or negative time amount was accepted. (#9)
- Automated file names were missing the time unit. (#10)
- The script waited for `wevtutil` processes started by other programs. (#12)
