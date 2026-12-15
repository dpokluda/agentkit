# Feature Specification: Clerk commands for handoff and verification

**Feature Branch**: None. Feature directory: `002-clerk-commands`.

**Created**: 2026-12-14

**Status**: Draft

**Input**: Give developers and Chief one way to save and read a memento, check what still applies and capture an approved local check.

## Clarifications

### Session 2026-12-14

- Q: Where does an observed check's result come from? → A: The caller names the check and its evidence file. Clerk reads the file and fills in the result.
- Q: What happens to the three existing helper scripts? → A: `clerk` replaces them. Version 1 checkpoints can still be shown, but not updated.
- Q: How does the caller give `clerk save` the handoff content? → A: One draft JSON file. Clerk adds what it observes and validates the whole record.
- Q: Should `clerk verify` stop a check that runs too long? → A: Not in this feature. It waits for the command; a time limit comes with Night Shift.
- Q: What must the caller supply to `clerk status`? → A: The memento path and the expected job ID. Clerk uses the record's own worktree.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Leave a handoff and read it in another session (Priority: P1)

At a checkpoint I want to save the decisions, evidence references and next step for my job.
Later I want to read exactly what was saved, even if the original checkout is no longer available.

**Why this priority**: A handoff must survive the session that produced it.

**Independent Test**: Save a handoff, close the session and read it from a new one without the chat or access to the checkout.

**Acceptance Scenarios**:

1. **Given** an approved destination and a handoff, **when** I run `clerk save`, **then** I receive the verified location and record revision.
2. **Given** an unavailable checkout, **when** I run `clerk show`, **then** I can read the original note without a claim that it is current.
3. **Given** an intervening edit, **when** I save against the revision I read earlier, **then** Clerk refuses the update and preserves the edit.
4. **Given** a failed write or unconfirmed readback, **when** I ask whether I can end the session, **then** Clerk does not claim the new handoff is saved.
5. **Given** a draft with a misspelled or missing field, **when** I run `clerk save`, **then** Clerk refuses it and names the problem, and nothing is written.

---

### User Story 2 - Decide which checks to trust on resume (Priority: P1)

Before relying on a handoff I want to know whether the work has changed and which checks still cover it.
I should not have to rerun a check to find out what it covered.

**Why this priority**: A recent note can cite a successful test of an older candidate.

**Independent Test**: Start with recorded evidence for A, edit an uncommitted file to produce B and save a fresh memento pointing to the original evidence.
Inspect status before and after the new save without running a check.

**Acceptance Scenarios**:

1. **Given** both the handoff and passing check cover A, **when** I inspect A with `clerk status`, **then** both are current.
2. **Given** the edit to B, **when** I inspect the old handoff, **then** both the handoff and the check are stale.
3. **Given** a new handoff for B, **when** it still cites the pass on A, **then** only the handoff is current. The original pass is stale.
4. **Given** a failure on B, a missing result and a check not run, **when** I inspect B, **then** I see three distinct gaps and no current pass.
5. **Given** the checkout cannot be inspected, **when** I request status, **then** Clerk reports unknown coverage and the reason, not a clean checkout.
6. **Given** a stale handoff, **when** Chief requests a machine-readable status, **then** the versioned result reports staleness without mixing in diagnostics.
7. **Given** a caller who names a check's evidence file at save time, **when** the memento is saved,
   **then** its outcome, attempt time, tested candidate and file hash come from that file, not from the caller.

---

### User Story 3 - Capture a check for later review (Priority: P2)

I want to run one agreed check in a particular checkout and preserve the result, even if the command fails.

**Why this priority**: Reviewers need the original evidence, not just my summary.

**Independent Test**: Run an approved passing command, a failing command and one that changes the candidate.
Review each result without creating a memento.

**Acceptance Scenarios**:

1. **Given** an approved command and a new evidence location, **when** I run `clerk verify`, **then** I receive a reference I can include in a later save.
2. **Given** a nonzero exit, **when** I inspect the attempt, **then** the failure, actual exit code and both output streams are available.
3. **Given** a check that edits the code and exits successfully, **when** I inspect its result, **then** it passed but does not verify the edited code.
4. **Given** the command cannot start after preflight, **when** capture succeeds, **then** the attempt is blocked with a reason and no invented exit code.

### Edge Cases

- Two writers update the same record revision. Only the first accepted update can replace it.
- Another owner, job or checkout uses the same path. `clerk save` refuses the update even if the branch name matches.
- `clerk status` is given a job ID that differs from the memento's. It reports `unknown` and compares nothing.
- A required result is missing, unreadable, from another checkout or supported only by a worker's statement. None counts as a current pass.
- An existing version 1 checkpoint lacks the information needed for a memento. `clerk show` displays it as a legacy record.
  `clerk save` refuses to update or convert it; the caller starts a new memento at a new location.
- A destination would redirect into a source checkout, or an evidence location already exists. Clerk refuses before running a command or writing evidence.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Clerk MUST provide `save`, `show`, `status` and `verify` as the only public interface for checkpoints and verification.
  The `Save-Checkpoint.ps1`, `Get-CheckpointStatus.ps1` and `Invoke-LocalVerification.ps1` scripts MUST be removed in the same change,
  and the Clerk skill, Clerk README and Chief profile MUST refer to the new commands.
  Each operation MUST work with explicit job inputs without requiring Ranger, a running worker or the original conversation.
