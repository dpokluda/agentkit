# Validation guide: Ranger slot names and capacity

Run everything from the repository root with a temporary state root and pool; never use the real `%LOCALAPPDATA%\AgentKit\ranger`.

## Automated checks

```powershell
dotnet test .\tests\Ranger.Tests\Ranger.Tests.csproj
```

Expected: all tests pass, including the new cases for slot names, the limit change and old-layout catalogs.

## Manual walkthrough

```powershell
$root = Join-Path ([IO.Path]::GetTempPath()) "ranger-003-$([guid]::NewGuid().ToString('N'))"
$state = Join-Path $root 'state'
$pool = Join-Path $root 'pool'
$ranger = { dotnet run --project .\tools\ranger\Ranger.csproj -- @args --state-root $state --json | ConvertFrom-Json }

& $ranger repo add agentkit --path . --pool-root $pool --max-slots 1
(& $ranger acquire --repo agentkit --base main --branch try/003-a --task t --owner me --request-id a).data.path   # ...\pool\agentkit-1
(& $ranger acquire --repo agentkit --base main --branch try/003-b --task t --owner me --request-id b).error.code   # pool_exhausted
(& $ranger repo set agentkit --max-slots 2).data                                                                     # previous 1, new 2
(& $ranger acquire --repo agentkit --base main --branch try/003-b --task t --owner me --request-id b).data.path   # ...\pool\agentkit-2
(& $ranger repo set agentkit --max-slots 1).error.code                                                               # limit_below_slots
```

Clean up afterwards: remove the two worktrees with `git worktree remove`, delete the `try/003-*` branches, and delete `$root`.
The walkthrough creates branches in this repository, so run it only where that is acceptable.

Expected outcomes are noted in the comments. See the [CLI contract](contracts/ranger-cli.md) for the result fields.
