# Memento design decisions

The [clarifications](spec.md#clarifications) settle the scope. Three choices remain for the record.

## Version the handoff, not the verification logs

**Decision:** Use `schemaVersion: 2` for the memento. Keep the existing verification record at version 1.
**Rationale:** [Clerk's current reader](../../tools/clerk/Clerk.Common.ps1) accepts only version 1.
It cannot infer a job or its agreed checks from a free-form checkpoint. A distinct version prevents an old writer from silently dropping new fields.
**Alternative:** Extending version 1 in place would make two incompatible handoffs look interchangeable.

## Keep the three identities separate

**Decision:** Use the saved file's SHA-256 as its revision, Clerk's existing candidate fingerprint for code, and the verification file's SHA-256 for evidence.
**Rationale:** [Save-Checkpoint](../../tools/clerk/Save-Checkpoint.ps1) already guards updates by file revision.
[Invoke-LocalVerification](../../tools/clerk/Invoke-LocalVerification.ps1) records before and after candidates and hashes the logs, not the verification file itself.
**Alternative:** A timestamp, a branch name or a path alone cannot identify changed content.

## Keep the record independent of the commands

**Decision:** Use a JSON contract with synthetic examples. Validate its shape with PowerShell's built-in `Test-Json`.
**Rationale:** A reviewer can inspect a handoff without a live checkout. Only [Clerk](../002-clerk-commands/spec.md) can compare it to current work.
**Alternative:** A new reader, persistence layer or second implementation of candidate comparison here would duplicate Clerk.
