# Memento record contract, version 2

The handoff is one UTF-8 JSON object. Its revision is the SHA-256 of the exact saved bytes, returned alongside the record, not stored inside it.
This differs from both the code fingerprint and the evidence digest. A reader must not rewrite an incomplete, unsupported or legacy record.

## Synthetic example

The current candidate is B. The `unit` check passed on A, `integration` failed on B and `smoke` has not run.
The paths and digests are illustrative. No access to them is needed to read the handoff.

```json
{
  "schemaVersion": 2,
  "jobId": "job-17",
  "owner": "team-a",
  "savedAtUtc": "2026-12-14T20:00:00Z",
  "assignment": {
    "kind": "task",
    "reference": "specs/017-import/tasks.md#T017",
    "scope": "Reject empty imports.",
    "authority": "Developer approved local edits and the three listed checks.",
    "limits": "Stop at a failed check. Do not publish."
  },
  "candidate": {
    "worktree": "C:\\work\\slot-01",
    "repository": "C:\\src\\example\\.git",
    "state": "observed",
    "fingerprint": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
  },
  "worker": { "state": "stopped", "sessionId": "session-2" },
  "status": "blocked",
  "blockers": ["Integration check failed on empty input."],
  "nextAction": "Ask the developer to approve investigation of the failure.",
  "note": "Added input validation. Rejected silent skipping because it hid bad input. The error message still needs review.",
  "checks": {
    "unit": {
      "source": "observed",
      "path": "C:\\private\\unit\\verification.json",
      "sha256": "1111111111111111111111111111111111111111111111111111111111111111",
      "outcome": "passed",
      "attemptedAtUtc": "2026-12-14T19:00:00Z",
      "testedFingerprint": "aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
    },
    "integration": {
      "source": "observed",
      "path": "C:\\private\\integration\\verification.json",
      "sha256": "2222222222222222222222222222222222222222222222222222222222222222",
      "outcome": "failed",
      "attemptedAtUtc": "2026-12-14T19:45:00Z",
      "testedFingerprint": "bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb"
    },
    "smoke": { "source": "not-run" }
  }
}
```

## Reading and validation rules

- Require all top-level fields shown. Use nonblank strings, unique case-sensitive keys, UTC timestamps and 64-digit hexadecimal SHA-256 values.
  `schemaVersion` is the integer `2`. Keep records and references within the authorized private boundary. Never embed credentials, logs or transcripts.
- `assignment.kind` is `task` or `experiment`. `reference` identifies the approved brief or task, linking the authoritative spec and tasks where applicable.
- `candidate.worktree` is the absolute checkout path. `observed` requires a repository identity and fingerprint.
  For `unknown`, use a null fingerprint, a nonempty `reasons` list and a null repository only if its identity is unavailable.
- `worker.state` is `active`, `stopped` or `unknown`. Include `sessionId` and `leaseId` when known. Explain unknown activity in `worker.reason`.
  Use the [job statuses](../data-model.md#job-and-handoff). `blockers` is a list of strings, nonempty when blocked and empty when none apply.
- Each check has one `source`. `not-run` asserts no attempt. `reported-only` names the `reporter` and `claim`. `missing` gives a `reason`.
  These entries do not assert an observed pass.
- `observed` requires the five other check fields shown. `outcome` is `passed`, `failed` or `blocked`.
  Use null `testedFingerprint` with a `reason` if the original candidate was unknown.
  `sha256` covers the original verification file bytes. That file supplies command, arguments, directory, timing, exit code if known, logs and both observations.
  If it later disappears or changes, retain the saved summary as unverified history. Do not replace it with the new file's contents.
