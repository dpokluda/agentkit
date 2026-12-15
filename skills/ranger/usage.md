# Ranger usage examples

Each example shows the commands and what to look for in the result. Add `--json` when a script or agent reads the result.

## Set up a repository once

Register the main checkout with a pool folder outside every checkout and a slot limit.
Slots are created inside the pool as `<name>-1`, `<name>-2`, and so on.

```powershell
ranger repo add agentkit --path E:\projects\agentkit --pool-root E:\ranger\agentkit --max-slots 5
ranger list --repo agentkit
```

## Give a job its own worktree

Create a slot with a new branch from a local base. Keep the returned workspace ID, path and lease ID with the job.
Retrying with exactly the same arguments returns the same slot instead of a second one.

```powershell
ranger acquire --repo agentkit --base main --branch chief/agentkit-17 --task agentkit-17 --owner chief --request-id agentkit-17
```

## See what each slot holds

`list` shows every worktree of the clone, including ones Ranger does not own. `inspect` shows one in detail.

```powershell
ranger list --repo agentkit
ranger inspect <workspace-id>
```

## Hand a job back

Stop the job's writer first. Release records the outcome and keeps the slot and its candidate unchanged.

```powershell
ranger release <workspace-id> --lease <lease-id> --outcome candidate-ready --checkpoint C:\private\jobs\agentkit-17\memento.json
```

## Free a slot after the decision

Once the job's work is merged, pushed or committed on its branch, recycle the slot. The branch stays; the number is free again.
A slot with uncommitted changes is refused. Use `--discard` only for a job you chose to throw away: it also deletes the branch.

```powershell
ranger recycle <workspace-id>
ranger recycle <workspace-id> --discard
```

## Make room when every slot is still needed

When `acquire` fails with `pool_exhausted`, check what each slot holds.
Recycle slots whose jobs are settled, or raise the limit when every slot is still needed.
A lower limit is refused while a higher slot number is in use.

```powershell
ranger list --repo agentkit
ranger repo set agentkit --max-slots 10
```

## Diagnose a problem

`doctor` reports mismatches between Ranger's records, the pool and Git. It repairs nothing.

```powershell
ranger doctor --repo agentkit
```
