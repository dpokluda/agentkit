# Feature Specification: Memento handoff record

**Feature Branch**: None. Feature directory: `001-memento-record`.

**Created**: 2026-12-14

**Status**: Draft

**Input**: Preserve enough of an assignment for a fresh session to pick it up without replaying the conversation or trusting an old test result.

## Clarifications

### Session 2026-12-14

- Q: Who owns the memento across sessions? → A: The job owner stays the same. Track worker sessions separately.
- Q: What can Clerk read without interpreting prose? → A: Job, owner, checkout, worker, status, blockers, next action and checks are separate fields.
- Q: Which attempts does a memento reference? → A: Only the latest known attempt per agreed check, with no fallback to an earlier pass.
- Q: What survives missing or replaced evidence? → A: The original outcome, time and tested candidate remain visible as unverified history.
- Q: How are alternatives in separate worktrees organized? → A: Each has its own job and memento. Both refer to the same assignment.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Pick up an interrupted assignment (Priority: P1)

I return to a task after a session ends. I need to find the right checkout, understand why we chose this approach and know what I can safely do next.
At a checkpoint, the person or agent doing the work leaves one current record, the memento.

**Why this priority**: A plan explains what we intended to build. It cannot tell the next worker where we stopped.

**Independent Test**: Give a new reviewer only a sample memento and access to the referenced work.
Ask them to locate the candidate, explain one rejected alternative and identify the next authorized action.

**Acceptance Scenarios**:

1. **Given** a partially implemented task, **when** a reviewer reads its memento, **then** they can distinguish completed work from the remaining task.
2. **Given** a blocked experiment, **when** a new session reads the record, **then** it can explain the decision needed and who must make it.
3. **Given** an active worker at capture, **when** another session resumes, **then** it knows which worker to check before allowing another writer.
4. **Given** the prior worker has stopped, **when** an authorized successor updates the latest revision, **then** the worker changes but the owner does not.
5. **Given** a blocked task, **when** Chief reads only the structured fields, **then** it can identify the blocker and next action without parsing the note.

---

### User Story 2 - Tell what was actually verified (Priority: P2)

I need to distinguish a test that passed on the code I am reviewing from a pass on an earlier version, a worker's claim and a check nobody ran.

**Why this priority**: An accurate description of the latest edit is not evidence that anyone tested it.

**Independent Test**: Review a handoff for candidate B with a passing check on A, a failed check on B and an outstanding check.
Identify the basis for each result without consulting the original worker.

**Acceptance Scenarios**:

1. **Given** tests passed on A, **when** a new memento describes B, **then** the reference still identifies A as the tested candidate.
2. **Given** a failed check and a second check not run, **when** both are recorded, **then** a reader can distinguish failure from lack of execution.
3. **Given** only a worker's claim of success, **when** the record is reviewed, **then** the claim is attributed and the missing evidence is explicit.
4. **Given** a pass followed by a failure on the same code, **when** the next checkpoint is saved, **then** it references only the failure for that check.
5. **Given** a linked result disappears or changes, **when** a reviewer reads the handoff, **then** the original summary remains visible but unverified.

---

### User Story 3 - Recognize an unreliable handoff (Priority: P3)

I need to tell whether a record belongs to this assignment and whether I have enough information to rely on it.

**Why this priority**: A familiar branch name or a recent save can make the wrong record look convincing.

**Independent Test**: Compare handoffs for two checkouts of the same revision and a third record with incomplete observations.

**Acceptance Scenarios**:

1. **Given** two approaches to one task in separate checkouts at the same revision, **when** a reviewer compares their mementos,
   **then** both reference the same task but identify distinct jobs, checkouts and evidence.
2. **Given** a checkout that could not be inspected, **when** the note is preserved, **then** the decisions remain readable and the coverage gap has a reason.

### Edge Cases

