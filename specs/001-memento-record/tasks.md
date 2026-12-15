---
description: "Tasks for the Memento handoff record"
---

# Tasks: Memento handoff record

**Input**: Design documents in `specs/001-memento-record/`: [plan](plan.md), [spec](spec.md), [decisions](research.md), [data model](data-model.md),
[record contract](contracts/memento.md) and [validation guide](quickstart.md).

**Tests**: Included. The constitution requires contract changes to be covered by tests, and the plan adds focused contract cases to `tests/Clerk.Tests.ps1`.
The cases build records in memory and validate them with PowerShell's built-in `Test-Json`. They create no files and need no Git fixture.

**Organization**: One phase per user story. The schema and the test script are single files, so stories run in order, not in parallel.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: The user story the task serves (US1, US2, US3)
- Field citations such as `Memento.status` refer to [data-model.md](data-model.md) and the [record contract](contracts/memento.md)

---

## Phase 1: Setup

**Purpose**: Create the schema file and the test helpers every story uses.

- [X] T001 Create `tools/clerk/memento.schema.json` as a JSON Schema draft 2020-12 document with a title and description.
  Require the top-level fields listed in [contracts/memento.md](contracts/memento.md), set `additionalProperties: false` at every object level,
  and set `Memento.schemaVersion` to the integer constant `2`. Add `$defs` for a nonblank string, a 64-digit hexadecimal SHA-256 value,
  an absolute Windows path (drive or UNC) and a UTC timestamp.
  Narrowing: the timestamp accepts a trailing `Z` or `+00:00`, so the round-trip format Clerk already writes stays valid.
  Narrowing: rejecting unknown properties makes a misspelled field fail validation instead of being silently ignored.
- [X] T002 [P] Add memento helpers to `tests/Clerk.Tests.ps1` next to the existing fixture helpers.
  Add `$mementoSchema` pointing to `tools\clerk\memento.schema.json` and include it in the required-file check.
  Add `New-MementoRecord`, which returns an ordered hashtable equal to the synthetic example in [contracts/memento.md](contracts/memento.md).
  Add `Test-MementoRecord([Collections.IDictionary]$Record)`, which serializes with `ConvertTo-Json -Depth 8` and returns the
  `Test-Json -Schema` result with errors suppressed.

---

## Phase 2: Foundational

No additional prerequisites. Phase 1 provides the schema skeleton and the helpers.

**Checkpoint**: The existing Clerk checks still pass after T002, because no new case runs yet.

---

## Phase 3: User Story 1 - Pick up an interrupted assignment (Priority: P1) 🎯 MVP

**Goal**: A memento identifies the job, owner, assignment, checkout, worker, status, blockers and next action as fields, and keeps the reasoning in one note.

**Independent Test**: The contract example and a successor record validate. A missing next action, blocking without a blocker and a misspelled field fail.

### Tests for User Story 1

> Write these cases first and confirm they fail against the skeleton schema.

- [X] T003 [US1] In `tests/Clerk.Tests.ps1`, add a `Test-Case` for memento handoff fields. Assert that `New-MementoRecord` validates
  and that a successor record with a different `worker.sessionId` and the same job, owner and worktree validates.
  Assert that a missing `nextAction`, `status: blocked` with an empty `blockers` list and a misspelled top-level property each fail.
  Light by developer direction: one happy path plus the most important negatives for helper tooling.

### Implementation for User Story 1

