# Validate Clerk end to end

These steps exercise the headline scenario from [User Story 2](spec.md#user-story-2---decide-which-checks-to-trust-on-resume-priority-p1)
in a disposable repository.
They need PowerShell 7 and Git, and write only under a new temporary directory. See the [command contract](contracts/clerk-cli.md) for outputs and exit codes.

## Set up

```powershell
$root = Join-Path ([IO.Path]::GetTempPath()) "clerk-quickstart-$([guid]::NewGuid().ToString('N'))"
$work = Join-Path $root 'work'; $private = Join-Path $root 'private'
New-Item -ItemType Directory -Path $work, $private | Out-Null
git -C $work init --quiet
Set-Content -LiteralPath (Join-Path $work 'a.txt') -Value 'A'
git -C $work add --all
git -C $work -c user.name=q -c user.email=q@example.invalid commit --quiet -m A
$clerk = (Resolve-Path .\tools\clerk\clerk.ps1).Path
$pwsh = (Get-Process -Id $PID).Path
```

## Pass a check on A, then save

```powershell
& $clerk verify -Worktree $work -Executable $pwsh -ArgumentList '-NoProfile', '-Command', 'exit 0' -Evidence "$private\unit-1" -Json
```

Write a draft to `$private\draft.json` with job `job-1`, status `in-progress`, an empty `blockers` list and
`"checks": { "unit": { "evidence": "<$private\unit-1\verification.json>" } }`, then save:

```powershell
& $clerk save -Path "$private\memento.json" -Draft "$private\draft.json" -Worktree $work -Json
& $clerk status -Path "$private\memento.json" -Job job-1 -Json
```

Expect `handoff: current` and `unit` with `outcome: passed` and `coverage: current`.

## Edit to B and save a new note

```powershell
Set-Content -LiteralPath (Join-Path $work 'a.txt') -Value 'B'
& $clerk status -Path "$private\memento.json" -Job job-1 -Json
```

Expect both the handoff and `unit` to be `stale`. Save the same draft again with `-ExpectedRevision` set to the revision from the first save, then check status.
Expect `handoff: current`, but `unit` still `stale`: the new note does not make the pass on A current.

## Refusals and clean up

- Add `"outcome": "passed"` to a `not-run` entry in the draft. `save` exits `2` with `invalid_draft`.
- Save with the old revision a second time. `save` exits `3` with `stale_revision`.
- Run `status` with `-Job job-2`. It exits `0` with `record: unknown`.

```powershell
Remove-Item -LiteralPath $root -Recurse -Force
```

The automated cases in `tests/Clerk.Tests.ps1` cover the same path. Run them with the command in `AGENTS.md`.
