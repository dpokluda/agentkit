# Clerk command contract

```text
clerk save   -Path <memento.json> -Draft <draft.json> -Worktree <dir> [-ExpectedRevision <sha256>] [-Json]
clerk show   -Path <memento.json> [-Json]
clerk status -Path <memento.json> -Job <jobId> [-Json]
clerk verify -Worktree <dir> -Executable <absolute .exe> [-ArgumentList <string[]>] -Evidence <new dir> [-Json]
```

All paths may be relative to the current directory and are resolved before use.
Destinations must be private, outside source checkouts and free of links or junctions, as Clerk's helpers require today.
No command prompts for input.

## Output

Without `-Json`, each command prints a short readable summary to stdout. With `-Json`, it prints exactly one envelope:

```json
{ "schemaVersion": 1, "ok": true, "data": { }, "error": null, "warnings": [] }
```

`error` and each warning have `code` and `message`. In readable mode, warnings and errors go to stderr.
With `-Json`, they appear only in the envelope, never as extra output.

| Exit | Meaning |
| --- | --- |
| `0` | Completed. For `status`, this includes finding missing, stale or unverified evidence. |
| `2` | Invalid input: missing or malformed arguments, no memento at the path for `show`, an unreadable draft, a Clerk-owned field, or a draft that fails the schema. |
| `3` | Refused: unsafe destination, stale revision, different job, owner or worktree, version 1 checkpoint or unrelated file, evidence from another worktree, or an existing evidence directory. |
| `4` | Failed: write or readback failure, an unreadable record for `show`, or a `verify` result that is failed, blocked, stale or unobserved. |

## Command results

- **save** returns `path`, `revision`, `savedAtUtc`, `jobId` and the candidate state.
  Each evidence reference that became `missing` adds an `evidence_missing` warning.
  When the write may have happened but readback failed, the error code is `persistence_unverified`.
- **show** returns `path`, `revision`, the record and `legacy: true` for a version 1 checkpoint. It never reads the worktree or evidence files.
- **status** returns the [status observation](../data-model.md#status-observation): `record`, `handoff` with its reasons, and one entry per check.
- **verify** returns the verification record and `evidencePath`. It waits for the command to finish; there is no time limit.

## Error codes

`invalid_arguments`, `invalid_draft`, `clerk_owned_field`, `unsafe_destination`, `stale_revision`, `identity_mismatch`, `legacy_checkpoint`,
`unsupported_record`, `record_missing`, `foreign_evidence`, `evidence_exists`, `persistence_unverified`, `write_failed`,
`verification_unsuccessful` and `operation_failed` for an unexpected failure.
Callers should tolerate additional warning codes within schema version 1.
