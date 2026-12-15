---
description: "Tasks for the Clerk commands"
---

# Tasks: Clerk commands for handoff and verification

**Input**: Design documents in `specs/002-clerk-commands/`: [plan](plan.md), [spec](spec.md), [decisions](research.md), [data model](data-model.md),
[command contract](contracts/clerk-cli.md) and [validation guide](quickstart.md).

**Tests**: Light, by developer direction: the happy path and the main refusals only.
Existing cases in `tests/Clerk.Tests.ps1` are ported to the new entry point where their behavior remains, and at most six new cases are added.

**Organization**: One phase per user story. Most tasks edit `tools/clerk/clerk.ps1`, `tools/clerk/Clerk.Common.ps1` or `tests/Clerk.Tests.ps1`,
so stories run in order.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: The user story the task serves (US1, US2, US3)
- Field citations such as `Draft.checks` refer to [data-model.md](data-model.md)
- Command names, error codes and exit codes refer to the [command contract](contracts/clerk-cli.md)

---

## Phase 1: Setup

**Purpose**: Create the entry script and the test helpers every story uses.

- [X] T001 Create `tools/clerk/clerk.ps1` with comment-based help covering its purpose, each parameter and an example per command.
  Declare one `param()` block: `Command` at position 0, limited to `save`, `show`, `status` and `verify`, plus `Path`, `Draft`, `Worktree`,
  `ExpectedRevision`, `Job`, `Executable`, `ArgumentList`, `Evidence` and the `Json` switch.
  Set `$ErrorActionPreference = 'Stop'`, dot-source `Clerk.Common.ps1`, and dispatch to one function per command.
  Catch errors, write the envelope or a readable message to stdout, write diagnostics to stderr, and `exit` with the contract's code.
- [X] T002 [P] In `tests/Clerk.Tests.ps1`, add `$clerk` for `tools\clerk\clerk.ps1` and an `Invoke-Clerk` helper.
  It runs the script with `-Json` and returns the exit code and the parsed envelope.
  Add `New-FixtureDraft`, which writes a valid draft for the fixture's job to its private folder.
  Switch `Save-Fixture`, `Get-FixtureStatus` and `Invoke-FixtureCheck` to call `clerk save`, `clerk status` and `clerk verify` through `Invoke-Clerk`.

---

## Phase 2: Foundational

**Purpose**: Shared helpers, and `verify`, which status scenarios need to produce real evidence.

- [X] T003 In `tools/clerk/Clerk.Common.ps1`, add the shared functions the commands use.
  `New-ClerkError` carries a contract error code and exit code. `Get-ClerkRevision` returns a file's SHA-256 (`data-model.md` `Memento.revision`).
  `Read-ClerkRecord` reads JSON without date conversion, validates a version 2 record against `memento.schema.json`,
  recognizes a version 1 checkpoint as legacy, and reports anything else as unsupported.
  `Write-ClerkFileAtomically` moves the lock, temporary file, replacement and readback logic out of `tools/clerk/Save-Checkpoint.ps1` unchanged.
- [X] T004 In `tools/clerk/clerk.ps1`, implement `verify` by moving the logic of `tools/clerk/Invoke-LocalVerification.ps1` into a function.
  Keep the `verification.json` format at version 1 (`data-model.md` `Verification attempt`).
  Replace its throws with contract codes: `invalid_arguments` (2), `unsafe_destination` and `evidence_exists` (3),
  and `verification_unsuccessful` (4) after evidence is written for a failed, blocked or stale attempt. Return the record and `evidencePath`.

**Checkpoint**: The ported verify helper produces evidence through `clerk verify`.

---

## Phase 3: User Story 1 - Leave a handoff and read it in another session (Priority: P1) 🎯 MVP

**Goal**: `clerk save` turns a draft into a validated memento and refuses unsafe or conflicting updates. `clerk show` reads it back without the checkout.

**Independent Test**: Save, then show with the worktree unavailable. A stale revision, a caller-written result and a version 1 checkpoint are refused.

### Tests for User Story 1

