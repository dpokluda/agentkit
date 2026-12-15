# Tasks: PowerShell Command Discovery

**Input**: `specs/005-powershell-command-discovery/` design documents.

## Phase 1: Setup

Existing installer and test infrastructure require no new setup.

## Phase 2: Foundational

No separate foundational work.

## Phase 3: User Story 1 - Use the tools in PowerShell (Priority: P1)

**Goal**: Discover both tools in a new PowerShell session with profiles enabled.
**Independent Test**: Install into a disposable current home and start PowerShell without inherited tool paths.

- [X] T001 [US1] Add real PowerShell startup, repeat, clear, malformed-profile, preview, and isolated-home regression cases in `tests/Install-AgentKit.Tests.ps1`.
- [X] T002 [US1] Implement the managed profile block lifecycle from `data-model.md` in `scripts/Install-AgentKit.ps1`, preserving existing Unix shell and Windows behavior.

## Phase 4: Polish

- [X] T003 Update `README.md`, `tools/ranger/README.md`, and `tools/clerk/README.md` for PowerShell startup and `-NoProfile`.
- [X] T004 Run `tests/Install-AgentKit.Tests.ps1` and report platform coverage as described in `specs/005-powershell-command-discovery/quickstart.md`.

## Dependencies & Execution Order

T001 precedes T002; T003 can run after behavior is settled; T004 follows implementation and documentation.
MVP scope is User Story 1.
