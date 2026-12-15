# CLI contract: `ranger recycle` (Ranger 0.3.0)

```text
ranger recycle <workspace-id> [--discard] [--state-root <directory>] [--json]
```

Recycles a released (`retained`) slot: removes its worktree, frees its number, and keeps its branch unless `--discard` is given.

Success, exit 0, `data`:

| Field | Meaning |
| --- | --- |
| `workspaceId` | The recycled slot. |
| `path` | The slot folder that was removed; the next acquisition of this number recreates it. |
| `branch` | The slot's branch. |
| `branchDeleted` | `true` only with `--discard` when the branch existed. |
| `changesDiscarded` | `true` when `--discard` removed uncommitted tracked or untracked changes. |
| `ignoredEntriesRemoved` | Ignored entries, such as build output, removed with the worktree. |

| Error code | Exit | When |
| --- | --- | --- |
| `workspace_not_found` | 2 | No registered workspace has that ID. |
| `active_lease` | 3 | The slot is still leased; release it first. |
| `dirty_workspace` | 3 | Uncommitted tracked changes or untracked files, without `--discard`. |
| `external_owner` | 3 | The worktree is not a Ranger slot. |
| `git_worktree_locked` | 3 | Git has the worktree locked. |
| `state_busy` | 3 | Another mutation holds the state lock. |
| `state_needs_attention` | 4 | The slot or pool needs attention, an operation is in progress, or recycling was interrupted. |
