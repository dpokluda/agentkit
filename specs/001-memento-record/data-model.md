# Memento data model

## Job and handoff

One assignment can have several jobs. Each job has one worktree and one current memento.
The `jobId`, `owner` and `candidate.worktree` stay fixed across checkpoints. A different worktree means a new job, even at the same commit.
An authorized successor changes `worker.sessionId`, not `owner`, after checking the previous worker has stopped.

`assignment` identifies the task or experiment, the scope, who authorized what and the limits.
Link the spec and tasks when available. The `note` preserves progress, remaining work, decisions, reasons and useful rejected alternatives.
Label proposals and worker claims as such. Chief can read `status`, `blockers` and `nextAction` without interpreting the note.

`in-progress` work can become `blocked`, `failed`, `stopped` or `candidate-ready`.
Further authorized work returns it to `in-progress`. No status means human acceptance.
The worker's last known activity is independent of job status and does not prove the checkout is idle now.

## Candidate and verification

Use [Clerk's candidate coverage](../../tools/clerk/README.md#candidate-coverage-and-limits).
An observed fingerprint covers the physical repository, worktree, revision, branch, index, tracked content and non-ignored new files.
Ignored files, environment and external dependencies are outside coverage. An unknown observation preserves the note, not a claim about the code.

`checks` maps each agreed check ID to its latest known attempt at capture. An empty map means no checks were agreed.
The ID is stable across retries. A later failure, blocked launch or missing result replaces the previous entry, never the evidence files.
Do not infer attempt order from a passing result or the file's modification time.

The summary records the candidate **before** the attempt, not the candidate at the next checkpoint.
Only Clerk can establish a current pass by checking the original evidence, its before and after observations and the live checkout.
A mismatch makes coverage stale. Missing or replaced evidence leaves unverified history, never a fallback to an older pass.
