<!--
Sync Impact Report (for review only; remove before committing)
Version change: 1.1.0 -> 1.2.0 (MINOR: materially expands guidance for command-line tools)
Modified principles: V. Explicit Contracts
  Adds one shared command-line interface: --help, --version, kebab-case options, --json with a common envelope,
  and the same exit-code meanings in every tool.
Modified sections: Scope and Constraints
  Technology: command-line tools are C# on .NET 10 with System.CommandLine; PowerShell is for setup and glue scripts.
  Replaces "PowerShell for simple entry points; C# only where durable state, concurrency, or recovery justify it."
Modified sections: Development Workflow
  Tests stay small for these helper tools: the happy path and the major refusals; setup and glue scripts have no tests.
Added sections: none
Removed sections: none
Templates: no changes required; plan-template.md reads this file at runtime.
Deferred items: none; feature 007 ported Clerk to C# in the same change.
-->

# AgentKit Constitution

AgentKit is a public collection of agent instructions, agent profiles, skills, and local tools for supervised agentic development.
It helps a developer delegate bounded work to coding agents while keeping engineering decisions, acceptance, and publication with the developer.

## Core Principles

### I. Preserve Work

Tools and agents MUST NOT reset, discard, delete, recycle, or overwrite a checkout, branch, or record unless the developer approves that exact action.
Finishing, failing, or calling work an experiment does not make it disposable.
Each checkout has exactly one lifecycle owner, and a tool MAY change only the checkouts and records it owns.
Folder names, branch prefixes, and matching remote URLs do not establish ownership.
A checkout has at most one active writer at a time.
Interrupted or uncertain state MUST be preserved and reported, never cleaned up by guessing.

Rationale: an agent that occasionally loses work cannot be trusted with delegation.

### II. Honest Evidence

Reports MUST distinguish what a tool observed from what an agent claimed.
Unknown, inaccessible, or unchecked state MUST be reported as unknown, never as clean, idle, absent, or passing.
Verification evidence is valid only for the exact candidate it covered.
A later change to that candidate makes the evidence stale until the check runs again.
Saving a new note or checkpoint MUST NOT make older evidence current.
A failed, blocked, or skipped check MUST NOT be presented as a pass, and a check MUST NOT be weakened to make it pass.

Rationale: the developer accepts work based on these reports, so they must be accurate even when the news is bad.

### III. Human Authority

The developer owns requirements, acceptance, and publication.
An existing spec or task is not permission to implement it.
Agents work only on explicitly approved tasks, within an agreed scope, agreed checks, and agreed stopping conditions.
Tools and agents MUST NOT stage, commit, push, open or update pull requests, or merge without specific authorization.
The same applies to changing model providers or modifying shared environments.
Agents MUST NOT grant themselves permissions, add credentials, install missing tools, or bypass a required check to get past a blocker.
Unattended work requires limits the host can actually enforce.
It stops and records a blocker when a check fails or a requirement is unclear, rather than guessing.
`candidate-ready` means ready for the developer's review, not accepted.

Rationale: delegation is only useful when the developer stays in charge of what ships.

### IV. Proportional Simplicity

Build the smallest solution that meets the present need while preserving correctness, safety, and existing work.
Do not add speculative features, extension points, compatibility layers, configuration, or abstractions without a current consumer.
`instructions/OPINIONS.md` is this repository's engineering standard for code, tests, and scripts.
Any deviation from it or from these principles MUST be justified in the plan's Complexity Tracking table.

Rationale: AgentKit exists to help agents write simple, maintainable code, so its own code must meet the same bar.

### V. Explicit Contracts

Each tool MUST document its contract: commands or parameters, outputs, errors, and exit behavior.
Machine-readable output and persisted state MUST carry a schema version.
Command-line tools keep results on stdout and diagnostics on stderr.
Every command-line tool presents the same interface, so the developer and agents learn it once:

- `--help` and `--version`, with the tool's own commands as subcommands.
- Lowercase kebab-case options, such as `--state-root`, and no PowerShell-style parameters.
- `--json` writes exactly one envelope to stdout: `schemaVersion`, `ok`, `data`, `error` with `code` and `message`, and `warnings`.
- Exit codes mean the same everywhere: 0 completed, 2 invalid input, 3 refused, 4 failed.

