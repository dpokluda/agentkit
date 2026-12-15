---
name: clerk
description: Maintain the records with Clerk. Save a compact, evidence-backed memento at each authorized checkpoint or before reset, preserving decisions, verification, blockers, and resume pointers. Answers `/clerk help`, `/clerk details` and `/clerk usage`.
---

# Clerk

**Maintains the records.**

## Help requests

When the request is only `help`, `details` or `usage`, answer it and do nothing else: no save, status or verification.

- **help:** Say in two or three sentences what Clerk is for: it saves a job's handoff as a memento, reports whether the handoff
  and each check still match the code, and runs one approved check while keeping its evidence.
  Then list the commands, one line each: `save`, `show`, `status` and `verify`.
  End with: `/clerk details` for full syntax and `/clerk usage` for examples.
- **details:** Run `clerk --help`, then `clerk <command> --help` for each command, and show the output as it is,
  because it always matches the installed version.
  Add the shared conventions: `--json` for one envelope and exit codes 0, 2, 3 and 4, and that `verify` takes its command after `--`.
  If `clerk` does not resolve, say so and point to the [Clerk README](../../tools/clerk/README.md).
- **usage:** Show the examples in [usage.md](usage.md), adapted to the current job when one is known.

## Using Clerk

Preserve the minimum current state a fresh session needs to continue safely.
Use at a meaningful work boundary, consequential decision, blocker, or before ending/resetting an implementation or investigation session.
Do not turn ordinary questions into checkpoint work or keep a transcript-shaped journal.

Follow the installed instructions and the current task's authorization.
This skill captures execution state; it does not change engineering policy, approve work, or grant execution permissions.
The `clerk` command is an explicit action, not an automatic capture hook or a worker runner.
Use the [Clerk README](../../tools/clerk/README.md) for its full contract and coverage limits.
Installing this skill does not install or run the command's dependencies.

Clerk saves the handoff as a memento: one version 2 record per job, defined in [memento.schema.json](../../tools/clerk/memento.schema.json).
Write a draft and let `clerk save` complete it; never write a memento or a check result by hand.

## Choose a safe destination

Use an explicitly designated memento location first, then an established authorized project handoff convention.
A host-provided persistent session-artifact area may be used when the task permits private session artifacts.
Reuse a destination already established for the job rather than asking again at every checkpoint.

Do not invent a global memory file, create an ignore rule, or write to a primary checkout the host has declared read-only.
Do not edit GLOBAL, OPINIONS, VOICE, project instructions, or approved acceptance criteria as part of checkpointing.
If no authorized persistent destination is available, return an inline handoff labelled "not persisted" and ask once for a destination when needed.
Never claim the session is safe to reset merely because an inline summary was produced.

Keep private material within the approved project/provider boundary.
Exclude credentials, secrets, sensitive personal information, raw transcripts, and unnecessary source or telemetry dumps.
Record a safe reference instead of copying sensitive evidence.
If a command contains a secret, do not persist it verbatim; name the redaction and the missing reproducibility detail.

## Inspect, then update

1. Read the existing memento with `clerk show` and the relevant current artifacts.
   Establish the project, isolated worktree, current task, and actual implementation state from available evidence.
2. Reconcile planned work with observed changes and saved task state.
   Keep completed work, uncertain claims, remaining work, and human acceptance distinct.
   Do not overwrite another job's memento or infer ownership from an old path.
3. Capture consequential decisions, their reasons, and rejected approaches that would otherwise be repeated.
   Preserve a pointer to an authoritative spec, plan, test, or configuration instead of duplicating it.
4. Record verification that actually ran, including working directory, command, outcome, evidence location, and relevant limitations.
   Distinguish direct observation from a worker-reported result and old evidence from a current check.
   Identify the actual candidate covered, including uncommitted work where relevant; a branch name or unchanged HEAD alone is insufficient.
   Use the candidate and evidence basis Clerk returns, without presenting an old result as a current check.
   Do not execute side-effecting commands solely to make the checkpoint look complete.
5. Replace stale current-state entries deliberately while preserving useful rationale.
   Keep one compact operating map, not successive full-session summaries or an automatic archive scheme.
6. Write only to the authorized destination and read it back to confirm persistence.
   Surface write failures and uncaptured state explicitly; do not substitute an old memento for a successful current save.

## Write the draft

The draft holds the authored fields; Clerk adds the save time, the observed code and the check results.

