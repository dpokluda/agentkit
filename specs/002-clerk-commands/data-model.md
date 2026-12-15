# Clerk data model

Clerk works with four records. The memento's own fields are defined by the [Memento data model](../001-memento-record/data-model.md).

## Draft

The caller's input to `clerk save`. It holds the memento's authored fields:
`jobId`, `owner`, `assignment`, `worker`, `status`, `blockers`, `nextAction`, `note` and `checks`.
Each entry in `checks` is either an evidence reference, `{ "evidence": "<absolute path to verification.json>" }`,
or a memento `not-run`, `reported-only` or `missing` entry.
Clerk-owned fields are refused: `schemaVersion`, `savedAtUtc`, `candidate`, and any `observed` check.

## Memento

The saved record, version 2. Clerk builds it from the draft by adding `schemaVersion: 2`, `savedAtUtc` and the observed `candidate`,
and by turning each evidence reference into an observed entry.
For each evidence reference, Clerk reads the file and copies `outcome` and `attemptedAtUtc`.
It sets `testedFingerprint` from `candidateBefore.fingerprint` and `sha256` from the file's bytes.
If the file is missing or unreadable, the entry becomes `missing` with the reason, and the save result lists a warning.
If the evidence's `worktree` differs from the job's worktree, the save is refused.
The complete record must pass `memento.schema.json` before anything is written.

The **revision** is the SHA-256 of the saved file. An update must supply the revision it read and keep the same `jobId`, `owner` and worktree.
A version 1 checkpoint at the destination is never updated.

## Verification attempt

The evidence `clerk verify` writes, unchanged from today: `verification.json` at schema version 1, `stdout.log` and `stderr.log` in a new directory.
It records the command, timing, exit code, `outcome` (`passed`, `failed` or `blocked`), `candidateBefore`, `candidateAfter` and `freshness`.

## Status observation

The result of `clerk status`, computed at one moment and never saved.

- **Record:** `missing`, `unknown` or present. A different job ID, an unreadable or unsupported file, or a schema failure is `unknown` with reasons.
- **Handoff:** `current` when the saved candidate matches the live worktree, `stale` when it differs, `unknown` when either side is unobserved.
- **Each check:** the original `source` and `outcome`, plus a `coverage` value:
  - `current`: the evidence file still matches its hash, and its before, after and live fingerprints all match.
  - `stale`: the evidence is intact, but the tested code differs from the live code.
  - `unverified`: the evidence file is missing or its hash changed. The saved summary is history only.
  - `unknown`: a fingerprint needed for the comparison is unavailable.
  - `none`: entries that are `not-run`, `reported-only` or `missing`.

Only a check with `outcome: passed` and `coverage: current` is a current pass.
