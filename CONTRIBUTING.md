# Contributing

Bug reports, ideas and pull requests are welcome. For anything large, please open an issue first.

## Making a change

1. Create a branch from `main`.
2. Make the change, with a test. For a bug fix, the test should fail without the fix.
3. If users will notice the change, update the docs and `CHANGELOG.md`.
4. Open a pull request that mentions the issue, such as `Fixes #12`.

CI must pass before merging to `main`. For versions and releases, see [releasing](docs/releasing.md).

## Running the checks

```powershell
Install-Module PSScriptAnalyzer -RequiredVersion 1.25.0 -Scope CurrentUser
Install-Module Pester -RequiredVersion 6.3.0 -Scope CurrentUser -SkipPublisherCheck

.\build\Invoke-Lint.ps1
.\build\Invoke-Tests.ps1
```

Run the tests in both `powershell` (5.1) and `pwsh` (7). Most tests replace `wevtutil` with a stand-in, so they don't need administrator rights. Tests tagged `Elevated` export real logs, and are skipped unless you run them elevated. CI always runs them.

## Keeping old versions working

The script supports PowerShell 3.0, so avoid anything newer, such as `Compress-Archive`, classes or the ternary operator. The linter catches newer syntax, but not newer commands or parameters.

## Layout

| Path | Contents |
|---|---|
| `PSWinEventLogTool.ps1` | The tool |
| `Launch-PSWinEventLogTool.cmd` | Launcher that asks for administrator rights |
| `tests/` | Pester tests. `TestHelpers.ps1` runs the script in a child process. |
| `build/` | Lint, test and release scripts, used by CI and locally |
| `docs/` | Documentation |
