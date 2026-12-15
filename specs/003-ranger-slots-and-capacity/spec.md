# Feature Specification: Ranger slot names and capacity

**Feature Branch**: None. Feature directory: `003-ranger-slots-and-capacity`.

**Created**: 2026-12-14

**Status**: Draft

**Input**: User description: "When you run chief for the first time in a repo session, it should ask for its configuration: the maximum number of worktrees for the repo (default 5) and the location for the worktrees (default root E:\ranger, with subfolders {repo-name}-{suffix} where the suffix is a number 1..N)."
Layout chosen in discussion: keep one pool folder per repository under the root, and name the slots inside it, such as `E:\ranger\agentkit\agentkit-1`.
Follow-up: "There already would be 5 active worktrees (with limit of 5). Chief would report that it can't proceed ... and I would then instruct chief to increase the limit to, let's say 10."
Scope chosen in discussion: only the capacity can change; the name and pool folder stay fixed after registration.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Recognize a slot by its name (Priority: P1)

Chief starts each worker by adding its Ranger slot to the Copilot app as a project, and the app names a project after its folder.
Today every slot is called `slot-01`, `slot-02` and so on, so the sidebar shows several identical names from different repositories.
I want each slot's folder name to say which repository it belongs to and which slot it is, so I can tell workers apart at a glance.

**Why this priority**: Telling workers apart is the reason for the change; without it, running jobs in two repositories is confusing.

**Independent Test**: Register a repository named `agentkit` with its pool at `E:\ranger\agentkit` and acquire two slots.
Their folders are `agentkit-1` and `agentkit-2`, and a slot added to the app appears under that name.

**Acceptance Scenarios**:

1. **Given** a newly registered repository named `agentkit`, **when** the first slot is acquired,
   **then** its path is `<pool>\agentkit-1`.
2. **Given** slots 1 and 2 are in use, **when** another slot is acquired, **then** its path is `<pool>\agentkit-3`.
3. **Given** two registered repositories, **when** one slot is acquired in each,
   **then** their folder names differ even though both are slot 1.
4. **Given** a slot added to the app as a project, **when** the user looks at the project list, **then** the project name identifies the repository and slot number.

---

### User Story 2 - Keep slots made before the change safe (Priority: P2)

Someone may already have a pool with slots named `slot-01`.
Those folders can hold unreviewed candidates, so Ranger must not rename, move or delete them to fit the new names.

**Why this priority**: Preserving work comes first, but no such pools exist on the author's machine, so this is a safety net rather than a migration.

**Independent Test**: Take a catalog with a slot at the old path, run the updated Ranger and confirm the slot's folder and files are unchanged.

**Acceptance Scenarios**:

1. **Given** a pool with a slot at an old-style path, **when** the user runs `ranger list` or `ranger doctor`,
   **then** the result names the old layout as the reason the repository needs attention.
2. **Given** that state, **when** a new slot is requested for the repository, **then** Ranger refuses and leaves every existing folder unchanged.

---

### User Story 3 - Raise the limit when every slot is still needed (Priority: P1)

After a while, every slot of a repository holds a running job or a candidate I have not decided about, and a new job cannot get a slot.
Chief tells me the pool is full and shows what each slot holds.
When I decide all of them are still needed, I tell Chief to raise the limit, for example from 5 to 10, and the next job gets a slot.

**Why this priority**: Without it, a full pool stops all new work in that repository until cleanup exists, and the only workaround is a new registration.

**Independent Test**: Register a repository with a limit of 1, acquire one slot, and confirm a second acquisition is refused as exhausted.
Raise the limit to 2 and confirm the second acquisition succeeds, while the first slot and its files are unchanged.

**Acceptance Scenarios**:

1. **Given** a full pool, **when** the user raises the limit,
   **then** the next acquisition gets the next slot number, and existing slots, leases and files are unchanged.
2. **Given** slots up to `agentkit-7` exist, **when** the user lowers the limit to 7 or more, **then** the change is accepted.
3. **Given** slots up to `agentkit-7` exist, **when** the user lowers the limit below 7,
   **then** Ranger refuses, names the highest slot in use, and changes nothing.
