# Releasing

A release starts with a pull request, and a person approves it before anything is published.

## Steps

1. In a pull request, change the `Version:` line near the top of `PSWinEventLogTool.ps1`, and add a matching section to `CHANGELOG.md`, such as `## [1.1.0]`. CI fails if the section is missing.
2. Merge the pull request. The **Release** workflow sees that the version has no tag yet, builds the files and runs all tests again.
3. The workflow stops at **Publish**. Open the run under **Actions**, check the notes and the built files, then choose **Review deployments** to approve or reject it.
4. After approval, it creates the tag and the GitHub release, with the zip, its SHA-256 checksum and a record of where it was built.

If more commits reach `main` while a release is waiting, the newer commit replaces it, and you approve that one instead. Merges that don't change the version don't start a release.

## Choosing a version number

| Change | Example | Version |
|---|---|---|
| Bug fix only | Wrong file name | 1.0.0 → 1.0.1 |
| New feature that keeps existing usage working | New parameter | 1.0.0 → 1.1.0 |
| Existing scripts might break | Removed parameter, changed exit code | 1.0.0 → 2.0.0 |

## If something goes wrong

Published versions are never replaced. Fix the problem and release a new version. If a published version is harmful, mark its GitHub release as a pre-release and say why in the notes.
