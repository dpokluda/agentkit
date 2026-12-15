# Clerk design decisions

The [clarifications](spec.md#clarifications) settle the behavior. These choices settle how it is built.

## One PowerShell entry script

**Decision:** `tools/clerk/clerk.ps1` takes the command as its first argument and dot-sources `Clerk.Common.ps1`.
With `tools\clerk` on `PATH`, PowerShell runs it as `clerk save ...`; otherwise call it by its full path.
**Rationale:** The constitution reserves C# for durable state, concurrency or recovery that PowerShell cannot handle simply.
Clerk's only concurrency is one file lock per memento, which the existing helpers already handle, along with fingerprinting and evidence capture.
**Alternatives:** A .NET tool would duplicate tested code for no new capability. Four separate scripts would not give one `clerk` command.

## Ranger's output envelope and exit codes

**Decision:** With `-Json`, every command writes one envelope, `{ schemaVersion, ok, data, error, warnings }`, to stdout. Diagnostics go to stderr.
Exit codes: `0` completed, `2` invalid input, `3` refused, `4` failed operation or unsuccessful verification.
**Rationale:** Chief already handles this shape for Ranger. A completed `status` returns `0` even when it reports stale or missing evidence.
**Alternatives:** Returning PowerShell objects, as the old scripts did, only works for callers running in the same PowerShell session.

## The draft carries only authored fields

**Decision:** The draft contains job, owner, assignment, worker, status, blockers, next action, note and check references.
A check that ran is referenced as `{ "evidence": "<path to verification.json>" }`.
Other checks use the memento's `not-run`, `reported-only` or `missing` entries.
A draft that contains `schemaVersion`, `savedAtUtc`, `candidate` or an `observed` check is refused, because Clerk owns those fields.
**Rationale:** This keeps the [Memento contract](../001-memento-record/contracts/memento.md) as the single schema.
Clerk completes the draft, then validates the full record.
**Alternatives:** A separate draft schema would duplicate most of the memento schema.

## Evidence summaries come from the version 1 verification record

**Decision:** Keep `verification.json` at schema version 1. The memento's `testedFingerprint` is the evidence's `candidateBefore.fingerprint`.
Its `sha256` is the hash of the evidence file's bytes.
`status` re-reads the evidence. It reports a current pass only when the file hash still matches, the outcome is `passed`,
and the before, after and live fingerprints all match.
**Rationale:** Evidence written today stays usable, and the contract already defines the tested candidate as the one before the attempt.

## Light, ported tests

**Decision:** Switch the existing fixture helpers in `tests/Clerk.Tests.ps1` to `clerk.ps1` and keep the cases whose behavior remains.
Delete cases that only test removed version 1 saving. Add at most six cases:
a save, show and status round trip, the A-to-B scenario, a refused caller-written result, a refused stale revision, a wrong job ID and a legacy checkpoint.
**Rationale:** The developer asked for the happy path and the main refusals only. The retained cases already cover the risky filesystem and Git behavior.