- [X] T005 [US1] In `tests/Clerk.Tests.ps1`, add three cases.
  A round trip: save, rename the worktree away, then `show` returns the note and a revision equal to the file's hash.
  A refused update: saving again with an outdated revision exits `3` with `stale_revision` and leaves the file unchanged;
  a draft with an `observed` check exits `2` with `clerk_owned_field`.
  A legacy checkpoint: `show` returns `legacy: true` for a version 1 file, and `save` to it exits `3` with `legacy_checkpoint`.
- [X] T006 [US1] In `tests/Clerk.Tests.ps1`, port "Missing destinations fail without prompting or creating defaults",
  "Actual replacement failure is surfaced and preserves the previous checkpoint", "Missing parents and in-checkout destinations are refused before writing"
  and "Junction aliases cannot redirect runtime writes into a repository" to assert exit codes and error codes instead of thrown messages.
  Delete "Save preserves the complete authored note and verifies JSON readback", "Only an inspected same-owner version can be updated"
  and "User edits and unrelated existing documents are preserved"; the T005 cases replace them.

### Implementation for User Story 1

- [X] T007 [US1] In `tools/clerk/clerk.ps1`, implement `save`. Read the draft (`data-model.md` `Draft`) and refuse Clerk-owned fields.
  Turn each `Draft.checks` evidence reference into an observed entry from its `verification.json`.
  Refuse evidence from another worktree with `foreign_evidence`. Record a missing or unreadable file as `missing` with an `evidence_missing` warning.
  Observe the candidate, build the record, validate it, then check the destination: a version 1 file is `legacy_checkpoint`;
  an existing record requires `ExpectedRevision` and the same `jobId`, `owner` and worktree (`data-model.md` `Memento.revision`).
  Write with `Write-ClerkFileAtomically`. An unconfirmed readback is `persistence_unverified`.
- [X] T008 [US1] In `tools/clerk/clerk.ps1`, implement `show`: return `path`, `revision`, the record and `legacy`, without reading the worktree or evidence.
  A missing file and an unsupported file get distinct error codes.

**Checkpoint**: Run the Clerk suite. The US1 cases and the retained save cases pass.

---

## Phase 4: User Story 2 - Decide which checks to trust on resume (Priority: P1)

**Goal**: `clerk status` reports whether the handoff and each check still cover the live code, without running anything.

**Independent Test**: In the A-to-B scenario, after the edit and a new save, the handoff is current and the pass on A is stale.
A different job ID reports `unknown`.

### Tests for User Story 2

- [X] T009 [US2] In `tests/Clerk.Tests.ps1`, add two cases.
  The A-to-B scenario from the [validation guide](quickstart.md): `verify` passes on A, `save`, `status` shows both current;
  edit to B, both stale; save again, handoff current and the check `stale`, with zero current passes.
  The wrong-record case: `status` with a different job ID returns `record: unknown`, a missing file returns `record: missing`, and both exit `0`.
  Delete "Missing, wrong-owner, wrong-location and corrupt status stay explicit"; this case replaces it.
- [X] T010 [US2] In `tests/Clerk.Tests.ps1`, port "Candidate fingerprints stay stable in fresh PowerShell processes",
  "Relative paths, trailing separators and Windows path casing identify the same candidate", "Tracked content and index-only changes invalidate coverage",
  "Inherited Git index overrides cannot hide changes in the actual candidate", "Added, changed and deleted non-ignored untracked content invalidates coverage",
  "Ignored content is an explicit limitation, never claimed as covered", "Unavailable Git persists useful notes and reports unknown candidate evidence"
  and "Submodules, sparse modes and nested repositories are explicit unknowns" to read the handoff state from `status`.

### Implementation for User Story 2

- [X] T011 [US2] In `tools/clerk/clerk.ps1`, implement `status` as defined in `data-model.md` `Status observation`.
  A different job ID or an unsupported record is `unknown` with no comparison. The handoff compares the saved and live candidates.
  Each observed check re-reads its evidence and sets `Status observation.coverage`; other entries report `none`.
  Return exit `0` whenever the inquiry completes.

**Checkpoint**: Run the Clerk suite. The US1 and US2 cases and the retained candidate cases pass.

---

