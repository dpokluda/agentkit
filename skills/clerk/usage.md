# Clerk usage examples

Each example uses a private job folder outside every checkout, such as `%LOCALAPPDATA%\AgentKit\jobs\agentkit-17`.
Add `--json` when a script or agent reads the result.

## Record a check

Run one approved command in the job's worktree. Everything after `--` is the command, with the executable's full path.
Clerk keeps the exit code, both output logs and the code it ran on, even when the command fails. Use a new evidence folder each time.

```powershell
$job = "$env:LOCALAPPDATA\AgentKit\jobs\agentkit-17"
clerk verify --worktree E:\ranger\agentkit\agentkit-1 --evidence "$job\unit-1" -- "C:\Program Files\dotnet\dotnet.exe" test --no-build
```

## Save the handoff

Write the authored fields in a draft, referencing each check's evidence file. Clerk adds the save time, the observed code
and each check's result.

```json
{
  "jobId": "agentkit-17",
  "owner": "chief",
  "assignment": { "kind": "task", "reference": "specs/017-import/tasks.md#T017", "scope": "Reject empty imports.",
                  "authority": "Approved local edits and the listed checks.", "limits": "Stop at a failed check. Do not publish." },
  "worker": { "state": "stopped" },
  "status": "in-progress",
  "blockers": [],
  "nextAction": "Add the error message test.",
  "note": "Validation added; the message wording is still open.",
  "checks": { "unit": { "evidence": "C:\\Users\\me\\AppData\\Local\\AgentKit\\jobs\\agentkit-17\\unit-1\\verification.json" } }
}
```

```powershell
clerk save --path "$job\memento.json" --draft "$job\draft.json" --worktree E:\ranger\agentkit\agentkit-1
```

## Update the handoff later

Read the memento, keep its revision, and pass it back. A changed memento or a different job is refused instead of overwritten.

```powershell
clerk show --path "$job\memento.json"
clerk save --path "$job\memento.json" --draft "$job\draft.json" --worktree E:\ranger\agentkit\agentkit-1 --expected-revision <revision>
```

## Check whether the handoff still applies

`status` compares the saved code and each check with the live worktree. Only a passed check with `current` coverage verifies the code.

```powershell
clerk status --path "$job\memento.json" --job agentkit-17
```

## Resume in a new session

Read the memento without the original conversation, then confirm with `status` before continuing.

```powershell
clerk show --path "$job\memento.json"
clerk status --path "$job\memento.json" --job agentkit-17
```
