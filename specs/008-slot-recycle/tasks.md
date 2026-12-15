---
description: "Tasks for closing an experiment and recycling its slots"
---

# Tasks: Close an experiment and recycle its slots

**Input**: [plan](plan.md), [spec](spec.md), [decisions](research.md), [CLI contract](contracts/ranger-recycle.md), [validation guide](quickstart.md).

**Tests**: Light, by constitution 1.2.0: the happy path and the major refusals.

## Phase 1: User Story 2 - Free a worktree for the next job (P1)

- [X] T001 [US2] Set Ranger's version to 0.3.0 in `tools/ranger/Ranger.csproj`.
- [X] T002 [P] [US2] Add a `RecycleResult` record to `tools/ranger/Models.cs` with the fields in the CLI contract.
- [X] T003 [US2] Add `RecycleAsync(workspaceId, discard)` to `tools/ranger/WorkspaceManager.cs`: refuse leased, needing-attention, locked,
  in-progress, external and (without discard) dirty slots; save the slot as needing attention, remove the worktree, delete the branch when discarding,
  then remove the slot's record.
- [X] T004 [US2] Add `recycle <workspace-id> [--discard]` and its readable output to `tools/ranger/Program.cs`;
  update the `cleanup_deferred` warning to say recycling frees slots and removal is not implemented.
- [X] T005 [US2] Add two tests to `tests/Ranger.Tests/OwnershipTests.cs`: a clean slot recycles, keeps its branch and is reused by the next acquire;
  a leased slot and a dirty slot are refused, and `--discard` then removes the changes and the branch.

## Phase 2: User Story 1 - Decide each job's fate in one reply (P1)

- [X] T006 [US1] Add a "Close the jobs" section to `agents/chief.agent.md`: the decision form, landing, preservation check, final memento,
  session archive, recycle and report; replace the "retained until cleanup exists" wording.
- [X] T007 [P] [US1] Add a close-out example to `skills/chief/usage.md`.

## Phase 3: Polish

- [X] T008 [P] Document `recycle` in `tools/ranger/README.md`, `skills/ranger/SKILL.md` and `skills/ranger/usage.md`.
- [X] T009 [P] Update `docs/run-an-experiment.md` (review and clean up) and the roadmap in `docs/agentic-workflow.md`.
- [X] T010 Run the Ranger tests and the CLI walkthrough in `quickstart.md`'s first section.
