# Implementation Plan: Per-User Command Bin

**Branch**: `dpokluda-cross-platform-tool-install` | **Date**: 2026-12-15 | **Spec**: [spec.md](spec.md)

## Summary

Use one per-user command directory, `~/.local/bin`, on every platform. Ranger is published as a single file and copied there.
Clerk runs from the installer checkout: through a link to its launcher on Unix, and through command shims that name the checkout by full path on Windows.
Windows adds the directory to the user PATH if needed.
Keep the content alias independent, preserve unrelated files, and remove old installer blocks only on explicit clear.

## Technical Context

**Language/Version**: PowerShell 7, POSIX shell, .NET 10.
**Primary Dependencies**: Existing Git, PowerShell and .NET tools.
**Storage**: Checkout publish output, per-user command entries and PATH configuration.
**Testing**: Disposable checkout and home; real shell and installer entry points; Windows-specific execution on Windows.
**Target Platform**: Windows, macOS and Linux for installer setup; Ranger workspace operations remain Windows-only.
**Project Type**: Local command installer.
**Performance Goals**: No startup profile work on Unix.
**Constraints**: Do not install dependencies, alter unrelated files, or change live profiles during tests.
**Scale/Scope**: Two commands, installer, launchers, focused tests and documentation.

## Constitution Check

- **Preserve Work**: Refuse conflicting bin entries; clear only recognized owned entries and validated legacy blocks.
- **Honest Evidence**: Report untested platforms and non-discoverable PATH explicitly.
- **Human Authority**: Per-user setup honors ShouldProcess and does not change the live profile during tests.
- **Proportional Simplicity**: Reuse checkout tool entry points and existing profile-link behavior.
- **Explicit Contracts**: Document command lookup, conflicts, clear, and runtime requirements.
- **Platform**: Exercise macOS here; report Linux and Windows as unverified when unavailable.

## Project Structure

```text
scripts/Install-AgentKit.ps1
tools/clerk/clerk
tests/Install-AgentKit.Tests.ps1
README.md
tools/{ranger,clerk}/README.md
specs/006-command-bin-setup/
```

**Structure Decision**: Extend existing entry points and installer, keeping tool paths independent of `-ContentRoot`.

## Complexity Tracking

No exceptions.
