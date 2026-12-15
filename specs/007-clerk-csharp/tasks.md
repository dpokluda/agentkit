---
description: "Tasks for Clerk on the shared tool interface"
---

# Tasks: Clerk on the shared tool interface

**Input**: [plan](plan.md), [spec](spec.md), [decisions](research.md), [CLI contract](contracts/clerk-cli.md), [validation guide](quickstart.md).

**Tests**: Light, by developer direction and constitution 1.2.0: the happy path and the major refusals only.

## Phase 1: Setup

- [X] T001 Create `tools/clerk/Clerk.csproj` like Ranger's: .NET 10 executable, System.CommandLine 2.0.0, JsonSchema.Net, version 0.1.0,
  command name `clerk`, and `memento.schema.json` as an embedded resource.
- [X] T002 [P] Create `tests/Clerk.Tests/Clerk.Tests.csproj` like Ranger's test project, referencing the Clerk project and running it as a process.

## Phase 2: User Stories 1 and 2 - Clerk on the shared interface, same behavior (P1) 🎯 MVP

- [X] T003 [US2] Port path, record, lock and atomic-write helpers from `Clerk.Common.ps1` to `tools/clerk/Records.cs`.
- [X] T004 [US2] Port the Git candidate fingerprint to `tools/clerk/Candidate.cs`, keeping the basis byte layout (research: Fingerprint compatibility).
- [X] T005 [US2] Port `save`, `show`, `status` and `verify` to `tools/clerk/Commands.cs` with the same messages, codes and result fields.
- [X] T006 [US1] Write `tools/clerk/Program.cs`: System.CommandLine commands and kebab-case options from the contract, `--` for `verify`,
  response files off, the JSON envelope and readable output, and parse errors as `invalid_arguments`.
- [X] T007 [US1] [US2] Add tests in `tests/Clerk.Tests/ClerkTests.cs`: `--version`; save, show and status round trip; verify pass and fail;
  refusals for a stale revision, a Clerk-owned field and an in-checkout destination; an old option is `invalid_arguments`.
- [X] T008 [US2] Check fingerprint compatibility against the PowerShell Clerk, then delete `clerk.ps1`, `Clerk.Common.ps1`,
  `tools/clerk/clerk` and `tests/Clerk.Tests.ps1`.

## Phase 3: User Story 3 - Install Clerk like Ranger (P2)

- [X] T009 [US3] In `scripts/Install-AgentKit.ps1`, build and copy Clerk like Ranger, record its hash, clear it by hash,
  and replace the earlier Windows Clerk launchers and Unix Clerk link that the installer recognizes.

## Phase 4: Polish

- [X] T010 [P] Update `tools/clerk/README.md`, `skills/clerk/SKILL.md`, `agents/chief.agent.md`, `docs/run-an-experiment.md`, `README.md` and `AGENTS.md`.
- [X] T011 [P] Mark the feature done in `docs/agentic-workflow.md` and update `AGENTS.md`'s repository map.
- [X] T012 Run the Clerk and Ranger tests and the installer `-WhatIf` preview from `quickstart.md`.

## Dependencies

T001 before everything; T003 and T004 before T005; T005 before T006 and T007; T008 after T007; T009 after T006; T010-T012 last.