- A job has no approved checks. The record distinguishes this from an assignment with required checks still outstanding.
- A new file changes without a commit. The two candidates must be distinguishable even if the branch and revision are unchanged.
- A record is incomplete or from an unsupported version. A reader must not infer missing facts or treat it as a valid current handoff.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: A memento MUST identify its format version, job, owner, capture time and the specific saved revision of the record.
  The owner MUST remain stable for the life of the job. A change of worker session MUST NOT require an ownership transfer.
  The record revision identifies an edit to the memento, independently of the code revision.
- **FR-002**: The record MUST identify the approved task or experiment, scope, limits and authority by reference or summary.
  It MUST refer to the authoritative spec and tasks when they exist rather than maintain a second backlog.
- **FR-003**: The record MUST identify the actual repository and worktree, the candidate observed there and any limits on that observation.
  Each job MUST have one worktree and one current memento. Separate worktrees for the same assignment MUST have distinct job identities and mementos.
  It MUST distinguish changes to the checked-out revision, staged work, tracked files and non-ignored new files, or explain why it cannot.
- **FR-004**: Job, owner, checkout, worker, status, blockers, next action and checks MUST be separate fields readable without interpreting prose.
  One authored note MUST describe progress, remaining work, consequential decisions and their reasons.
  Include rejected alternatives when relevant and distinguish a proposal from a decision.
  The note need not repeat facts already captured in the fields.
- **FR-005**: The record MUST distinguish in-progress, blocked, failed, stopped and ready-for-review work from human acceptance.
  It MUST report the last known worker state and available session or lease references without treating them as proof of current activity.
- **FR-006**: Each agreed check MUST be identifiable and linked to its supporting evidence or marked as not run, reported only or missing evidence.
  For a repeated check, the memento MUST represent only the latest known attempt at capture, even if it failed, was blocked or lacks evidence.
  It MUST NOT fall back to an earlier pass. Replacing a reference leaves prior evidence intact outside the memento.
  If no checks were agreed, the record MUST say so.
- **FR-007**: A verification reference MUST identify the check and lead to the original command, working directory, timing, outcome, exit code if observed,
  output locations and candidate observations before and after the check. Gaps MUST remain explicit.
  Each reference MUST include enough information to detect a different record at the same location and retain the original outcome, time and tested candidate.
  If the original cannot be verified, the summary MUST be labeled as unverified history. It cannot establish a current pass.
  A later checkpoint MUST NOT change the original result or substitute the newly observed candidate for the tested one.
- **FR-008**: The memento MUST separate observed facts from reported claims and record why any required observation is unknown.
  Its capture time MUST NOT stand in for a verification time or a guarantee of freshness.
- **FR-009**: A memento MUST use references instead of embedding credentials, raw logs, transcripts or copies of the worktree.
  Only references permitted within the job's privacy boundary belong in the record.

### Key Entities *(include if feature involves data)*

- **Job**: One attempt at an assignment in one worktree. It may span multiple worker sessions.
- **Memento**: The current handoff for one job. A checkpoint is the event that creates or updates it.
- **Candidate**: The particular state of work in a specific checkout, including uncommitted changes.
- **Verification reference**: A link to the original evidence for the latest known attempt and a short historical summary, not a copy of the full record.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: For both a task and an experiment, a new reviewer can identify scope, location, progress, rationale and next action without chat history.
- **SC-002**: In the mixed-evidence example, a reviewer correctly attributes all three checks and counts zero passes on B.
- **SC-003**: In two checkouts of the same revision and one incomplete observation, a reviewer identifies the correct checkout or explicit gap in every case.
- **SC-004**: Updating an unchanged job twice leaves one current handoff and does not change the time or candidate of any referenced check.
- **SC-005**: For both missing and replaced evidence, a reviewer can recover the original summary and counts neither result as a verified pass.

## Assumptions

- The developer designates a private location for each job. A fresh session has that location and authorized access to the referenced work.
- The record is a handoff, not a backup, an archive, a grant of authority or a way to restore an agent's internal state.
- This feature defines what the record means. Clerk owns saving, reading, comparing and verifying it.
  The record can be reviewed independently of Clerk or Ranger using representative handoffs.
