# Implementation Plan: Close an experiment and recycle its slots

**Branch**: `main` | **Spec Kit feature**: `008-slot-recycle` | **Date**: 2026-12-15 | **Spec**: [spec](spec.md)

## Summary

Add `ranger recycle <workspace-id> [--discard]`: it removes a released slot's worktree with Git's own worktree removal,
keeps the branch unless discarding, and deletes the slot's catalog record so the number is free. The next `acquire` recreates the same folder.
Add a close-out section to Chief: one decision form per job, then landing, recording, archiving and recycling.

## Technical Context

- **Platform:** .NET 10, System.CommandLine, installed Git, as Ranger today. No new dependency.
- **Storage:** The catalog loses the recycled slot's record; no new field or state. Ranger becomes version 0.3.0.
- **Testing:** Light: two MSTest cases in `tests/Ranger.Tests`, for the happy path and the main refusals.

## Constitution Check

[Constitution 1.2.0](../../.specify/memory/constitution.md): passed before and after design.

1. **Preserve work:** Uncommitted work is refused unless discarded explicitly; branches are kept by default; interrupted recycles need attention.
2. **Honest evidence:** The result reports what was removed, including ignored entries; Chief confirms preservation before recycling.
3. **Human authority:** Discard and landing happen only on the user's decision for that job.
4. **Proportional simplicity:** One command reusing Git's worktree removal; no planning step, no history store, no slot removal.
5. **Explicit contracts:** The [CLI contract](contracts/ranger-recycle.md) documents the command, result and errors.

## Project Structure

[Decisions](research.md) | [CLI contract](contracts/ranger-recycle.md) | [Validation guide](quickstart.md) | [Tasks](tasks.md)

- `tools/ranger/WorkspaceManager.cs`, `Program.cs`, `Models.cs`, `Ranger.csproj`; `tests/Ranger.Tests/OwnershipTests.cs`.
- `agents/chief.agent.md`, `skills/chief/usage.md`, `skills/ranger/SKILL.md`, `skills/ranger/usage.md`, `tools/ranger/README.md`,
  `docs/run-an-experiment.md`, `docs/agentic-workflow.md`.