- **FR-002**: `clerk save` MUST preserve the authored handoff and explicit evidence references under the [Memento contract](../001-memento-record/spec.md).
  The caller supplies one draft file with the authored fields: job, owner, assignment, worker, status, blockers, next action, note and check references.
  Clerk MUST add the save time, the observed candidate and the observed check results, then validate the complete record before writing it.
  A draft that fails validation MUST be refused with the reasons, and nothing is written.
  It MUST observe the specified candidate at save time or record why coverage is unknown. It MUST NOT execute checks or refresh their results.
  For a check that ran, the caller supplies only the check ID and the path to its verification file.
  Clerk MUST read that file and record the outcome, attempt time, tested candidate and file hash from it; it MUST NOT accept those values from the caller.
  If the file is missing or unreadable, Clerk MUST record the check as `missing` with the reason and report it in the save result.
  Clerk MUST refuse a verification file from a different worktree than the job's.
- **FR-003**: Writes MUST use an authorized private destination outside source checkouts.
  Missing authority, an unsafe destination or an unavailable parent MUST cause a refusal without a fallback location.
- **FR-004**: An update MUST match the job, owner, checkout and last inspected record revision.
  Clerk MUST refuse conflicts, unrelated files, unsupported records and attempts to recreate a missing record as an update.
  A failed replacement MUST leave the previous record intact.
- **FR-005**: Clerk MUST confirm a save by reading it back. Success identifies the owner, location, capture time and revision.
  If the result cannot be confirmed, Clerk MUST distinguish uncertain persistence from a confirmed failure to write.
- **FR-006**: `clerk show` MUST present the saved record and revision without depending on live worktree or evidence access.
  It MUST distinguish a missing record from an unreadable or unsupported one and MUST NOT attest to current coverage.
- **FR-007**: `clerk status` MUST take the memento path and the expected job ID, and compare against the worktree recorded in the memento.
  It MUST report record presence separately from its freshness.
  Report `missing` for confirmed absence, `unknown` for a different job ID or unavailable comparisons, `stale` for changed work and `current` for a match.
  Include the location, last verified save time when known, comparison basis and reasons for gaps.
- **FR-008**: Status MUST assess each agreed check separately against the live candidate, not the date or freshness of the memento.
  A current pass requires an observed pass with matching before, after and current candidates and accessible supporting evidence.
  A known change makes the result stale. Missing or uncertain observations cannot establish a match.
  Preserve the original outcome and distinguish missing evidence, reported-only results and checks not run.
- **FR-009**: `show` and `status` MUST be read-only and local. They MUST NOT run checks, change records, contact external services or search unrelated jobs.
  Neither a current record nor a passing check establishes permission to resume, an idle worker or human acceptance.
- **FR-010**: `clerk verify` MUST run only the supplied approved command, once, with its exact arguments in the selected checkout.
  Invalid inputs or an occupied evidence destination MUST stop the operation before execution.
  Clerk MUST NOT infer additional commands, retry automatically or alter the memento.
  It waits for the command to finish and has no time limit; its documentation MUST say so.
- **FR-011**: Each attempted check MUST preserve the evidence described by Memento FR-007 in a new private location when capture is possible.
  Distinguish a successful exit, a failed exit and a blocked attempt. Report capture failures explicitly.
  A successful exit with changed or unknown coverage MUST NOT be reported as successful verification of the current work.
- **FR-012**: Each command MUST provide a readable result and a versioned machine-readable option, with diagnostics separate from results.
  Refusals, failed operations and unsuccessful verification MUST return a nonzero exit status.
  A completed status inquiry MUST return zero even when it finds stale or missing evidence. Callers must inspect the findings.

### Key Entities *(include if feature involves data)*

- **[Memento](../001-memento-record/spec.md)**: The job record Clerk saves and reads. Its content and meaning belong to the record specification.
- **Verification attempt**: One execution or blocked launch and its original evidence. A later assessment does not rewrite it.
- **Status observation**: A comparison at a particular time between the work as it stands, the saved handoff and each referenced attempt.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: A fresh reviewer can recover the complete note and next action from one saved record without reopening the original conversation or checkout.
- **SC-002**: Across the three stages of the A-to-B example, reviewers can identify exactly when the handoff and test result each become stale.
  Saving the new note produces zero additional current passes.
- **SC-003**: All conflicting or unsafe saves in the scenarios leave the existing material unchanged. No unconfirmed write is reported as a successful save.
- **SC-004**: For passing, failing, blocked and code-changing attempts, a reviewer can identify both the outcome and what it proves in all four cases.
- **SC-005**: Repeated inspections cause zero executions, network requests or changes to the work, handoff or original evidence.

## Assumptions

- The developer or Chief selects one authorized destination per job and requests capture at a decision, blocker, work boundary or handoff.
  Before resuming, the caller checks status and reconciles worker activity separately. No automatic capture hook is assumed.
- The current coverage boundary excludes ignored files, external dependencies and the environment.
  Callers stop other writers during observation and record any relevant inputs outside that boundary.
- `clerk` replaces the three helper scripts. How it is packaged and invoked belongs in the plan.
  Automatic migration of version 1 checkpoints, historical archives, worker supervision, Night Shift, a time limit for `verify`
  and changes to Ranger's release contract are out of scope.
