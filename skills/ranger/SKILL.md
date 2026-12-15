---
name: ranger
description: Maintain the workspaces with Ranger. Inspect worktree ownership and manage explicitly authorized leases, preserving candidates and external or app-native checkouts. Answers `/ranger help`, `/ranger details` and `/ranger usage`.
---

# Ranger

**Maintains the workspaces.**

## Help requests

When the request is only `help`, `details` or `usage`, answer it and do nothing else: no inventory, registration or allocation.

- **help:** Say in two or three sentences what Ranger is for: it registers a repository with a pool folder,
  creates one worktree slot per job with a durable lease, keeps every slot and its candidate until the user decides, and then recycles the slot.
  Then list the commands, one line each: `repo add`, `repo set`, `list`, `inspect`, `acquire`, `release`, `recycle` and `doctor`.
  End with: `/ranger details` for full syntax and `/ranger usage` for examples.
- **details:** Run `ranger --help`, then `ranger <command> --help` for each command (`ranger repo add --help` and `ranger repo set --help` for `repo`),
  and show the output as it is, because it always matches the installed version.
  Add the shared conventions: `--json` for one envelope, exit codes 0, 2, 3 and 4, and the default state root `%LOCALAPPDATA%\AgentKit\ranger`.
  If `ranger` does not resolve, say so and point to the [Ranger README](../../tools/ranger/README.md).
- **usage:** Show the examples in [usage.md](usage.md), adapted to the current repository when one is open.

## Using Ranger

Make the current worktrees understandable before allocating another checkout.
Use the `ranger` CLI for its own inventory and managed slots, and supported host tools for native session metadata.
This skill is not a worker runner, a sandbox, or permission to create branches or remove work.
Installing the skill does not install Git or the .NET runtime; the AgentKit installer builds the `ranger` command and makes it available on PATH.
On macOS and Linux the command resolves by name, but Ranger's workspace operations still reject non-Windows platforms with `unsupported_platform`.
Command discoverability is not evidence that Ranger supports workspace operations on that platform.
Use the [Ranger README](../../tools/ranger/README.md) for prerequisites, packaging, output fields, and error codes.
If the executable is unavailable, report that limitation rather than installing it or pretending manager leases are available.

## Inventory first

Resolve the intended registered repository and inspect its current inventory before acquiring a slot.
For an explicitly authorized registration, choose the clone, a separate pool root, and a job-appropriate capacity.
The following PowerShell examples use illustrative paths and capacity.
Chief asks for the name, root and capacity on a repository's first job, defaulting to `<root>\<name>` under `<drive>:\ranger` and 5 slots:

```powershell
ranger repo add example --path 'C:\src\example' --pool-root 'C:\agent-worktrees\example' --max-slots 3 --json
ranger list --repo example --json
ranger inspect '<returned-workspace-id>' --json
ranger repo set example --max-slots 5 --json
```

Slots are named after the repository, such as `C:\agent-worktrees\example\example-1`.
The name and pool are fixed once registered; `repo set` changes only the slot limit, and only when the user asks for it.

Report actual workspace IDs, full paths, branch or detached state, HEAD, local changes, leases, and checkpoint references where known.
Separate observed Git/filesystem state from catalog metadata and worker claims.
Unknown or inaccessible state is not evidence that a checkout is clean or idle.
Use `--json` for automation and check both the process exit and the versioned response's `ok`, `error`, and `warnings`.
Keep the same state root across commands; its default is `%LOCALAPPDATA%\AgentKit\ranger`, with an explicit `--state-root` override.

Distinguish the manager's own slots from the primary checkout and external worktrees.
App-native and manually created worktrees remain owned by their original lifecycle manager.
A familiar folder prefix or matching remote URL does not prove ownership.
Join session/task metadata only when supported host tools verify the same path.
If that bridge is unavailable, disclose the missing app metadata and activity coverage; do not read an undocumented app database.

Inventory does not authorize setup, builds, dependency installation, network access, or changes in a checkout.
Cached remote refs are local observations, not proof of current server state.

## Acquire only for an approved job

Establish the approved base, new task branch, task and owner identity, request identity, and checkpoint destination before allocation.
Use one acquisition request for that job.
Record the actual returned workspace ID, path, lease ID, base ref/commit, and request identity in the authorized handoff.
Announce those values rather than an intended path or invented session ID.

```powershell
ranger acquire --repo example --base origin/main --branch chief/task-017 `
    --task T017 --owner '<actual-owner-id>' --request-id '<recorded-request-id>' --json
```

Replace the example task/base/branch with the approved job values and record the request ID before the first attempt.
An optional `--session` value is caller-reported metadata; use a real returned host session ID, not a proposed label.
Acquisition uses an existing local ref or commit without fetching and creates a fresh slot and new task branch.

On interruption, inspect existing state and retry only the same request with the same parameters.
Do not generate a new request ID to bypass an uncertain result or a full pool.
Durable leases do not expire merely because a process ended or a timestamp is old.
Stop and report refusal or needs-attention state rather than forcing a branch, evicting another slot, or resetting content.

Allocation and execution are different operations: Ranger allocates the checkout, and the host runs the worker in it.
In the Copilot app, Chief adds the slot path as a project and starts a branch-workspace session there, as its profile describes.
Do not allocate a slot for a worker that will actually run elsewhere, and confirm the worker's real path before it writes.
Keep one active writer per checkout.

## Handoff and retain

Before releasing a lease, establish that the job's writer has stopped and use `clerk` to verify the authorized handoff.
Record the actual candidate and verification evidence, including missing or stale coverage.
Use the returned workspace and lease IDs for release, not a directory-name guess or another job's lease.

Release records the outcome and checkpoint reference and leaves the checkout retained.
For example, after a verified review-ready handoff:

```powershell
ranger release '<returned-workspace-id>' --lease '<returned-lease-id>' `
    --outcome candidate-ready --checkpoint '<verified-checkpoint-path>' --json
```

Use `blocked`, `failed`, or `stopped` instead when that is the observed outcome; candidate-ready is not human acceptance.
The recorded outcome and checkpoint path are not an independent verification result.
Release does not reset or clean files, delete a branch, publish work, or make the slot available for reuse.
Retained slots count toward capacity until they are recycled.
Use `ranger doctor --repo example --json` for diagnostics, not automatic repair or lease release.

## Recycle once the user has decided

Recycle a retained slot only after the user has settled its candidate: landed, committed on its branch, or explicitly discarded.
Keeping a candidate for later means leaving its slot alone.

```powershell
ranger recycle '<returned-workspace-id>' --json
```

Recycling removes the worktree, including ignored build output, and frees its number for the next `acquire`; the branch and its commits stay.
It refuses a slot with uncommitted changes (`dirty_workspace`); report that rather than discarding.
Add `--discard` only when the user chose to throw the job away: it also discards uncommitted changes and deletes the branch.
Never use `--discard` to get past a refusal.
For native or other external checkouts, use the owning system only under separate authorization; never delete their folders through this CLI.
