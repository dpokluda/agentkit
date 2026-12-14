# Agentic Workflow

This document explains why AgentKit's workflow tools exist, how they fit together, and what is planned next.
It is not the source of rules or of current behavior:

- The [constitution](../.specify/memory/constitution.md) holds the rules every feature follows.
- The tool READMEs and skills describe what is implemented today.
- Feature folders under `specs/` hold the spec, plan, and tasks for work in progress.

Update this document in the same change that alters a component's role, starts a roadmap feature, or completes one.

## Overview

### Problems to solve

Conversation-only work leaves requirements, rejected alternatives, and implementation progress scattered across sessions.
An exported plan describes intended work but does not reliably describe the current code or the checks already performed.
Compaction and session restarts can therefore cause repeated explanations, reopened decisions, and duplicated work.

Separate worker checkouts provide isolation but are difficult to understand from randomly generated directory names.
A developer needs to know which task owns a checkout, where the useful result is, whether another process is using it, and whether its contents are preserved.
A clean Git status does not prove that a worktree is disposable.

The developer also wants to delegate approved implementation or experiments while away.
The result should be an understandable design and reviewable code, accompanied by observed validation and explicit gaps.
It must not depend on unsupervised publishing, unlimited iteration, or the agent granting itself additional permissions.

Repeated corrections should lead to considered improvements in instructions or mechanical checks.
They should not require a "remember this" request every time, nor produce an ever-growing collection of duplicate rules.

### Components

| Component | Role | Status |
| --- | --- | --- |
| **Chief** | Coordinates the work: delegation, orchestration, and supervision. | [Agent profile](../agents/chief.agent.md); uses the host's native sessions for workers. |
| **Ranger** | Maintains the workspaces: worktree provisioning and lifecycle management. | [`ranger` CLI](../tools/ranger/README.md): inventory, allocation, and leases. Cleanup is planned. |
| **Clerk** | Maintains the records: session state, checkpoints, recovery, reporting, and handover. | [PowerShell helpers](../tools/clerk/README.md): save and inspect a checkpoint, record one local check. |
| **Memento** | The record Clerk preserves for a job. | Planned; today's checkpoint record is its starting point. |
| **Night Shift** | A bounded, unattended mode of Chief. | Planned. |

Worker execution, local verification, and instruction improvement are capabilities of these components, not separate tools.

### How the parts work together

A job starts when the developer gives Chief an approved Spec Kit task or a bounded experiment, with agreed checks and stopping conditions.
Chief hands the work to one worker in an isolated checkout.
Today that is a native app session in its own worktree.
A Ranger slot becomes useful for workers once a runner can start a worker inside it.
At each checkpoint, Clerk saves the job's state, decisions, and next step, and records the checks it ran against the exact code.
Chief reviews the actual changes against the spec and the engineering standard, then returns a review-ready candidate.
The developer reviews it and decides what ships; the checkout stays preserved until that decision is made.

### Design boundaries

- One developer on one execution host, not a shared network pool or worker fleet.
- Spec Kit task files remain the authority for feature intent and tasks; job records track execution, not a second backlog.
- A command-line interface is the first interface for both the developer and agents.
  A canvas or MCP integration can consume it later if a real need appears.
- Checks use existing project commands; AgentKit does not build a test orchestrator or a CI replacement.
- Each capability starts with the smallest working path before it is generalized.

### Non-goals

- No GUI, always-on daemon, remote execution fleet, automatic pull-request lifecycle, provider routing, or general-purpose scheduler.
- No automatic commits or publication.
- No broad destructive cleanup override, automatic time-based lease expiry, secret or configuration seeding, or killing unrelated processes.
- No indexing of private sources inside this public repository.
- No replacement for Spec Kit, project tests, Git, or an approved backup system.

## Roadmap

The design notes below are proposals from earlier design discussions, not approved specs.
When a feature spec is created for an item, replace that item's notes with a link to the spec.
When the feature ships, mark it done here and keep the tool README current.

| Feature | Status |
| --- | --- |
| Ranger inventory: registration, list, inspect | Done |
| Ranger managed allocation: bounded pool, durable leases, retained release | Done |
| Clerk and Memento | Next |
| Ranger cleanup | Planned |
| Chief worker runner | Planned |
| Instruction improvement | Planned |
| Night Shift | Planned; depends on the runner and on Clerk and Memento |

### Clerk and Memento

Goal: a fresh session can resume a job from its memento alone and tell which checks still cover the code under review.

- **Commands:** `clerk save`, `clerk show`, `clerk status`, and `clerk verify` replace the three helper scripts, and the saved record becomes the memento.
  This changes Clerk's contract and the `--checkpoint` naming in Ranger.
