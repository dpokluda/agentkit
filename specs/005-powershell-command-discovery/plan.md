# Implementation Plan: PowerShell Command Discovery

**Branch**: `dpokluda-cross-platform-tool-install` | **Date**: 2026-12-15 | **Spec**: [spec.md](spec.md)

## Summary

Configure PowerShell's current-user, all-hosts profile on Unix alongside existing Bash or Zsh shell profiles, and support PowerShell as the default shell.
Use a distinct marked block and the existing block validation and clear logic.

## Technical Context

**Language/Version**: PowerShell 7.
**Dependencies**: Existing installer, .NET SDK, and Unix launchers.
**Storage**: PowerShell's current-user, all-hosts profile.
**Testing**: Disposable home and config directory, fresh real PowerShell process, existing installer regression suite.
**Target Platform**: macOS and Linux; Windows remains unchanged.
**Project Type**: Local installer.
**Performance Goals**: No network access or build on shell startup.
**Constraints**: Preserve existing profile content, honor WhatIf and clear, refuse malformed blocks, do not alter isolated or live profiles during tests.
**Scale/Scope**: One installer and regression suite, relevant documentation.

## Constitution Check

- **Preserve Work**: Modify only validated managed blocks, reject unsafe profile paths, and retain published output.
- **Honest Evidence**: Report untested platforms and errors explicitly.
- **Human Authority**: Installer remains per-user and honors ShouldProcess.
- **Proportional Simplicity**: Reuse the existing managed-block parser rather than introducing a framework.
- **Explicit Contracts**: Document profile behavior and test it through the installer.
- **Platform**: Test on available macOS; Linux and Windows remain unverified.

## Project Structure

```text
scripts/Install-AgentKit.ps1
tests/Install-AgentKit.Tests.ps1
README.md
tools/{ranger,clerk}/README.md
specs/005-powershell-command-discovery/
```

**Structure Decision**: Extend existing installer and its disposable-home test suite.

## Complexity Tracking

No exceptions.
