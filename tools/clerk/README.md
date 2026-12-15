# Clerk

**Maintains the records.**

`clerk` saves a job's memento, reads it back, reports whether it and its checks still apply to the code, and runs one approved local check.
It is one PowerShell 7 script, `clerk.ps1`, with four commands: `save`, `show`, `status` and `verify`.
It does not discover tasks, launch workers, trigger checkpoints automatically, install anything or authorize publication.
Use it only with a trusted checkout and the job's approved paths, command and side effects.
The tested platform is Windows with installed Git and PowerShell 7.

`scripts/Install-AgentKit.ps1` creates command shims in `%LOCALAPPDATA%\Programs\AgentKit\bin` on Windows
or links in `~/.local/bin` on macOS and Linux.
Windows adds the bin to the user PATH if needed; on Unix, follow the installer's guidance if the bin is not on PATH.
The commands use the installer checkout, not the selected agent content root.
The Unix launcher invokes `clerk.ps1` through PowerShell 7.
For a typed PowerShell `-ArgumentList` array on Unix, invoke `clerk.ps1` directly in PowerShell instead of the native launcher.
You can also call `tools/clerk/clerk.ps1` by its full path.
`Get-Help .\tools\clerk\clerk.ps1 -Full` shows every parameter.

## Commands

```text
clerk save   -Path <memento.json> -Draft <draft.json> -Worktree <dir> [-ExpectedRevision <sha256>] [-Json]
clerk show   -Path <memento.json> [-Json]
clerk status -Path <memento.json> -Job <jobId> [-Json]
clerk verify -Worktree <dir> -Executable <absolute .exe> [-ArgumentList <string[]>] -Evidence <new dir> [-Json]
```

Paths may be relative; they are resolved before use.
Mementos and evidence go to an existing private parent outside every Git checkout, and never through links or junctions.
There is no default destination, and no command prompts.
Do not put mementos, private identifiers or evidence in this public repository, even behind an ignore rule.

### save

`save` turns a draft into a memento, defined below.
The draft is a JSON file with the authored fields: `jobId`, `owner`, `assignment`, `worker`, `status`, `blockers`, `nextAction`, `note` and `checks`.
Clerk adds `schemaVersion`, `savedAtUtc` and the observed `candidate`; a draft that contains any of them is refused with `clerk_owned_field`.

Each entry in `checks` is one of:

- `{ "evidence": "C:\\private\\job-17\\unit-1\\verification.json" }` for a check that ran.
  Clerk reads that file and records the outcome, attempt time, tested code and file hash itself; the caller cannot write them.
  A missing or unreadable file is saved as `missing` with an `evidence_missing` warning.
  Evidence captured in another worktree is refused with `foreign_evidence`.
- `{ "source": "not-run" }`, `{ "source": "reported-only", "reporter": "...", "claim": "..." }` or `{ "source": "missing", "reason": "..." }`.

Clerk validates the complete memento against `memento.schema.json` before writing; a failure is `invalid_draft` and nothing is written.
To update, pass the revision you last read as `-ExpectedRevision`. The job ID, owner and worktree must stay the same.
An outdated revision is `stale_revision`. A version 1 checkpoint or an unrelated file at the path is never replaced.

The save takes a cooperating-writer lock at `<Path>.lock`, writes a flushed temporary file, replaces the memento and reads it back.
A failed replacement leaves the previous memento intact (`write_failed`). A failed readback is `persistence_unverified`, not a save.
The lock coordinates Clerk, not other editors; stop other writers first.
The result includes the memento's path, its new revision, the save time and the observed code state.

### show

`show` returns the record, its revision and whether it is a legacy version 1 checkpoint.
It reads only the memento, so it works when the worktree or evidence is gone. It makes no claim that the record is current.

### status

`status` needs the expected job ID. A memento for another job reports `record: unknown` and compares nothing.
It compares the memento's saved code with the live worktree recorded in it, then assesses each check:

| Coverage | Meaning |
| --- | --- |
| `current` | The evidence file is unchanged, and the code before the attempt, after it and now all match. |
| `stale` | The evidence is intact, but the code changed since the attempt, or the attempt changed it. |
| `unverified` | The evidence file is missing or changed; the saved summary is history only. |
| `unknown` | Some code was not observed, so nothing can be compared. |
| `none` | The check is `not-run`, `reported-only` or `missing`. |

Only a `passed` check with `current` coverage counts toward `currentPasses`.
A new save does not refresh old evidence: after the code changes, a pass recorded on the earlier code stays `stale`.
`status` runs no checks, changes nothing and makes no network calls. A completed inquiry exits `0` even when it finds stale or missing evidence.

### verify

`verify` runs one approved native executable once, in the worktree, with the exact argument array and no shell.
On Windows the executable must be an `.exe` or `.com`; run scripts through their approved interpreter, such as `pwsh.exe -File`.
It writes `stdout.log`, `stderr.log` and `verification.json` (schema version 1) to a new evidence directory, draining both streams concurrently.
Preflight failures run nothing and create no evidence; an existing evidence directory is refused with `evidence_exists`.

