# Review a memento without the original session

From the repository root in PowerShell 7, read the [synthetic example](contracts/memento.md) in memory.
No installation, checkout provisioning or private evidence is needed.

```powershell
$contract = Get-Content -LiteralPath .\specs\001-memento-record\contracts\memento.md -Raw
$json = [regex]::Match($contract, '(?s)```json\s*(.*?)\s*```').Groups[1].Value
$record = $json | ConvertFrom-Json -AsHashtable -ErrorAction Stop
$record.jobId, $record.owner, $record.candidate.worktree, $record.blockers, $record.nextAction
$record.checks.GetEnumerator() | ForEach-Object {
    '{0}: {1} {2}' -f $_.Key, $_.Value.source, $_.Value.outcome
}
```

Expect `job-17`, `team-a`, `C:\work\slot-01`, the integration failure and the request for approval.
Read the note to explain why silent skipping was rejected.
The unit pass covers A, not B. Integration failed on B and smoke did not run. There are zero verified passes on B.

Once the schema is implemented, run these checks against the same example:

```powershell
$schema = Get-Content -LiteralPath .\tools\clerk\memento.schema.json -Raw
$json | Test-Json -Schema $schema
$json.Replace('"schemaVersion": 2', '"schemaVersion": 1') | Test-Json -Schema $schema -ErrorAction SilentlyContinue
```

Expect `True`, then `False`. Schema validation alone cannot prove a check ran or that a worker stopped.

For the remaining [acceptance scenarios](spec.md#user-scenarios--testing-mandatory), review synthetic variations:

- Hand off a blocked experiment to a new session twice. Keep one job, owner and worktree, the latest worker and the original evidence times and fingerprints.
- Compare two alternatives at the same revision. Expect one assignment but distinct jobs, worktrees and check references.
- Give one checkout an unknown observation. Expect a reason and readable decisions, not a claim of clean work.
- Replace a pass with a failed retry. Only the failure remains referenced. With the original evidence missing or replaced, its summary is history only.

Exercise actual saves, file replacement and live comparisons in [Clerk's scenarios](../002-clerk-commands/spec.md), not a second verifier.
