# Tasks: Cross-Platform Tool Setup

**Input**: Design documents from `specs/004-cross-platform-tool-setup/`

**Prerequisites**: plan.md, spec.md, research.md, data-model.md, contracts/installer.md, quickstart.md

## Phase 1: Setup

**Purpose**: Establish safe, repeatable installer test infrastructure.

- [X] T001 Create `tests/Install-AgentKit.Tests.ps1` with disposable checkout and home fixtures, PowerShell subprocess helpers, and cleanup that never targets the real home.

## Phase 2: Foundational

**Purpose**: Provide Unix command entry points required by the installer.

- [X] T002 [P] Add executable `tools/clerk/clerk` launcher that invokes `clerk.ps1`, forwards arguments, and returns its exit status.
- [X] T003 [P] Add executable `tools/ranger/ranger` launcher that invokes the published Ranger assembly, forwards arguments, and returns its exit status.

## Phase 3: User Story 1 - Use AgentKit tools on macOS and Linux (Priority: P1)

**Goal**: Install Ranger and make `ranger` and `clerk` available by name from new supported Unix shell sessions.

**Independent Test**: Install into a disposable current-user home, then verify both commands resolve and execute from fresh interactive login and non-login Bash or Zsh sessions.

### Tests for User Story 1

- [X] T004 [US1] Add installer tests in `tests/Install-AgentKit.Tests.ps1` for Bash and Zsh startup configuration, successful Ranger publishing, exact command names, argument forwarding, repeated-install idempotency, unsupported shells, and missing prerequisites.

### Implementation for User Story 1

- [X] T005 [US1] Extend `scripts/Install-AgentKit.ps1` to detect macOS/Linux, validate Bash or Zsh, publish Ranger for Unix, and persist an idempotent installer-owned PATH block for new shell sessions without changing Windows behavior.
- [X] T006 [P] [US1] Document Unix prerequisites, supported shells, command usage, and source-checkout behavior in `README.md`, `tools/ranger/README.md`, and `tools/clerk/README.md`.

**Checkpoint**: On a supported Unix host, a new default-shell terminal can resolve and run both commands without full paths.

## Phase 4: User Story 2 - Remove the tool setup (Priority: P2)

**Goal**: Make clearing the installation remove only installer-managed PATH configuration.

**Independent Test**: Clear a disposable install and verify marked blocks disappear, surrounding shell content remains unchanged, and published Ranger remains.

### Tests for User Story 2

- [X] T007 [US2] Add clear and WhatIf cases in `tests/Install-AgentKit.Tests.ps1` covering surrounding content preservation, unrelated PATH preservation, malformed markers, absent files, and retained publish output.

### Implementation for User Story 2

- [X] T008 [US2] Implement Unix clear behavior in `scripts/Install-AgentKit.ps1` that removes only validated installer-owned blocks from the supported shell startup files and retains published output.

**Checkpoint**: Clear removes the installer's command discovery setup without changing unrelated profile content or tool files.

## Phase 5: User Story 3 - Preserve isolated and Windows installation behavior (Priority: P3)

**Goal**: Keep isolated-home operations away from the real user's environment and preserve existing Windows setup.

**Independent Test**: Use a disposable home and verify no current-user shell configuration or build output is touched; run the existing Windows installer flow on Windows.

### Tests for User Story 3

- [X] T009 [US3] Add isolated-HomeRoot tests in `tests/Install-AgentKit.Tests.ps1` verifying install and clear neither build tools nor change the actual user's environment.
- [X] T010 [US3] Review the existing Windows-specific publish, registry PATH, `-Clear`, `-WhatIf`, and `-Force` paths in `scripts/Install-AgentKit.ps1`; record Windows execution as unverified when unavailable.

**Checkpoint**: Isolated operations remain isolated and the existing Windows behavior is preserved.

## Phase 6: Polish & Cross-Cutting Concerns

**Purpose**: Keep project guidance aligned and validate the complete behavior.

- [X] T011 [P] Update `skills/ranger/SKILL.md`, `skills/clerk/SKILL.md`, and `docs/agentic-workflow.md` to describe the implemented platform support accurately.
- [X] T012 Run `tests/Install-AgentKit.Tests.ps1`, the applicable Ranger and Clerk suites, and the platform-specific scenarios in `specs/004-cross-platform-tool-setup/quickstart.md`; report failures and unverified platforms in the completion report.

## Dependencies & Execution Order

### Phase Dependencies

- **Setup**: No dependencies.
- **Foundational**: Depends on Setup; launchers are prerequisites for Unix installation.
- **User Story 1**: Depends on Setup and Foundational.
- **User Story 2**: Depends on User Story 1 because it clears the shell blocks created by install.
- **User Story 3**: Depends on Setup; its isolated-home checks are independent of Unix clear implementation, while Windows validation requires Windows.
- **Polish**: Depends on all implementation stories.

### User Story Dependencies

- **US1 (P1)**: No dependency on another user story.
- **US2 (P2)**: Depends on US1's installer-owned block format and installed tool paths.
- **US3 (P3)**: Isolated-home checks can run independently after Setup; Windows preservation validation is platform-dependent.

### Parallel Opportunities

- T002 and T003 modify separate launcher files and can proceed in parallel.
- T006 documentation can proceed after the US1 contract is settled, independently of implementation in `scripts/Install-AgentKit.ps1`.
- T011 edits documentation files and can proceed after platform behavior is final.
- User Story 3 isolated-home tests can run independently of User Story 2's clear work.

## Parallel Example: Foundational Launchers

```text
Task: T002 Add tools/clerk/clerk launcher.
Task: T003 Add tools/ranger/ranger launcher.
```

## Implementation Strategy

### MVP First

Complete Setup and Foundational, then deliver US1. Verify both tools from fresh Bash/Zsh sessions on each host available for testing before proceeding.

### Incremental Delivery

Add US2 clear support after the install block format is stable, then verify isolated-home and Windows compatibility under US3. Finish by updating guidance and running all available checks.

## Notes

- Every task names the file or platform-specific check it changes.
- Keep tests on disposable checkouts and homes; never point them at the live user profile.
- Do not claim Windows or Linux validation unless the test actually ran on that platform.