`outcome` is `passed`, `failed` or `blocked`. `freshness` is `current`, `stale` or `unknown`, based on the code before and after the command.
Only a passed command whose code was observed and unchanged exits `0`.
Failed, blocked, stale or unobserved attempts still keep their evidence, then exit `4` with `verification_unsuccessful`.
There is no time limit: `verify` waits for the command to finish. A time limit is planned for Night Shift.
Killing `verify` can leave incomplete evidence and a running command; reconcile the actual processes before retrying.

The approved command can still use credentials, the network or change files; Clerk records what happened but cannot enforce the approval.
Avoid secrets in arguments or output, because both are kept in the evidence directory.

## Output and exit codes

Without `-Json`, results go to stdout as readable text, and warnings and errors go to stderr.
With `-Json`, stdout carries exactly one envelope, and errors and warnings appear only inside it:

```json
{ "schemaVersion": 1, "ok": true, "data": { }, "error": null, "warnings": [] }
```

| Exit | Meaning |
| --- | --- |
| `0` | Completed. For `status`, this includes findings such as stale or missing evidence. |
| `2` | Invalid input: missing or malformed arguments, no memento at the path for `show`, an unreadable draft, or a draft that fails the schema. |
| `3` | Refused: unsafe destination, outdated revision, different job, owner or worktree, legacy or unrelated file, foreign evidence, existing evidence directory. |
| `4` | Failed: write or readback failure, an unreadable record for `show`, or an unsuccessful `verify`. |

Error codes: `invalid_arguments`, `invalid_draft`, `clerk_owned_field`, `unsafe_destination`, `stale_revision`, `identity_mismatch`,
`legacy_checkpoint`, `unsupported_record`, `record_missing`, `foreign_evidence`, `evidence_exists`, `write_failed`,
`persistence_unverified`, `verification_unsuccessful` and `operation_failed`. Tolerate new warning codes within schema version 1.
PowerShell itself rejects unknown parameters before Clerk runs, without the envelope.

## Candidate coverage and limits

Clerk observes the code with read-only local Git commands, with optional index locking and filesystem monitors disabled.
Inherited `GIT_*` overrides are removed from those commands so another repository or index cannot redirect the observation.
It records the worktree, the physical Git common directory, HEAD, branch, an index hash and a SHA-256 fingerprint.
The fingerprint includes the index entries and the bytes of every tracked and non-ignored untracked file.
Adding, changing or removing untracked bytes changes the fingerprint even when `git status` would look the same.
Different physical clones are different candidates.
Nothing fetches, refreshes the index, runs project filters or hooks, changes configuration or spends model quota.

Ignored files, timestamps, permissions, environment and external dependencies are outside the fingerprint.
If a check depends on them, record and inspect them separately; `current` covers only the fingerprint's scope.
Submodules, sparse checkouts, unmerged entries, linked content and nested repositories are unsupported and observed as `unknown`, with the reason.
A missing Git executable, an unborn HEAD or unreadable content is also `unknown`; `save` still keeps the note.
An observation is not an atomic filesystem view and does not prove that no other writer is active.
Stop other writers before saving or verifying, and recheck status after any later edit.
Verification evidence is a local observation, not human acceptance, independent review, backup or deployment proof.

## Memento format (version 2)

A memento is the current handoff record for one job, defined by [memento.schema.json](memento.schema.json).
The [Memento specification](../../specs/001-memento-record/spec.md) explains each field.
Its [contract](../../specs/001-memento-record/contracts/memento.md) has a full example.

Fields hold the facts Chief needs without reading prose: job, owner, assignment, checkout, worker, status, blockers, next action and checks.
One authored `note` holds progress, decisions, their reasons and rejected alternatives.
The owner stays the same for the life of the job; a new worker session changes only `worker`.
A separate worktree for the same assignment is a separate job with its own memento.

Three identities stay separate:

- The **record revision** is the SHA-256 of the saved bytes. It guards updates and is not stored inside the record.
- The **candidate fingerprint** identifies the code, using the coverage described above.
- Each check's **`sha256`** identifies its original `verification.json`.

`checks` holds the latest known attempt for each agreed check, even when that attempt failed or was blocked; an earlier pass is never kept as a fallback.
Only an `observed` entry can record an outcome, and it names the candidate it tested, which may differ from the current one.
`not-run`, `reported-only` and `missing` entries say what is absent.
If the referenced evidence later disappears or changes, the saved summary remains as unverified history and cannot establish a current pass.

The schema rejects unknown properties, so a misspelled field fails validation instead of being ignored.
Timestamps are UTC, ending in `Z` or `+00:00`.
Schema validation proves the record's shape, not that a check ran, a worker stopped or the evidence still exists.

Version 1 checkpoints, written by the helper scripts this command replaced, can still be read with `show`. They are never updated or converted.

## Focused regression harness

```powershell
pwsh -NoProfile -NonInteractive -File .\tests\Clerk.Tests.ps1
```

See `AGENTS.md` for the variant that suppresses a Windows error dialog during the launch-failure case.
The harness downloads no packages and uses only disposable Git repositories and temporary private destinations.
It covers saving and reading a memento without its checkout, refused updates and caller-written results, legacy checkpoints,
the A-to-B case where a new note must not make an old pass current, wrong-job and unsupported records,
code observation across tracked, staged, untracked, ignored and unsupported content, write failures, unsafe and linked destinations,
and `verify` with passing, failing, blocked, code-changing and large-output commands.
Light memento schema cases cover the record's shape.
Temporary fixtures are removed without traversing linked targets.