- **What a memento is:** a current resume note with references to actual work and evidence.
  It is not a code backup, a conversation archive, or a restoration of hidden model state.
- **Content:** job and scope, actual worktree and revision basis, completed and remaining tasks, decisions and reasons, verification, blockers, and next action.
  Link authoritative artifacts rather than copying them, and record whether evidence was observed, reported by a worker, stale, or unavailable.
- **Evidence freshness:** a memento lists the verification records it relies on.
  On status and resume, Clerk compares each record's tested fingerprint with the current checkout.
  For example, tests pass on code A, a worker edits it to B, and saves a new memento: the memento is current, but the test evidence is stale.
- **Verification records:** working directory, command, timing, exit code, outcome, log references, and the candidate covered.
  Passed, failed, blocked, not run, and stale stay separate.
- **Coverage:** report owner, location, last verified update, candidate and evidence basis, and missing or stale state for each job.
  The number of saves is not coverage, and no numbered snapshot archive is needed.
- **Destination:** chosen once per job from explicit authorization or an established convention; otherwise report "not persisted".
  A default location is not settled.
- **Capture:** Chief requests a checkpoint at a slice boundary, consequential decision, blocker, or handoff.
  A model-followed instruction is not a coded guarantee; claim automatic capture only after a supported host integration exists.
- **Simplicity:** no server, database, or daemon.

### Ranger cleanup

Goal: return reviewed, retained slots to the pool or remove them, without risking unpreserved work.

```text
available -> leased -> retained
retained -> available       only through approved recycling
retained -> removed         only through approved removal
interrupted or uncertain -> needs-attention
```

- **Plan and apply are separate commands.** Planning changes no checkout and may save the plan in Ranger's state for review.
- **A plan identifies each exact checkout:** repository, manager, lease state, HEAD and branch, the preservation target, and why any item is blocked.
- **Apply rechecks every precondition under the operation lock.**
  Changed identity, ownership, refs, or contents invalidate the plan instead of expanding it.
  The confirmation flag does not bypass these checks and does not prove human approval.
- **Recycling and removal differ.** Recycling prepares an owned slot for the next job; removal uses Git's normal worktree removal.
  Never recursively delete arbitrary paths, and do not add a generic `--force` override.
- **Blockers:** tracked changes, untracked work, unresolved leases, in-progress Git operations, and running workers.
  Ignored files are not automatically disposable; only explicitly approved cache paths are.
  Do not copy secrets or machine configuration into a recycled slot.
- **Preservation:** check the intended target, not "contained in any remote branch".
  Pushed for review and merged are different states, and ancestry cannot prove that a squash merge or reimplementation preserved a change.
  Unproven preservation stays retained, and branch refs are kept by default.
- **Remote evidence:** cached refs are not current remote state.
  Offline inspection must still work, but a remote-dependent decision may be blocked without current evidence.
- **Ownership:** app and manual checkouts stay report-only; point to their owning system instead.
- **Errors:** add `dirty_workspace` and `stale_plan` refusals alongside the existing codes.

### Chief worker runner

Goal: start one approved coding-agent job inside an allocated checkout, and observe, stop, and resume it reliably.

- **Host boundary:** Chief can stay in the app's main coordinator session while the runner starts the worker in the leased checkout.
  Native app sessions do not use Ranger slots, and external workers do not appear as app sessions, so visibility must be explicit.
  Verify the worker CLI's actual flags, permissions, headless behavior, and resume protocol before relying on them.
- **Job brief:** repository, approved task IDs and spec paths, mode, acceptance criteria, non-goals, delegated decisions, and base ref.
  It also names the approved checks and their side effects, the provider and permission profile, stopping conditions and limits, and the memento destination.
- **Task selection:** only from an approved list with satisfied dependencies, never by scraping every spec as a backlog.
- **Experiments:** start with the simplest plausible candidate and build another only when the comparison resolves a real uncertainty.
  Preserve useful rejected approaches and the reason for the recommendation.
- **Preflight:** check the CLI, permissions, repository trust, validation prerequisites, and evidence location before an unattended run.
  Do not install tools, switch providers, or broaden permissions to get past a failure.
- **Job record:** job ID, workspace and lease, worker process and start time, real session ID if available, logs, outcome, and memento reference.
- **Lifecycle:** start, status, stop, and reconcile after interruption.
  Stopping preserves the checkout, a stale record never starts a second writer, and a crash never releases the slot.
  A foreground runner with saved state is enough at first; a daemon, boot service, and calendar scheduling are out of scope.
