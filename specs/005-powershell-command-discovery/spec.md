# Feature Specification: PowerShell Command Discovery

**Feature Branch**: `dpokluda-cross-platform-tool-install`

**Created**: 2026-12-15

**Status**: Superseded by [per-user command bin](../006-command-bin-setup/spec.md).

**Input**: On macOS, a new iTerm2 PowerShell session cannot find Ranger after installation.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Use the tools in PowerShell (Priority: P1)

As a macOS or Linux user who starts PowerShell directly, I want to run the installed tools by name.

**Why this priority**: Shell-specific setup does not reach PowerShell sessions started directly.

**Independent Test**: Install into a disposable home and start a fresh PowerShell session without inheriting the tool paths.

**Acceptance Scenarios**:

1. **Given** a successful install, **When** a new PowerShell session starts with profiles enabled, **Then** `ranger` and `clerk` resolve by name.
2. **Given** an existing PowerShell profile, **When** the user installs again or clears the installation, **Then** unrelated profile content remains unchanged and no managed configuration is duplicated.
3. **Given** PowerShell is the default shell, **When** the user installs, **Then** setup succeeds without requiring Bash or Zsh as the default.

### Edge Cases

- The PowerShell profile or its parent directories do not exist.
- The profile contains a malformed or ambiguous installer-owned block.
- The profile is disabled when PowerShell starts.
- The configured tool paths already appear in the session PATH.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Installation into the current user's home MUST make both commands available by name to new PowerShell sessions with profiles enabled on macOS and Linux.
- **FR-002**: Repeated installation MUST NOT duplicate installer-owned configuration or PATH entries.
- **FR-003**: Clear MUST remove only installer-owned configuration and preserve unrelated profile content and the published tools.
- **FR-004**: Preview and isolated-home operations MUST NOT change the current user's configuration.
- **FR-005**: The installer MUST refuse malformed managed configuration before making installation changes.
- **FR-006**: Existing Bash, Zsh, and Windows behavior MUST remain available.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: Both commands resolve in a fresh supported PowerShell session after installation.
- **SC-002**: Reinstall creates zero duplicate managed blocks or tool PATH entries.
- **SC-003**: Clear removes all installer-owned profile blocks while retaining all unrelated profile content.

## Assumptions

- PowerShell profiles are enabled; `-NoProfile` intentionally bypasses the setup.
- Ranger workspace operations remain Windows-only.
- Tool files remain in the checkout used by the installer.
