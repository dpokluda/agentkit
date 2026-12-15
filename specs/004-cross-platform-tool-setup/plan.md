# Implementation Plan: Cross-Platform Tool Setup

**Branch**: `dpokluda-cross-platform-tool-install` | **Date**: 2026-12-15 | **Spec**: [spec.md](spec.md)

**Input**: Feature specification from `specs/004-cross-platform-tool-setup/spec.md`

## Summary

Extend `Install-AgentKit.ps1` so macOS and Linux users can build Ranger and invoke Ranger and Clerk by command name from new Bash or Zsh sessions. Keep the existing Windows registry-based PATH behavior and ensure isolated `HomeRoot` operations never change the real user's environment. On Unix, use small checked-in launchers and reversible, installer-owned shell startup blocks.

## Technical Context

**Language/Version**: PowerShell 7; POSIX shell for Unix command launchers.

**Primary Dependencies**: .NET 10 SDK or later to publish Ranger; PowerShell 7 to run Clerk; Bash or Zsh for persistent Unix command discovery.

**Storage**: User shell startup files; Ranger publish output stays in the source checkout.

**Testing**: PowerShell regression harness with disposable homes and real Bash/Zsh subprocesses; existing Ranger and Clerk tests; run platform-appropriate checks.

**Target Platform**: Installer setup on Windows, macOS and Linux; Unix tool discovery supports the user's default Bash or Zsh shell. Ranger workspace operations remain Windows-only.

**Project Type**: PowerShell installer and local command-line tools.

**Performance Goals**: No additional startup work beyond adding the tool paths to PATH.

**Constraints**: Do not install prerequisites, change system-wide configuration, modify unrelated shell content, or affect the real home when `HomeRoot` is isolated. Ranger and Clerk continue to run from the source checkout.

**Scale/Scope**: One installer, two Unix command launchers, focused regression coverage, and directly related documentation.

## Constitution Check

*GATE: Must pass before Phase 0 research. Re-check after Phase 1 design.*

| Principle or constraint | Plan |
|---|---|
| I. Preserve Work | Clear removes only a validated installer-owned startup block. It leaves published Ranger and all launcher targets in place. |
| II. Honest Evidence | Missing prerequisites, unsupported shells, malformed blocks and command failures remain explicit errors; a test only passes on platforms it actually runs on. |
| III. Human Authority | Installation remains per-user, honors `ShouldProcess`, does not install dependencies or elevate, and keeps isolated-home behavior. |
| IV. Proportional Simplicity | Add two small launchers and direct PATH setup only; do not introduce a general shell-profile framework. |
| V. Explicit Contracts | Document platform prerequisites, command names, clear behavior and errors in the installer help and relevant READMEs; add focused tests. |
| Platform constraint | Add macOS/Linux installer behavior for tested Bash/Zsh paths while preserving Windows. Ranger workspace operations remain Windows-only. Report any platform that cannot be exercised as unverified. |
| Technology constraint | Continue using PowerShell for installer glue and .NET 10 for Ranger; no new runtime or dependency. |

## Project Structure

### Documentation (this feature)

```text
specs/004-cross-platform-tool-setup/
├── plan.md
├── research.md
├── data-model.md
├── quickstart.md
├── contracts/installer.md
└── tasks.md
```

### Source Code (repository root)

```text
tests/
└── Install-AgentKit.Tests.ps1

scripts/
└── Install-AgentKit.ps1

tools/
├── clerk/
│   └── clerk
└── ranger/
    └── ranger
```

**Structure Decision**: Keep platform detection, preflight, build, install and clear behavior in the existing installer. Add one POSIX launcher beside each tool entry point and a dedicated installer regression script; update the README, tool READMEs, skills and workflow overview where current install guidance appears.

## Complexity Tracking

> **Fill ONLY if Constitution Check has violations that must be justified**

| Violation | Why Needed | Simpler Alternative Rejected Because |
|-----------|------------|-------------------------------------|
| None | N/A | N/A |
| [e.g., Repository pattern] | [specific problem] | [why direct DB access insufficient] |
