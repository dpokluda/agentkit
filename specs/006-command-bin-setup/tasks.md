# Tasks: Per-User Command Bin

**Input**: `specs/006-command-bin-setup/` design documents.

## Phase 1: Setup

Existing installer and test infrastructure require no new setup.

## Phase 2: Foundational

No separate foundational work.

## Phase 3: User Story 1 - Run commands from a common bin (Priority: P1)

**Goal**: Discover checkout-backed commands through one per-user bin.
**Independent Test**: Install into a disposable current home and invoke both commands with the bin on PATH.

- [X] T001 [US1] Add shared-bin and shell-independent discovery tests in `tests/Install-AgentKit.Tests.ps1`.
- [X] T002 [US1] Make the Unix launchers resolve linked entry points in `tools/ranger/ranger` and `tools/clerk/clerk`.
- [X] T003 [US1] Configure checkout-backed command entries and PATH guidance in `scripts/Install-AgentKit.ps1`, applying `data-model.md` Installed command entry fields Location, Target, Ownership, and Lifecycle.
- [ ] T004 [US1] Implement Windows command bin and user PATH handling in `scripts/Install-AgentKit.ps1`, preserving Clerk's PowerShell argument behavior.
  Windows implementation is present but has not been exercised on Windows.

## Phase 4: User Story 2 - Preserve and remove existing work (Priority: P2)

**Goal**: Preserve unrelated bin entries and shell content while clearing owned setup.
**Independent Test**: Install and clear in disposable homes with existing files and legacy profile blocks.

- [X] T005 [US2] Adapt safety, preview, isolated-home, and legacy-clear cases in `tests/Install-AgentKit.Tests.ps1`.
- [X] T006 [US2] Refuse conflicts and clear only owned entries and legacy blocks in `scripts/Install-AgentKit.ps1`, applying `data-model.md` Legacy PATH block fields Location, Validation, and Lifecycle.

## Phase 5: Polish

- [X] T007 Update `README.md`, `tools/ranger/README.md`, `tools/clerk/README.md`, and directly related skills and workflow documentation.
- [ ] T008 Run `tests/Install-AgentKit.Tests.ps1` and platform-specific checks from `specs/006-command-bin-setup/quickstart.md`; report unavailable platforms.
  macOS checks passed; Linux and Windows checks remain unrun.

## Dependencies & Execution Order

T001 precedes T002 and T003; T004 follows the command-bin contract.
T005 and T006 depend on the command lifecycle and complete before T007 and T008.
The MVP is User Story 1 with its safety constraints.
