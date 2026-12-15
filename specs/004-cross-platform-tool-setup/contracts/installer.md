# Installer Contract: Cross-Platform Tool Setup

## Entry point

Run `scripts/Install-AgentKit.ps1` with PowerShell 7 or later. Existing parameters and profile-link behavior remain unchanged.

## Tool setup

- On Windows, preserve the current Ranger publish location and user registry PATH behavior.
- On macOS and Linux, when `HomeRoot` is the current user's home, publish Ranger from the checkout and configure the user's default Bash or Zsh startup files so `ranger` and `clerk` resolve by name in new terminal sessions.
- Unix command launchers invoke the existing tool runtimes and forward their arguments and exit status.
- Tool setup remains in the source checkout; it does not install system-wide or install missing prerequisites.
- An isolated `HomeRoot` does not build tools or alter the actual user's PATH or shell startup files.

## Clear and preview

- `-Clear` removes only installer-owned PATH configuration. It leaves Ranger's published output, source files, unrelated shell content and unrelated PATH entries intact.
- `-WhatIf` previews profile links, builds and PATH configuration without writing them.
- `-Force` continues to apply only to existing profile links; it does not authorize replacing regular files or directories.

## Failures

Missing build prerequisites, unsupported platforms or default shells, malformed installer-owned blocks, and native build failures are reported as errors. The installer does not claim the tools are ready when command setup failed.

## Environment visibility

Existing terminal processes keep their current PATH. Start a new terminal session after installation or clearing.
