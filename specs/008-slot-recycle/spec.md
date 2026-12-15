# Feature Specification: Close an experiment and recycle its slots

**Feature Branch**: None. Feature directory: `008-slot-recycle`.

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "What should happen when the experiment is finished? I should probably signal that to Chief, who should release the worktrees
to be used by other agents and branches. What would be the best way for such interaction, to close the experimentation loop?"
Decisions recorded in discussion: Chief asks for one decision per job in a form; Ranger frees a slot by recycling it, keeping the folder name
and app project for the next job; nothing is discarded without the user's explicit choice.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Decide each job's fate in one reply (Priority: P1)

After an experiment, Chief shows the comparison and asks me, for each job, whether to accept it, keep it for later, or discard it.
For an accepted job I choose how it lands: merge into the main branch, open a pull request, or commit only.
Chief carries out exactly that, then tells me which worktrees are free again.

**Why this priority**: Without a close-out, every experiment permanently uses up worktrees and leaves decisions scattered in chat.

**Independent Test**: Run a two-candidate experiment, answer the form with "accept A, merge" and "discard B",
and confirm A is in the main branch, B's changes and branch are gone, both worktrees are free, and both mementos record the decision.

**Acceptance Scenarios**:

1. **Given** finished jobs, **when** Chief returns its review, **then** it asks one form with a choice per job: accept (merge, pull request or commit only), keep, or discard.
2. **Given** an accepted job, **when** Chief lands it as chosen, **then** it frees the worktree only after confirming the work is in the target branch, pushed, or committed on its kept branch.
3. **Given** a job marked keep, **when** Chief closes the others, **then** that job's worktree, branch and session stay untouched.
4. **Given** a discarded job, **when** Chief closes it, **then** its uncommitted changes and its branch are removed and its worktree is freed.
5. **Given** any closed job, **when** I read its memento, **then** it records my decision and the outcome.

---

### User Story 2 - Free a worktree for the next job (Priority: P1)

A retained Ranger slot holds a reviewed candidate. Once its work is preserved or deliberately discarded, I want the slot freed,
so the next job can use it without raising the limit, and without a new app project or trust prompt.

**Why this priority**: Freeing slots is the missing half of the slot lifecycle; Chief's close-out depends on it.

**Independent Test**: Acquire and release a slot, recycle it, then acquire again and get the same slot folder name.

**Acceptance Scenarios**:

1. **Given** a released slot with no uncommitted changes, **when** I recycle it, **then** its worktree is removed, its branch and commits are kept,
   and the next acquisition can reuse its number and folder name.
2. **Given** a released slot with uncommitted changes, **when** I recycle it without discarding, **then** Ranger refuses and changes nothing.
3. **Given** a released slot, **when** I recycle it with an explicit discard, **then** its uncommitted changes and its branch are removed and the slot is freed.
4. **Given** a slot whose lease is still active, **when** I try to recycle it, **then** Ranger refuses until the lease is released.
5. **Given** a worktree Ranger does not own, **when** I try to recycle it, **then** Ranger refuses and changes nothing.

---

### Edge Cases

- Files the repository ignores, such as build output, are removed with the worktree; the result says how many there were.
- A slot that is locked by Git, or has a merge, rebase or similar operation in progress, is refused.
- An interrupted recycle leaves the slot needing attention instead of guessing what happened.
- A discarded job whose branch was already deleted still recycles; a missing branch is not an error.
- The freed folder disappears until the next acquisition recreates it; its app project stays registered and is reused.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Ranger MUST provide one command that recycles a released slot by workspace ID, following the shared tool interface.
- **FR-002**: Without an explicit discard, recycling MUST refuse a slot with uncommitted tracked changes or untracked non-ignored files, and MUST keep the slot's branch.
- **FR-003**: With an explicit discard, recycling MUST remove uncommitted changes and the slot's branch.
- **FR-004**: Recycling MUST refuse leased slots, slots needing attention, Git-locked slots, slots with an operation in progress, and worktrees Ranger does not own.
- **FR-005**: A recycled slot MUST stop counting against the limit, and the next acquisition MUST be able to reuse its number and folder name.
- **FR-006**: The result MUST report the slot, its branch, whether the branch was deleted, whether changes were discarded, and how many ignored entries were removed.
- **FR-007**: Chief MUST end an experiment or task review with one decision form per job: accept (merge, pull request or commit only), keep, or discard.
- **FR-008**: Chief MUST land accepted work only as chosen, confirm it is preserved, record the decision in the job's memento before freeing the slot,
  archive the job's worker session, and report which slots are free.
- **FR-009**: Chief MUST NOT discard a job, recycle with discard, or delete a branch unless the user chose discard for that job.
- **FR-010**: The Ranger README, the `ranger` and `chief` skills, Chief's profile, the experiment guide and the roadmap MUST describe the close-out.

### Key Entities

- **Decision**: The user's choice for one job: accept with a landing method, keep, or discard.
- **Recycled slot**: A slot number freed for reuse; its branch survives unless discarded.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Closing an experiment of any size takes one reply from the user.
- **SC-002**: After close-out, every accepted job's work is in its target, and every discarded job leaves no worktree or branch behind.
- **SC-003**: No uncommitted work is lost without an explicit discard for that job.
- **SC-004**: A freed slot is reused by the next job with no new app project and no limit change.

## Assumptions

- Removing a slot entirely, so it no longer has a number, is out of scope; recycling covers the common case.
- Ignored files in a slot are rebuildable output created during the job; they are removed with the worktree and counted in the result.
- Branch refs are kept by default; deleting a merged branch is left to the user or a later feature.
- Tests stay light, by constitution 1.2.0: the happy path and the major refusals.