4. **Given** the user asks for the limit the repository already has, **when** the command runs, **then** it succeeds without changing anything.
5. **Given** a repository that needs attention, **when** the user changes the limit, **then** Ranger refuses until the problem is resolved.

---

### Edge Cases

- A repository name whose part before the first period is a Windows device name, such as `nul` or `con.app`, would give slot folders Windows cannot use;
  registration refuses it with the existing invalid-input error.
- Names differ only in case, such as `policy` and `Policy`: registration already refuses the second, so slot names stay unique.
- More than nine slots: numbers are not padded, so `agentkit-10` follows `agentkit-9`; names stay unique, and the listing order is not part of the contract.
- A folder with the next slot's name already exists in the pool: the existing uncataloged-content check reports it, and nothing is adopted or overwritten.
- A limit of zero or a negative number is refused with the existing invalid-input error.
- Two limit changes, or a limit change and an acquisition, run at the same time: Ranger's existing state lock applies them one after the other.
- A lower limit that is still at least the highest slot in use leaves free slot numbers below it, which later acquisitions reuse as before.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Ranger MUST create each new slot directly inside the repository's pool, in a folder named `<registered name>-<slot number>`,
  with slot numbers starting at 1 and not padded.
- **FR-002**: Slot numbering, capacity, workspace IDs, leases and every command option MUST stay as they are; only the slot folder name changes.
- **FR-003**: Registration MUST refuse a repository name that cannot be a Windows folder name, using the existing invalid-input error.
- **FR-004**: Ranger MUST NOT rename, move or delete a slot whose recorded path uses the old naming.
  `list`, `inspect` and `doctor` MUST report that repository as needing attention, and say the slot uses the old layout.
  `acquire` MUST refuse new slots in that repository.
- **FR-005**: The JSON results MUST keep their current shape; only the `path` values reflect the new names.
- **FR-006**: The Ranger README, the `ranger` skill, Chief's profile and the experiment guide MUST describe the new layout and the limit change.
- **FR-007**: Ranger MUST let the user change a registered repository's slot limit with one explicit command, such as `ranger repo set <name> --max-slots <n>`,
  with the same `--state-root` and `--json` options as every other command.
- **FR-008**: A new limit MUST be refused when it is lower than the highest slot number in use, and the refusal MUST name that slot.
- **FR-009**: Changing the limit MUST NOT create, move or change any slot, lease or file; it changes only the recorded limit.
- **FR-010**: The result MUST report the previous and the new limit; repeating the same request MUST succeed without a change.
- **FR-011**: The repository name and pool folder MUST stay unchangeable after registration.

### Key Entities

- **Slot**: A worktree Ranger creates for one job, identified by repository and slot number; its folder name now carries both.
- **Pool**: The folder that holds one repository's slots, such as `E:\ranger\agentkit`; unchanged by this feature.
- **Registration**: A repository's Ranger configuration: name, main checkout, pool folder and slot limit. Only the limit can change after registration.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: For every slot, the repository and slot number can be read from the folder name alone, with no lookup.
- **SC-002**: Slots from different repositories never share a folder name, and so never share an app project name.
- **SC-003**: Upgrading Ranger changes no file in any existing slot.
- **SC-004**: Every command a caller used before the change works with the same arguments afterwards.
- **SC-005**: After a full pool's limit is raised, the next job gets a slot with one command and no other change to the repository's setup.

## Assumptions

- No Ranger repository is registered on the author's machine yet (checked on 2026-12-14), so no live pool needs migrating.
- Each repository keeps its own pool folder; a single shared folder for all repositories' slots was considered and rejected
  because it would require reworking pool ownership and the overlap and foreign-content checks.
- Chief's first-run setup, which asks for the repository name, the root folder and the capacity before registering,
  is a change to Chief's profile. It uses this feature's layout but is not part of it.
- Pools created before this change can be recovered by registering again with a new, empty pool; the old slots stay on disk until the user decides.
- Changing the name or pool folder is left for the cleanup feature: with named slots, either change would move worktrees that may hold unreviewed work.
- Chief changes the limit only on the user's explicit instruction; deciding whether a slot is still needed stays with the user.
