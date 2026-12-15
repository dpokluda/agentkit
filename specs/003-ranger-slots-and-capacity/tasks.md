---
description: "Tasks for Ranger slot names and capacity"
---

# Tasks: Ranger slot names and capacity

**Input**: Design documents in `specs/003-ranger-slots-and-capacity/`: [plan](plan.md), [spec](spec.md), [decisions](research.md),
[data model](data-model.md), [CLI contract](contracts/ranger-cli.md) and [validation guide](quickstart.md).

**Tests**: Light, by developer direction: the happy path and the main refusals only, added to the existing xUnit classes in `tests/Ranger.Tests/`.

**Organization**: One phase per user story. US1 and US3 are both P1; US1 comes first because the limit-change tests read slot paths.

## Format: `[ID] [P?] [Story] Description`

- **[P]**: Can run in parallel (different files, no dependency on an incomplete task)
- **[Story]**: The user story the task serves (US1, US2, US3)
- Field citations such as `Registration.maxSlots` refer to [data-model.md](data-model.md)
- Command names, error codes and exit codes refer to the [CLI contract](contracts/ranger-cli.md)

---

## Phase 1: Setup

- [X] T001 Set `<Version>` to `0.2.0` in `tools/ranger/Ranger.csproj`.

---

## Phase 2: User Story 1 - Recognize a slot by its name (Priority: P1) 🎯 MVP

**Goal**: New slots are created at `<pool>\<name>-<n>`.

**Independent Test**: Register `example` with a capacity of 2, acquire two slots, and confirm their paths end in `example-1` and `example-2`.

- [X] T002 [US1] In `tools/ranger/StateStore.cs`, change `SlotPath` to return `<PoolRoot>\<Name>-<index>` without padding (`data-model.md` `Slot.path`).
  Keep `WorkspaceId` unchanged (`data-model.md` `Slot.workspaceId`).
- [X] T003 [US1] In `tools/ranger/WorkspaceManager.cs` `RegisterAsync`, refuse a name whose part before the first period is a Windows device name
  (`con`, `prn`, `aux`, `nul`, `com1`-`com9`, `lpt1`-`lpt9`, any case) with `invalid_arguments` and exit 2 (`data-model.md` `Registration.name`).
  Extend the existing error message to mention the device names.
- [X] T004 [US1] In `tests/Ranger.Tests/SafetyTests.cs`, replace the hard-coded `slot-01` and `slot-02` paths with `example-1` and `example-2`.
- [X] T005 [US1] In `tests/Ranger.Tests/WorkspaceTests.cs`, add one test: two acquisitions return paths ending in `example-1` and `example-2`,
  and registering a repository named `nul` fails with `invalid_arguments`.

**Checkpoint**: `dotnet test .\tests\Ranger.Tests\Ranger.Tests.csproj` passes.

---

## Phase 3: User Story 3 - Raise the limit when every slot is still needed (Priority: P1)

**Goal**: `ranger repo set <name> --max-slots <n>` changes the limit, refusing values below the highest slot in use.

**Independent Test**: Register with a capacity of 1, acquire, see `pool_exhausted`, raise to 2, acquire again, then try to lower to 1 and see `limit_below_slots`.

- [X] T006 [P] [US3] In `tools/ranger/Models.cs`, add a `LimitChange` record with `Name`, `PoolRoot`, `PreviousMaxSlots`, `MaxSlots` and `HighestSlot`
  (`data-model.md` `LimitChange.name`, `LimitChange.poolRoot`, `LimitChange.previousMaxSlots`, `LimitChange.maxSlots`, `LimitChange.highestSlot`).
  Give it a short summary comment like the other result records.
- [X] T007 [US3] In `tools/ranger/WorkspaceManager.cs`, add `SetLimitAsync(name, maxSlots, token)`.
  Refuse a non-positive limit with `invalid_arguments` (exit 2) before taking the state lock.
  Under the lock, find the registration by name without case, or fail with `repo_not_found` (exit 2).
  Read the catalog and run `CheckPool`, so a repository that needs attention is refused.
  Take the highest slot index in the catalog, counting every slot state; refuse a lower limit with `limit_below_slots` (exit 3),
  naming that slot's path (`data-model.md` `Registration.maxSlots`).
  When the limit differs, save the registry with only that entry's `MaxSlots` replaced; when it is equal, write nothing.
  Return `LimitChange` with the previous and new limit.
- [X] T008 [US3] In `tools/ranger/Program.cs`, add `set` under `repo` with the `name` argument and a required `--max-slots`, bound to `SetLimitAsync`.
  In readable output, print the repository, the pool and `max slots: <previous> -> <new>`.
- [X] T009 [US3] In `tests/Ranger.Tests/OwnershipTests.cs`, add one test for the independent test above, also asserting that the first slot's files are unchanged
  and that repeating the same limit succeeds with equal previous and new values.

**Checkpoint**: `dotnet test .\tests\Ranger.Tests\Ranger.Tests.csproj` passes.

---

## Phase 4: User Story 2 - Keep slots made before the change safe (Priority: P2)

**Goal**: A catalog with an old `slot-NN` path is reported with a specific message, and nothing in the pool changes.

**Independent Test**: Edit a fixture catalog so a slot's path is the old `slot-01` path, run `list`, and confirm the message and unchanged files.

- [X] T010 [US2] In `tools/ranger/StateStore.cs` `ReadCatalog`, before the generic invalid-slot check, detect a slot whose recorded path equals
  `<PoolRoot>\slot-<NN>` for its index and throw `Attention` with a message that it uses the layout from before Ranger 0.2.0
  and that registering again with a new, empty pool is the way forward (`data-model.md` `Slot.path`).
- [X] T011 [US2] In `tests/Ranger.Tests/SafetyTests.cs`, add one test: acquire a slot, rename its catalog path to the old form with the existing `EditAsync` helper,
  and confirm `list` and `acquire` fail with `state_needs_attention` and the old-layout message, and the pool snapshot is unchanged.

**Checkpoint**: `dotnet test .\tests\Ranger.Tests\Ranger.Tests.csproj` passes.

---

## Phase 5: Polish

- [X] T012 [P] Update `tools/ranger/README.md`: slot paths (`slot-01` examples become `<name>-<n>`), version `0.2.0`, the `repo set` command,
  its result and `limit_below_slots`, the device-name rule, the old-layout message, and remove "no configuration-update command".
- [X] T013 [P] Update `skills/ranger/SKILL.md`: add `ranger repo set` to the examples and say the name and pool are fixed after registration.
- [X] T014 [P] Check `agents/chief.agent.md` and `docs/run-an-experiment.md` against the contract: slot paths, `repo set` and its refusal.
  Remove Chief's fallback sentence about a Ranger version without `repo set`.
- [X] T015 [P] In `docs/agentic-workflow.md`, mark the feature done in the roadmap.
- [X] T016 Run `dotnet build .\tools\ranger\Ranger.csproj` and `dotnet test .\tests\Ranger.Tests\Ranger.Tests.csproj`, then the walkthrough in `quickstart.md`.

---

## Dependencies and execution order

- T001 first. US1 (T002-T005) before US3 (T006-T009), because T009 asserts the new slot paths. US2 (T010-T011) after US1, since it detects the old path.
- T002, T010 share `StateStore.cs`; T003, T007 share `WorkspaceManager.cs`; T004, T011 share `SafetyTests.cs`: run those in order.
- T006 can run in parallel with T002-T005. T012-T015 can run in parallel after T011.

## Implementation strategy

US1 alone gives recognizable slots and is a usable increment. US3 removes the full-pool dead end. US2 is a safety net with no existing pools to protect.
