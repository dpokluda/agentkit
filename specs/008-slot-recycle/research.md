# Decisions: Close an experiment and recycle its slots

## Recycle removes the worktree; acquisition recreates it

- **Decision:** Recycling runs `git worktree remove` on the slot (with `--force` only when discarding), then deletes the slot's catalog record.
  The next `acquire` picks the lowest free number and recreates the folder at the same path with its new branch.
- **Rationale:** It reuses Git's own safety check for uncommitted work, needs no change to acquisition, and keeps the folder name,
  so the slot's app project is reused. Switching branches inside a kept worktree would need extra reset logic for little gain.
- **Alternatives considered:** Resetting the worktree in place; rejected as more code and more ways to lose work.

## Branches are kept unless discarding

- **Decision:** Without `--discard`, the branch stays, so its commits stay reachable whatever happened to them.
  With `--discard`, Ranger deletes the branch after removing the worktree; an already missing branch is fine.
- **Rationale:** Keeping the branch makes recycling safe without proving that work was merged or pushed. Chief confirms landing before recycling.

## Interruption

- **Decision:** Before Git runs, the slot is saved as `needs-attention` with a note that recycling started. Success removes the record.
- **Rationale:** The same intent-first pattern as acquisition. A crash leaves a visible, refused slot instead of a guess.

## Ignored files

- **Decision:** Ignored entries, typically build output, are removed with the worktree and counted in the result.
- **Rationale:** A Ranger slot is created empty; ignored content in it was produced by the job and can be rebuilt.

## Chief's close-out

- **Decision:** Chief asks one form with a choice per job, lands accepted work as chosen, saves the final memento with the decision
  while the worktree still exists, archives the worker session, then recycles: plain for accepted and committed work, `--discard` only when chosen.
- **Rationale:** One reply closes the loop, and every destructive step is tied to an explicit choice.