- [X] T004 [US1] In `tools/clerk/memento.schema.json`, define the job and handoff fields: `Memento.jobId`, `Memento.owner`, `Memento.savedAtUtc`,
  `Memento.nextAction` and `Memento.note`, plus `Memento.assignment.kind`, `.reference`, `.scope`, `.authority` and `.limits`.
  Use the definitions in [data-model.md § Job and handoff](data-model.md#job-and-handoff) and [contracts/memento.md](contracts/memento.md).
- [X] T005 [US1] In `tools/clerk/memento.schema.json`, define `Memento.worker.state`, `.sessionId`, `.leaseId` and `.reason`,
  `Memento.status` and `Memento.blockers`. Use [data-model.md § Job and handoff](data-model.md#job-and-handoff) for the status values and
  [contracts/memento.md](contracts/memento.md) for the conditional rules on `worker.reason` and `blockers`.
- [X] T006 [US1] In `tools/clerk/memento.schema.json`, define `Memento.candidate.worktree`, `.repository`, `.state` and `.fingerprint`
  for an observed candidate, and `Memento.checks` as an object keyed by nonblank check IDs.
  Use [data-model.md § Candidate and verification](data-model.md#candidate-and-verification) and [contracts/memento.md](contracts/memento.md).
  Leave check entries unconstrained until T008 and the unknown candidate until T010.

**Checkpoint**: Run the Clerk suite. The US1 cases and the existing checks pass.

---

## Phase 4: User Story 2 - Tell what was actually verified (Priority: P2)

**Goal**: Each agreed check has one entry for its latest known attempt. Only an observed entry carries an outcome, and it names the candidate it tested.

**Independent Test**: An empty `checks` object validates. A `not-run` entry claiming a pass and an observed entry without its tested candidate fail.

### Tests for User Story 2

- [X] T007 [US2] In `tests/Clerk.Tests.ps1`, add a `Test-Case` for memento check references. Assert that an empty `checks` object validates.
  Assert that a `not-run` entry carrying `outcome: passed` fails and that an observed entry without `testedFingerprint` fails.

### Implementation for User Story 2

- [X] T008 [US2] In `tools/clerk/memento.schema.json`, add a `$defs/check` definition and apply it to every value of `Memento.checks`.
  Use one variant per `Memento.checks[].source`: `observed`, `not-run`, `reported-only` and `missing`.
  The observed variant defines `Memento.checks[].path`, `.sha256`, `.outcome`, `.attemptedAtUtc`, `.testedFingerprint` and `.reason`.
  The other variants define `Memento.checks[].reporter`, `.claim` and `.reason` as the contract requires.
  Use [data-model.md § Candidate and verification](data-model.md#candidate-and-verification) and [contracts/memento.md](contracts/memento.md).
  Narrowing: each variant rejects the properties of the others, so only an observed entry can carry an outcome.

**Checkpoint**: Run the Clerk suite. The US1 and US2 cases and the existing checks pass.

---

## Phase 5: User Story 3 - Recognize an unreliable handoff (Priority: P3)

**Goal**: An unsupported version or an incomplete observation cannot pass as a valid, fully observed handoff.

**Independent Test**: A version-1 record fails. An unknown candidate validates only with a null fingerprint and a stated reason.

### Tests for User Story 3

- [X] T009 [US3] In `tests/Clerk.Tests.ps1`, add a `Test-Case` for unreliable mementos. Assert that `schemaVersion: 1` fails.
  Assert that an unknown candidate with null `fingerprint` and `repository` and a stated reason validates, and that one without reasons fails.

### Implementation for User Story 3

- [X] T010 [US3] In `tools/clerk/memento.schema.json`, add the unknown variant of `Memento.candidate`, covering `Memento.candidate.state`,
  `.fingerprint`, `.repository` and `.reasons`. Use [data-model.md § Candidate and verification](data-model.md#candidate-and-verification)
  and [contracts/memento.md](contracts/memento.md). Keep `Memento.candidate.worktree` required in both variants.

**Checkpoint**: Run the Clerk suite. All memento cases and the existing checks pass.

---

## Phase 6: Polish and Documentation

**Purpose**: Describe the shipped contract without claiming that Clerk writes it yet.

- [X] T011 [P] Add a "Memento format (version 2)" section to `tools/clerk/README.md` that links `memento.schema.json`.
  Explain the three identities: the record revision is the SHA-256 of the saved bytes, the candidate fingerprint identifies the code, and each
  check's `sha256` identifies its evidence file. Explain the latest-attempt rule, unverified history and the rejection of unknown properties.
  State that the current helpers still write and read version-1 checkpoints only, and that the `clerk` commands come with
  [specs/002-clerk-commands](../002-clerk-commands/spec.md).
- [X] T012 [P] Add a short paragraph to `skills/clerk/SKILL.md` saying the memento format is defined in `tools/clerk/memento.schema.json`,
  that today's helpers do not write it, and that agents keep using the checkpoint helpers until the `clerk` commands exist.
  The field list may guide what an authored checkpoint note covers.
- [X] T013 [P] In `docs/agentic-workflow.md`, mark the Memento contract as defined in the roadmap table and the Components table,
  and note that Clerk's commands will write it.
- [X] T014 [P] Update the Memento sentence under Components in `README.md` so it says the format is defined but not yet written by Clerk.
- [X] T015 Run the validation guide in `specs/001-memento-record/quickstart.md` from the repository root.
  Expect `True` for the contract example and `False` for the version-1 variant, then review the listed synthetic variations.
- [X] T016 Run `tests/Clerk.Tests.ps1` with Windows error dialogs suppressed, using the command in `AGENTS.md`, and confirm it
  reports the original 23 checks plus the new memento cases with no failures.

---

## Dependencies and Execution Order

- **Setup (T001, T002)**: No dependencies. T002 can run alongside T001.
- **US1 (T003-T006)**: Depends on Setup. T003 comes first, then T004, T005 and T006 in order, because they edit the same schema file.
- **US2 (T007-T008)**: Depends on US1, because check entries live inside `Memento.checks` defined in T006.
- **US3 (T009-T010)**: Depends on US1, because the unknown variant extends the candidate defined in T006. It does not depend on US2.
- **Polish (T011-T016)**: T011-T014 depend on all stories and can run in parallel. T015 and T016 run last.

## Parallel Example

```text
Setup:  T001 (schema skeleton)  |  T002 (test helpers)
Polish: T011 (Clerk README)  |  T012 (Clerk skill)  |  T013 (roadmap)  |  T014 (README)
```

Stories edit the same two files, so they run in order.

## Implementation Strategy

1. Complete Setup and US1, then stop and run the Clerk suite. This is the MVP: a valid handoff can be identified and resumed from its fields and note.
2. Add US2, so evidence entries cannot claim more than they observed.
3. Add US3, so unsupported versions and unknown observations are rejected or labeled.
4. Finish with documentation and the two validation runs. Do not advertise `clerk` commands until [Clerk](../002-clerk-commands/spec.md) implements them.

## Notes

- Schema validation proves the record's shape, not that a check ran, a worker stopped or evidence still exists. Clerk owns those comparisons.
- Cross-record rules, such as distinct jobs for parallel worktrees, are reviewed with the synthetic variations in the validation guide.
