# Feature Specification: Clerk on the shared tool interface

**Feature Branch**: None. Feature directory: `007-clerk-csharp`.

**Created**: 2026-12-15

**Status**: Draft

**Input**: User description: "I noticed that the tools (APIs/contracts) are not consistent.
`ranger --version` prints a version; `clerk --version` fails with 'Command must be save, show, status or verify.'
I think it would be good if all tools that we create follow the same approach (they all leverage System.CommandLine library)."
Decision recorded in discussion: rewrite Clerk in C# with System.CommandLine,
and make the shared interface a constitution rule (version 1.2.0) for all current and future AgentKit tools.

## User Scenarios & Testing *(mandatory)*

### User Story 1 - Use Clerk the same way as Ranger (Priority: P1)

I, or Chief, use several AgentKit tools in one job. Today Ranger answers `--help` and `--version` and takes `--state-root` and `--json`,
while Clerk takes PowerShell-style parameters such as `-Path` and `-Json` and rejects `--version`.
I want Clerk to behave like Ranger, so I learn one way of calling tools and Chief's instructions follow one pattern.

**Why this priority**: The inconsistency is the reason for the feature, and every caller meets it on the first command.

**Independent Test**: Run `clerk --version`, `clerk --help` and `clerk show --help`; each succeeds and has the same shape as Ranger's output.
Run `clerk show --path <missing.json> --json` and get the same envelope and exit code as today.

**Acceptance Scenarios**:

1. **Given** Clerk is installed, **when** I run `clerk --version`, **then** it prints its version and exits with 0.
2. **Given** Clerk is installed, **when** I run `clerk --help` or `clerk <command> --help`, **then** it lists the commands or that command's options.
3. **Given** an unknown command or option, **when** I run Clerk, **then** it exits with 2 and, with `--json`, writes one envelope with `invalid_arguments`.
4. **Given** any Clerk command, **when** I pass its options, **then** they are lowercase kebab-case, such as `--path`, `--expected-revision` and `--json`.

---

### User Story 2 - Keep every handoff and check working (Priority: P1)

Mementos and verification evidence already exist for jobs. Chief relies on the meaning of each command, result field, error code and exit code.
The rewrite changes how Clerk is called, not what it does.

**Why this priority**: A rewrite that changes behavior would break saved jobs and Chief's handoffs, which matters as much as the new interface.

**Independent Test**: Run the same scenarios as today's Clerk tests through the new tool: save, show, status and verify,
with the happy path and the main refusals, and compare results field by field.

**Acceptance Scenarios**:

1. **Given** a memento saved by the PowerShell Clerk, **when** the new Clerk runs `show` or `status`, **then** it reads it and reports the same results.
2. **Given** a draft and a worktree, **when** I run `save`, **then** the memento is validated against the same schema, and the same fields are added.
3. **Given** a stale revision, a different job, an unsafe destination or a draft with a Clerk-owned field, **when** I run `save`,
   **then** Clerk refuses with the same error code and exit code as today, and writes nothing.
4. **Given** an approved command, **when** I run `verify`, **then** it runs once without a shell, with the exact arguments,
   and records the same evidence files and fingerprints as today.

---

### User Story 3 - Install Clerk like Ranger (Priority: P2)

The installer copies Ranger into `~/.local/bin` as one file. Clerk is reached through launchers that call PowerShell.
After the rewrite, Clerk is installed the same way as Ranger, and the launchers go away.

**Why this priority**: It removes the remaining `cmd.exe` and PowerShell launcher quirks, but Clerk already works through them.

**Independent Test**: Run the installer into the real home with `-WhatIf` and confirm it plans one Clerk binary and no launchers.

**Acceptance Scenarios**:

1. **Given** a current-home install, **when** the installer runs,
   **then** `clerk` in `~/.local/bin` is a single file it copied, recognized by its recorded hash.
2. **Given** an earlier install with Clerk launchers, **when** the installer runs again,
   **then** it replaces only its own launchers and leaves other files alone.
3. **Given** `-Clear`, **when** the installer runs, **then** it removes only the Clerk copy whose hash it recorded.

---

### Edge Cases

- `verify` needs a command with its own arguments, which may start with dashes, such as `dotnet test --no-build`; they must reach the command unchanged.
- An argument with spaces, quotes or an empty value must reach the verified command exactly as given.
- An existing script or agent that still calls the old parameters, such as `-Path`, fails with `invalid_arguments`; nothing guesses the old meaning.
- A memento written by the old Clerk, including a version 1 checkpoint, is read with the same results as before.
- Clerk launched without PowerShell installed still works; PowerShell is no longer needed to run it.

## Requirements *(mandatory)*

### Functional Requirements

- **FR-001**: Clerk MUST follow the constitution's shared tool interface: `--help`, `--version`, lowercase kebab-case options,
  `--json` with the common envelope, results on stdout, diagnostics on stderr, and exit codes 0, 2, 3 and 4.
- **FR-002**: Clerk MUST keep its four commands, `save`, `show`, `status` and `verify`, with the same meaning, result fields, error codes and exit codes.
- **FR-003**: Each current parameter MUST map to one kebab-case option with the same meaning,
  such as `-Path` to `--path` and `-ExpectedRevision` to `--expected-revision`.
- **FR-004**: `verify` MUST take the command to run after a `--` separator,
  so the command's own arguments, including ones that start with dashes, pass through unchanged.
- **FR-005**: Clerk MUST read every memento, draft and evidence folder the PowerShell Clerk wrote, and validate against the same memento schema.
- **FR-006**: Clerk MUST be built with Ranger's toolchain and patterns, and its tests MUST run with the rest of the C# tests.
- **FR-007**: The installer MUST install Clerk as a single copied file, like Ranger, and MUST stop creating Clerk launchers.
- **FR-008**: Chief's profile, the `clerk` skill, the Clerk README, the experiment guide and the roadmap MUST use the new options in the same change.
- **FR-009**: The PowerShell Clerk, its launchers and its PowerShell tests MUST be removed when the new Clerk is in place, so only one Clerk exists.

### Key Entities

- **Command interface**: The way a tool is called: commands, options, help, version, envelope and exit codes; shared by every AgentKit tool.
- **Memento and evidence**: Unchanged by this feature; the new Clerk reads and writes the same files.

## Success Criteria *(mandatory)*

### Measurable Outcomes

- **SC-001**: `--help` and `--version` work for every AgentKit tool, and every tool's options follow one naming style.
- **SC-002**: Every result field, error code and exit code that Clerk returned before the rewrite is returned for the same inputs after it.
- **SC-003**: Every memento and evidence folder from before the rewrite stays readable, with the same status results.
- **SC-004**: Running Clerk no longer requires PowerShell.
- **SC-005**: Only one Clerk implementation and one way to call it remain in the repository and its documentation.

## Assumptions

- The interface change is deliberate, and no compatibility layer for the old PowerShell parameters is needed; Chief and the docs change in the same feature.
- Tests stay light, by developer direction: the happy path and the main refusals for each command, ported from today's Clerk tests.
- The memento schema file stays where it is and is shared, unchanged, by the new tool.
- Clerk's README and the [Clerk commands spec](../002-clerk-commands/spec.md) define today's behavior, which this feature keeps.
- The cross-platform installer work in features 004 and 006 applies to Clerk as it does to Ranger.