## Phase 5: User Story 3 - Capture a check for later review (Priority: P2)

**Goal**: `clerk verify` keeps the original evidence for every attempt and reports through the contract's exit codes.

**Independent Test**: Passing, failing, blocked and code-changing attempts each leave evidence, and only the passing, unchanged attempt exits `0`.

### Tests for User Story 3

- [X] T012 [US3] In `tests/Clerk.Tests.ps1`, port "Passing native command preserves stdout/stderr, literal arguments and actual cwd",
  "Failed native command stays failed with its true exit code and both logs", "Failure exits nonzero through the documented PowerShell script entry point",
  "Both output pipes are drained without truncation or deadlock",
  "A zero-exit command changing candidate content leaves stale evidence and fails the helper",
  "Launch failures remain blocked and evidence directories are never reused"
  and "Read-only capture runs no hooks, changes no Git state, and creates no evidence in source".
  Assert exit codes and `verification_unsuccessful` or `evidence_exists` instead of thrown messages.

### Implementation for User Story 3

- [X] T013 [US3] In `tools/clerk/clerk.ps1`, add the readable `verify` summary: outcome, exit code, freshness and evidence path.
  Fix any contract gaps the ported cases expose.

**Checkpoint**: Run the Clerk suite. All cases pass.

---

## Phase 6: Polish and Documentation

**Purpose**: Remove the old scripts and switch every reference to the commands.

- [X] T014 Delete `tools/clerk/Save-Checkpoint.ps1`, `tools/clerk/Get-CheckpointStatus.ps1` and `tools/clerk/Invoke-LocalVerification.ps1`.
  Remove functions in `tools/clerk/Clerk.Common.ps1` that no longer have a caller.
- [X] T015 [P] Rewrite `tools/clerk/README.md` around the four commands: syntax, draft format, output envelope, exit and error codes,
  status meanings and the absence of a time limit for `verify`. Update its Memento section: `clerk save` now writes mementos.
- [X] T016 [P] Update `skills/clerk/SKILL.md`: replace the script examples with the commands and explain the draft.
  Remove the instruction not to write mementos.
- [X] T017 [P] Update `agents/chief.agent.md` so its checkpoint section refers to `clerk save`, `clerk status` and `clerk verify`.
- [X] T018 [P] Update `README.md` (Components and the Clerk part of Local workflow tools), `docs/agentic-workflow.md` (Components and roadmap)
  and `AGENTS.md` (repository map) to describe the `clerk` command.
- [X] T019 Run the validation guide in `specs/002-clerk-commands/quickstart.md` and confirm the expected states and refusals.
- [X] T020 Run `tests/Clerk.Tests.ps1` with Windows error dialogs suppressed, using the command in `AGENTS.md`, and confirm no failures.

---

## Dependencies and Execution Order

- **Setup (T001, T002)**: No dependencies. T002 can run alongside T001.
- **Foundational (T003, T004)**: Depends on T001. T004 needs T003. Status tests need `verify` to produce real evidence.
- **US1 (T005-T008)**: Depends on Foundational.
- **US2 (T009-T011)**: Depends on US1, because status reads mementos written by `save`.
- **US3 (T012-T013)**: Depends on Foundational. It can run before US2 if needed, since it edits different cases.
- **Polish (T014-T020)**: T014 after all stories. T015-T018 can run in parallel. T019 and T020 run last.

## Parallel Example

```text
Setup:  T001 (entry script)  |  T002 (test helpers)
Polish: T015 (Clerk README)  |  T016 (skill)  |  T017 (Chief profile)  |  T018 (README, roadmap, AGENTS.md)
```

## Implementation Strategy

1. Complete Setup, Foundational and US1, then run the suite. This is the MVP: a handoff can be saved safely and read in a new session.
2. Add US2, the core value: deciding which checks still cover the code.
3. Add US3, so `verify` reports through exit codes instead of thrown errors.
4. Remove the old scripts last, after every retained case passes through the new entry point.

## Notes

- New test cases stay within the plan's limit of six: T005 adds three and T009 adds two. Everything else is ported.
- Do not add a time limit to `verify`; it comes with Night Shift.
