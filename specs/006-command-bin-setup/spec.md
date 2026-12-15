# Feature Specification: Per-User Command Bin

**Feature Branch**: `dpokluda-cross-platform-tool-install`

**Created**: 2026-12-15

**Status**: Draft

**Input**: Make AgentKit commands available from a per-user bin directory across macOS, Linux, and Windows.
Commands should target the checkout running the installer, independently of the content alias.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Run commands from a common bin (Priority: P1)

As a developer, I want one per-user command directory so I can use Ranger and Clerk without relying on a particular shell profile.

**Why this priority**: Shell-specific startup files do not cover every way a terminal can start.

**Independent Test**: Install into a disposable current home, put the command directory on a fresh process's PATH, and invoke both commands.

**Acceptance Scenarios**:

1. **Given** a successful install and the command directory on PATH, **When** a new shell starts, **Then** both commands resolve to the checkout that ran the installer.
2. **Given** the command directory is not on PATH on macOS or Linux, **When** installation finishes, **Then** the installer explains how to add it without requiring a supported default shell.
3. **Given** an independent content root, **When** the user installs, **Then** the commands still target the installer checkout while agent profiles continue to use the chosen content root.

### User Story 2 - Preserve and remove existing work (Priority: P2)

As a developer, I want installation and removal to preserve unrelated commands, shell configuration, and checkout files.

**Why this priority**: The bin directory and user profiles can contain unrelated work.

**Independent Test**: Use disposable homes containing unrelated commands and legacy installer blocks, then install, preview, and clear.

**Acceptance Scenarios**:

1. **Given** an unrelated command occupies a required location, **When** installation is attempted, **Then** the installer refuses to replace it.
2. **Given** a previous installer-owned shell block, **When** the user clears, **Then** the block and current installer-owned commands are removed without deleting unrelated content.
3. **Given** an isolated home or preview, **When** the installer runs, **Then** it leaves the actual user's environment and tools unchanged.

### Edge Cases

- An existing command with the same name is not owned by AgentKit.
- Checkout or home paths contain spaces or quotes.
- Shell startup configuration is malformed or has moved.
- The checkout moves or is removed after installation.
- Another command with the same name precedes AgentKit on PATH.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Installation MUST expose `ranger` and `clerk` through one per-user command directory on each supported platform.
- **FR-002**: Command entry points MUST target the checkout running the installer rather than the independently selected content root.
- **FR-003**: On Windows, installation MUST add the AgentKit command directory to the per-user PATH.
- **FR-004**: On macOS and Linux, installation MUST NOT add new shell profile blocks; when the directory is absent from the current PATH, it MUST explain manual setup.
- **FR-005**: An unknown default shell MUST NOT prevent installation.
- **FR-006**: Installation and clearing MUST NOT overwrite or remove unrelated commands or shell content.
- **FR-007**: Clear MUST remove recognized legacy installer-owned PATH configuration and owned command entries, preserving checkout files.
- **FR-008**: Isolated-home and preview operations MUST NOT change the actual user's environment or build tools.
- **FR-009**: Installation MUST report missing prerequisites, conflicting commands, and build failures.
- **FR-010**: Existing agent profile links and the content alias MUST retain their independent behavior.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Both commands resolve and run from a fresh process when the installed bin directory is on PATH.
- **SC-002**: Reinstall creates no duplicate command entries or PATH entries.
- **SC-003**: Clear preserves all unrelated command files, shell content, and checkout files.
- **SC-004**: An unsupported default shell does not prevent command setup.

## Assumptions

- Commands remain dependent on the checkout and required runtimes; moving the checkout requires reinstalling.
- Ranger workspace operations remain Windows-only.
- Existing legacy shell blocks are removed by explicit clear, not silently on install.
- Legacy Windows PATH entries have no ownership record and are left for manual review.
