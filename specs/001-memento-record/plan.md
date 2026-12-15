# Implementation Plan: Memento handoff record

**Branch**: `main` | **Spec Kit feature**: `001-memento-record` | **Date**: 2026-12-14 | **Spec**: [Memento](spec.md)

**Input**: [Clarified handoff requirements](spec.md#clarifications)

## Summary

Define one versioned JSON handoff per job and worktree. Keep decisions in an authored note and expose the facts Chief needs as fields.
Prove the contract with synthetic records, including a new handoff for B that references a pass on A.
Leave saving, reading, live comparisons and command changes to [Clerk](../002-clerk-commands/spec.md). Ranger needs no change.

## Technical Context

- **Platform and dependencies:** Windows, local disk, PowerShell 7 and built-in JSON support. No new runtime or package.
- **Storage and scale:** One private UTF-8 document per job, one entry per agreed check, no attempt history or embedded logs.
- **Performance:** Reading the saved record requires no checkout scan, network access or evidence reads.
- **Testing:** Validate the public record shape and review representative handoffs. Reuse Clerk's existing Git and verification coverage.

## Constitution Check

[Constitution 1.1.0](../../.specify/memory/constitution.md): passed before research and after design. No exceptions.

1. **Preserve work:** No migration or writes to existing records. Keep the stable owner distinct from the worker.
2. **Honest evidence:** Keep the original outcome and tested candidate. Missing or changed evidence cannot establish a pass.
3. **Human authority:** A record describes the assignment. It grants no permission to resume, accept or publish.
4. **Proportional simplicity:** Define the record without adding a tool, service, history store or duplicate verifier.
5. **Explicit contracts:** Version the format, test valid and invalid records, and document what the current helpers can read.

## Project Structure

### Documentation (this feature)

[Decisions](research.md) | [Data model](data-model.md) | [Record contract](contracts/memento.md) | [Validation guide](quickstart.md)

### Source Code (repository root)

During implementation, add the public schema at `tools/clerk/memento.schema.json` and focused contract cases to `tests/Clerk.Tests.ps1`.
Cover a task, a blocked experiment, missing observations and invalid records. Review cross-record rules using the validation guide.
Document the format in [Clerk's README](../../tools/clerk/README.md) and distinguish it from today's helpers in the [skill](../../skills/clerk/SKILL.md).
Update the [roadmap](../../docs/agentic-workflow.md) when the contract ships. Do not advertise new commands until Clerk implements them.
