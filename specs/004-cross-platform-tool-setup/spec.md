# Feature Specification: Cross-Platform Tool Setup

**Feature Branch**: `004-cross-platform-tool-setup`

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "There is install script under `scripts` folder which on Windows would compile the tools and add environmental path so that the tool can be ran from command line (without full path). Does this functionality exist under MacOS and Linux? It should!"

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Use AgentKit tools on macOS and Linux (Priority: P1)

As a developer installing AgentKit into my own home directory on macOS or Linux, I want the installer to prepare Ranger and make both Ranger and Clerk available by command name in new terminal sessions.

**Why this priority**: Without this, the tools are not convenient for local use on the platforms the user asked to support.

**Independent Test**: Install into a disposable home on macOS or Linux, start a new supported default shell, and verify both commands resolve by name.

**Acceptance Scenarios**:

1. **Given** a supported macOS or Linux environment with the required build prerequisites, **When** the user installs AgentKit into their own home, **Then** Ranger is built and both `ranger` and `clerk` resolve by name in a new terminal session.
2. **Given** one or both tools are already available from the installer's configured location, **When** the user runs the installer again, **Then** the user's environment configuration does not gain duplicate tool entries.

### User Story 2 - Remove the tool setup (Priority: P2)

As a developer who no longer wants the tools on my command line, I want the clear operation to remove only the setup created by the installer.

**Why this priority**: Users need a reliable way to undo the environment changes without losing the published tool or unrelated shell configuration.

**Independent Test**: Install into a disposable home, clear the installation, and verify in a new supported shell that the tools are no longer available through the installer's entries while unrelated configuration remains.

**Acceptance Scenarios**:

1. **Given** the installer has configured the tools for the current user's home, **When** the user clears the installation, **Then** the installer's PATH configuration is removed and the published Ranger files remain.
2. **Given** the user's PATH configuration includes unrelated entries, **When** the user clears the installation, **Then** those unrelated entries and shell configuration remain unchanged.

### User Story 3 - Preserve isolated and Windows installation behavior (Priority: P3)

As a developer using an isolated home directory or Windows, I want the installer to keep its existing safety and platform behavior.

**Why this priority**: Cross-platform support must not change behavior for existing Windows users or allow a test home to change the real user's environment.

**Independent Test**: Run the installer against an isolated home and verify that it does not change the actual user's environment; run existing Windows installer checks and verify their prior behavior.

**Acceptance Scenarios**:

1. **Given** `HomeRoot` is not the current user's home, **When** the user installs or clears AgentKit, **Then** the installer does not build tools or modify the real user's PATH configuration.
2. **Given** a Windows user runs the installer, **When** the installer installs or clears AgentKit, **Then** the existing Windows tool build and PATH behavior remains available.

### Edge Cases

- The required .NET SDK is missing or too old to build Ranger.
- The default shell is not one of the supported shells, or its startup configuration cannot be read or updated.
- The user's shell configuration already includes one or both tool directories.
- A tool directory or shell configuration entry was changed or removed manually before the clear operation.
- Installation targets an isolated `HomeRoot` rather than the current user's home.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: On macOS and Linux, installing into the current user's home MUST prepare Ranger and make both `ranger` and `clerk` available by command name in new terminal sessions.
- **FR-002**: The installer MUST persist the tool command availability for the user's supported default shell without requiring a full path to either tool.
- **FR-003**: Repeated installation MUST NOT add duplicate tool PATH entries or duplicate installer-owned shell configuration.
- **FR-004**: Clear MUST remove only the tool PATH configuration managed by the installer and MUST leave unrelated shell configuration and the published Ranger files intact.
- **FR-005**: When `HomeRoot` is not the current user's home, installation and clearing MUST NOT build tools or alter the current user's PATH configuration.
- **FR-006**: Existing Windows tool build, PATH, and clear behavior MUST remain available.
- **FR-007**: If required build prerequisites are missing, the installer MUST report the missing prerequisite and must not report successful tool setup.
- **FR-008**: The installer MUST report when the current platform or default shell is unsupported instead of silently claiming that command-line setup succeeded.

### Key Entities

- **Tool command setup**: The per-user configuration that makes Ranger and Clerk discoverable by command name in new terminal sessions.
- **Installer-managed PATH entry**: A tool directory entry that the installer can identify, avoid duplicating, and remove without changing unrelated PATH entries.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: On supported macOS and Linux systems, a new default-shell terminal resolves both `ranger` and `clerk` by name after one successful install.
- **SC-002**: A repeated install creates zero duplicate installer-managed PATH entries or shell configuration blocks.
- **SC-003**: After clear and starting a new default-shell terminal, neither tool is made available through the installer's configuration, and all unrelated PATH entries remain present.
- **SC-004**: An install using an isolated home changes zero PATH entries or shell startup configuration in the actual user's home.
- **SC-005**: Existing Windows installation and clear checks continue to pass without changing their expected behavior.

## Assumptions

- Users already have the prerequisites required by the installer and the tools.
- The initial Unix support targets the user's default Bash or Zsh shell on macOS and Linux.
- This feature adds installer and command discoverability support, not a port of Ranger's workspace operations; those operations continue to report `unsupported_platform` outside Windows.
- Tool setup remains scoped to the current user's home and the source checkout, rather than installing system-wide.
- Existing Windows behavior is part of the compatibility scope.