- **Limits:** state which limits are enforced.
  Wall-clock, process, and iteration limits can be enforced; token and cost limits need reliable live counters.
- **Review packet:** task and spec references, exact candidate location, requirement coverage, actual checks, and gaps.
  It also covers meaningful decisions, memento coverage, and pending instruction proposals.
  A separate read-only reviewer helps when its context can expose a real issue; two models agreeing is not a correctness gate.
- **Technology:** no runner name or command syntax is settled.
  C# shares Ranger's toolchain; a small PowerShell launcher is acceptable if that is all the first version needs.

### Instruction improvement

Goal: corrections and accepted decisions become considered instruction proposals at handoff, without a "remember this" request.

- Start from the current job's evidence and mementos and from authorized session history; do not scan unrelated projects or home directories.
- A proposal states the observed issue, safe evidence references, scope, owning file, the smallest change, and approval status.
- Classify material as already covered, transient, uncertain, or contradictory instead of appending everything.
  Prefer tests, analyzers, or configuration when they can enforce the lesson.
- Feature state belongs with the feature, project conventions with the project, and only genuine cross-project preferences in the global instructions.
- Proposals are not policy; applying one needs specific approval and preserves intervening edits.
- Start with the `instruction-review` skill and a handoff section; build a tool only after a concrete gap appears.

### Night Shift

Goal: before stepping away, the developer gives Chief an approved task list or experiment, and in the morning finds reviewable results.

- Depends on the worker runner and on Clerk and Memento.
- Requires enforceable limits and explicit stopping rules; a failed check or unclear requirement stops the job and records the blocker.
- The morning result is a preserved worktree, honest verification logs, and a memento with decisions and tradeoffs.
- Verification needs a timeout first; Clerk's current verification helper waits indefinitely.
- Rehearse discovery, local checks, and the host's permission boundaries before the first unattended run.

### Test cases to cover

Each feature's tests include the cases relevant to it:

- Paths with spaces and brackets, relative paths, Windows case, aliases and junctions, and separate clones of one remote.
- Tracked, untracked, ignored, nested-repository, and in-progress Git states; unsupported submodule and sparse modes are never silently changed.
- Concurrent requests, repeated request IDs, stale lease IDs, interrupted operations, and corrupt or newer-version state.
- Content or target refs changing between a cleanup plan and its application, and preservation that cannot be proven after a squash merge.
- Active writers, reused process IDs, and observation or permission errors.
- Missing tools, denied permissions, worker failure, graceful stop, and resume without a duplicate writer.
- Memento write failures, stale or inaccessible references, user-edited instructions, and duplicate or no-op proposals.
- Parseable JSON, documented exit codes, separate stdout and stderr, no writes during inventory, and no unexpected network or publication operations.

Real-agent smoke checks need an approved provider and explicitly bounded execution.

### Open decisions

| Decision | Current baseline |
| --- | --- |
| Memento destination and capture hooks | Chosen per job from explicit authorization; host event support is not assumed. |
| App metadata bridge | Use supported host tools when available; standalone output tolerates unknown session metadata. |
| Branch and detached acquisition | New task branch from an explicit base only; no forced branch reuse. |
| Remote freshness and squash reconciliation | Offline inventory is valid; unproven preservation stays retained. |
| Cache paths | Only deliberately approved caches count as disposable. |
| Runner interface, permissions, limits, and resume | Verify the real harness contract; implement one bounded path first. |
| Learning automation | Start with the skill and handoff evidence; build a service only for a concrete gap. |

## Prior art

These are sources of ideas, not installed dependencies or endorsements of their permission or publication defaults.

- [GitHub Spec Kit](https://github.com/github/spec-kit)
- Kun Chen's [Firstmate](https://github.com/kunchenguid/firstmate), [Treehouse](https://github.com/kunchenguid/treehouse),
  [gnhf](https://github.com/kunchenguid/gnhf), [Backpass](https://github.com/kunchenguid/backpass),
  [stow](https://github.com/kunchenguid/firstmate/blob/main/skills/stow/SKILL.md), and [no-mistakes](https://github.com/kunchenguid/no-mistakes)
- [Git worktree](https://git-scm.com/docs/git-worktree)
- [System.CommandLine](https://learn.microsoft.com/dotnet/standard/commandline/)
- [.NET process argument handling](https://learn.microsoft.com/dotnet/api/system.diagnostics.processstartinfo.argumentlist)

An earlier investigation examined Treehouse at commit `42b88127e55def0dd5d371296eacd287dafbf1ca`; verify current behavior before reusing code or interfaces.
