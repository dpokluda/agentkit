# Quickstart: Cross-Platform Tool Setup

## Prerequisites

- PowerShell 7 or later.
- .NET 10 SDK or later.
- A Bash or Zsh default shell on macOS or Linux.
- Git available to Ranger.

## Validate in a disposable home

1. Create a temporary directory to use as `HomeRoot`; do not use the real home for this test.
2. Run the installer with `-HomeRoot <temporary-directory> -WhatIf` and confirm no tool build or user environment change is proposed for the isolated home.
3. For an end-to-end tool setup test, launch a child PowerShell process with `HOME` set to a disposable home and run the installer there. This keeps the installer's current-user check within the temporary fixture.
4. Start a new interactive login and non-login instance of the fixture's supported default shell with the same home and verify `command -v ranger` and `command -v clerk`.
5. Run the installer again and verify the startup files contain one installer-owned block.
6. Clear the setup and verify the marked block is absent, unrelated startup content remains, and Ranger's published output is still present.

## Expected outcomes

- Both commands resolve by name in new supported shell sessions after installation. Ranger workspace operations remain Windows-only.
- Repeated installation does not duplicate PATH entries or managed blocks.
- Clearing removes only managed shell configuration and keeps the published tool files.
- Windows checks continue to exercise the existing registry PATH and build behavior on Windows.
