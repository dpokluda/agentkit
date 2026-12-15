# Implementation Plan: Clerk commands for handoff and verification

**Branch**: `main` | **Spec Kit feature**: `002-clerk-commands` | **Date**: 2026-12-14 | **Spec**: [Clerk commands](spec.md)

**Input**: [Clarified requirements](spec.md#clarifications) and the [Memento contract](../001-memento-record/contracts/memento.md)

## Summary

Replace Clerk's three helper scripts with one PowerShell entry script, `tools/clerk/clerk.ps1`, exposing `save`, `show`, `status` and `verify`.
`save` turns a draft JSON file into a validated version 2 memento.
It adds the save time, observes the code and fills each check's result from its evidence file.
`status` compares the memento and each referenced check against the live worktree, so a new note never makes an old pass current.
The existing tested internals in `Clerk.Common.ps1` are reused; the version 1 checkpoint format is retired, and `show` can still display it.

## Technical Context

- **Language and dependencies:** PowerShell 7 and installed Git. Schema validation uses the built-in `Test-Json`. No new runtime or package.
- **Storage:** one memento JSON file per job and one evidence directory per check attempt, in caller-chosen private locations outside source checkouts.
- **Interface:** one script with a command as its first argument. Readable output by default, and a versioned JSON envelope with `-Json`.
- **Testing:** light, by developer direction. Port the existing cases whose behavior remains, and add a few cases for the new happy path and the main refusals.
- **Platform:** Windows on local disks.

## Constitution Check

[Constitution 1.1.0](../../.specify/memory/constitution.md): passed before research and after design. No exceptions.

1. **Preserve work:** updates require the last read revision and use atomic replacement. Version 1 checkpoints are never converted or overwritten.
2. **Honest evidence:** callers cannot write check results; Clerk reads them from evidence. A pass is current only when its tested code still matches.
3. **Human authority:** `verify` runs only the supplied command once. Nothing stages, commits, retries or publishes.
4. **Proportional simplicity:** one script reusing existing helpers, no new dependency, no time limit until Night Shift needs one.
5. **Explicit contracts:** a documented command contract, versioned output and the same exit codes as Ranger.
   The README, skill and Chief profile are updated in the same change.

## Project Structure

### Documentation (this feature)

[Decisions](research.md) | [Data model](data-model.md) | [Command contract](contracts/clerk-cli.md) | [Validation guide](quickstart.md)

### Source Code (repository root)

```text
tools/clerk/
├── clerk.ps1             new entry script: save, show, status, verify
├── Clerk.Common.ps1      shared helpers, extended with memento and evidence functions
├── memento.schema.json   unchanged contract from feature 001
├── README.md             rewritten around the commands
├── Save-Checkpoint.ps1          removed
├── Get-CheckpointStatus.ps1     removed
└── Invoke-LocalVerification.ps1 removed
tests/Clerk.Tests.ps1     helpers switched to clerk.ps1, plus a few new cases
skills/clerk/SKILL.md     examples switched to the commands
agents/chief.agent.md     references switched to the commands
```

Also update the root `README.md` tool section and the roadmap in `docs/agentic-workflow.md`.
