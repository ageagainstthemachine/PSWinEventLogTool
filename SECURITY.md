# Security

## Reporting a vulnerability

Please don't open a public issue. [Report it privately on GitHub](https://github.com/ageagainstthemachine/PSWinEventLogTool/security/advisories/new) instead.

Only the latest release gets security fixes.

## Handling exported logs

Event logs can contain user names, computer names, IP addresses, command lines and sometimes passwords typed into the wrong field. The summary file adds the computer name and the account that ran the export. Archives are **not encrypted**.

- Choose an `-OutputPath` that only the right people can read.
- Send archives over a secure channel, and delete them when you're done.
- Never attach them to a public issue.

## Checking a download

Each release includes `SHA256SUMS.txt`. Compare it with:

```powershell
Get-FileHash .\PSWinEventLogTool-1.0.0.zip -Algorithm SHA256
```

With the [GitHub CLI](https://cli.github.com), you can also confirm the zip was built by this repository:

```powershell
gh attestation verify .\PSWinEventLogTool-1.0.0.zip --repo ageagainstthemachine/PSWinEventLogTool
```

The scripts are not code-signed.