A change to a contract or persisted format MUST be deliberate, documented in the tool's README in the same change, and covered by tests.
Skills teach a tool's contract and when to use it.
They MUST NOT duplicate the tool's algorithms or describe capabilities the tool does not have.
Agent profiles and skills guide behavior; documentation MUST NOT present them as sandboxes or permission grants.

Rationale: Chief, the developer, and the tools coordinate through these contracts, so they must be stable and truthful.

## Scope and Constraints

AgentKit contains instructions (`instructions/`), agent profiles (`agents/`), skills (`skills/`), and tools (`tools/`).
It also contains the profile installer (`scripts/`) and the tests for all of them (`tests/`).
Its workflow vocabulary is fixed:

- **Chief** coordinates the work: delegation, orchestration, and supervision.
- **Ranger** maintains the workspaces: worktree provisioning and lifecycle management.
- **Clerk** maintains the records: session state, checkpoints, recovery, reporting, and handover.
- A **memento** is the record Clerk preserves for a job; a **checkpoint** is the moment Clerk saves or updates it.
- **Night Shift** is a bounded, unattended mode of Chief, not a separate tool.

The following constraints apply to all features:

- **Platform:** Windows on local disks, PowerShell 7, and installed Git. Other platforms are unsupported until they are tested.
- **Technology:** command-line tools are C# on .NET 10 and parse their arguments with System.CommandLine,
  so every tool gets the same parsing, help, and version behavior. Ranger is the reference.
  PowerShell is for setup and glue scripts, such as the installer and the Spec Kit helpers, not for tools that agents call.
  A new language, runtime, or third-party dependency MUST be justified in the plan.
- **Public boundary:** this repository is public.
  Private agents, work-specific content, runtime state, mementos, transcripts, verification evidence, and credentials MUST stay outside it.
  Ignoring them with Git is not enough.
  Tools MUST keep runtime state outside source checkouts by default.
- **Quiet observation:** inventory, status, and inspection commands MUST NOT fetch, install, build, run project scripts, or make network calls.
  Running project checks belongs to an approved job.
- **No implied isolation:** a worktree does not isolate credentials, processes, or network access, and documentation MUST NOT imply that it does.
- **Live profiles:** the installer only links content into agent profiles; changing a live profile requires the developer's approval.

## Development Workflow

Use Spec Kit for changes to behavior, command contracts, persisted state, or the interaction between components.
Renames, documentation fixes, and routine corrections do not need a feature spec.
Each feature is a small, reviewable increment that keeps existing behavior working.
Do not scaffold future components before a demonstrated need.

Tests exercise real behavior through each tool's command or script entry point, using disposable Git repositories and explicit temporary state.
AgentKit's tools are local helper tools, not production services, so tests stay small:
the happy path and the major refusals of each command, and nothing that only restates the implementation.
Setup and glue scripts, such as the installer, have no tests; a `-WhatIf` preview is their check.
They MUST NOT mock Git or filesystem success, touch the real user profile or live AgentKit installation, or spend model quota.
A case that cannot run on the current machine is reported as skipped, never as passed.

Tool READMEs and skills describe current behavior and MUST be updated in the same change that alters it.
Specs and plans describe intended work.
`docs/agentic-workflow.md` explains how the components fit together and what is planned.
A change that alters a component's role, starts a roadmap feature, or completes one MUST update it in the same change.
When documentation and code disagree, inspect the code and correct the stale document.
Documentation follows `instructions/VOICE.md`.

## Governance

This constitution governs specs, plans, tasks, and reviews in this repository.
Every plan's Constitution Check MUST confirm each principle or record a justified exception under Complexity Tracking.
Reviews, including Chief's review of a worker's changes, check compliance with these principles and with `instructions/OPINIONS.md`.
The constitution refers to `instructions/OPINIONS.md` and `instructions/VOICE.md` rather than copying them.
If they disagree with this constitution, follow the constitution and correct whichever document is wrong.

Only the developer approves amendments.
A feature spec or plan cannot relax these principles; only an amendment can.
Versions follow semantic versioning.
MAJOR removes or redefines a principle, MINOR adds a principle or materially expands guidance, and PATCH clarifies wording.
Each amendment updates the version and the last amended date.

**Version**: 1.2.0 | **Ratified**: 2026-12-14 | **Last Amended**: 2026-12-15