```json
{
  "jobId": "job-17",
  "owner": "<stable owner for the life of the job>",
  "assignment": {
    "kind": "task",
    "reference": "specs/017-import/tasks.md#T017",
    "scope": "Reject empty imports.",
    "authority": "Developer approved local edits and the listed checks.",
    "limits": "Stop at a failed check. Do not publish."
  },
  "worker": { "state": "stopped", "sessionId": "<real session ID, if known>" },
  "status": "in-progress",
  "blockers": [],
  "nextAction": "One bounded next step.",
  "note": "Progress, remaining work, decisions and their reasons, rejected alternatives, instruction proposals and resume pointers.",
  "checks": {
    "unit": { "evidence": "<path to the verification.json from clerk verify>" },
    "smoke": { "source": "not-run" }
  }
}
```

- `status` is `in-progress`, `blocked`, `failed`, `stopped` or `candidate-ready`; a blocked job lists its blockers.
  `candidate-ready` means ready for review, never accepted.
- Keep `owner` and `jobId` stable across sessions; a new worker session changes only `worker`.
  A separate worktree is a separate job with its own memento.
- Each agreed check has one entry for its latest attempt, even a failed one. Reference evidence by path; Clerk reads the result.
  Use `not-run`, `reported-only` with the `reporter` and `claim`, or `missing` with a `reason` for checks without evidence.
  A job with no agreed checks has an empty `checks` object.
- The note links authoritative specs, plans and tasks instead of copying them, and labels proposals and worker claims as such.
  Instruction proposals are not applied policy; record "not reviewed" or "none identified" when applicable.

An active task or partial experiment is not a completed feature.
When a worker is still running, capture that fact and avoid instructing another writer to resume concurrently.

## Use the clerk command

Run the `clerk` command from a shell whose PATH includes `~/.local/bin`, where the installer puts it.
The installer adds that folder to the user PATH on Windows; on macOS and Linux, follow its guidance if it is absent from PATH.
If `clerk` does not resolve, report it rather than guessing a path.
Use private destinations under existing parents outside source checkouts; no destination, job or owner is inferred.
Pass `--json` and check both the exit code and the envelope's `ok` and `error.code`.

```powershell
clerk verify --worktree $worktree --evidence $newEvidenceDirectory --json -- $approvedExecutable @approvedArguments
clerk save --path $mementoPath --draft $draftPath --worktree $worktree --json
clerk status --path $mementoPath --job $jobId --json
clerk show --path $mementoPath --json
```

Keep the `revision` that `save` or `show` returns. To update, read the memento, reconcile it, and save with `--expected-revision`.
`stale_revision` or `identity_mismatch` is a refusal to resolve, not permission to overwrite or retry blindly.
A version 1 checkpoint is never updated; start a new memento at a new location.

`status` reports the handoff as `current`, `stale` or `unknown`, and each check's coverage.
Only a `passed` check with `current` coverage verifies the live code. `stale`, `unverified` and `unknown` are gaps to report, not passes.
A new save never makes an older pass current, and a current handoff does not prove the worker is idle or the work is accepted.

`verify` runs one approved command once, with no shell and no time limit, and keeps its evidence even when it fails.
Everything after `--` is the command: the executable's absolute path, then its arguments exactly as given.
A nonzero exit with `verification_unsuccessful` means failed, blocked, stale or unobserved; report it with the evidence path.
The fingerprint covers Git HEAD, the index and tracked plus non-ignored untracked file bytes, not ignored content or external dependencies.
Do not run another check, install prerequisites, or change commands without the job's authority.
After an interruption, reconcile the actual process state before retrying.

## Finish

Name the saved memento and its revision, and give a short resume pointer containing only real, reachable artifacts.
State the unfinished action or blocker and any information that could not be persisted.
If a referenced artifact belongs to another worktree or needs special access, say so.
If nothing was written, say "not persisted" rather than implying durable capture.

Check coverage against the actual authorized memento and evidence locations, not the number of saves.
Report missing, stale, unavailable, or unverified records explicitly.
Saving a current resume note does not make earlier verification current or turn a failed check into a pass.
Keep required handoff artifacts outside a checkout that may be removed, or disclose that they will not survive its removal.

A fresh session must recheck current workspace and worker state before acting.
The memento is evidence-backed context, not permission to repeat commands or proof that the repository has not changed.
