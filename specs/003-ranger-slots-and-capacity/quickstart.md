# Validation guide: Ranger slot names and capacity

Run everything from the repository root with a temporary state root and pool; never use the real `%LOCALAPPDATA%\AgentKit\ranger`.

## Automated checks

```powershell
dotnet test .\tests\Ranger.Tests\Ranger.Tests.csproj
```

Expected: all tests pass, including the new cases for slot names, the limit change and old-layout catalogs.

## Manual walkthrough

Use a temporary clone, so the walkthrough creates no branches or worktrees in your checkout.

```powershell
dotnet build .\tools\ranger\Ranger.csproj
$root = Join-Path ([IO.Path]::GetTempPath()) "ranger-003-$([guid]::NewGuid().ToString('N'))"
$clone = Join-Path $root 'agentkit'
$state = Join-Path $root 'state'
$pool = Join-Path $root 'pool'
git clone --quiet --no-hardlinks . $clone
$dll = (Resolve-Path .\tools\ranger\bin\Debug\net10.0\Ranger.dll).Path
function Invoke-Ranger { dotnet $dll @args --state-root $state --json | ConvertFrom-Json }

Invoke-Ranger repo add agentkit --path $clone --pool-root $pool --max-slots 1
(Invoke-Ranger acquire --repo agentkit --base main --branch try/a --task t --owner me --request-id a).data.path   # ...\pool\agentkit-1
(Invoke-Ranger acquire --repo agentkit --base main --branch try/b --task t --owner me --request-id b).error.code  # pool_exhausted
(Invoke-Ranger repo set agentkit --max-slots 2).data                                                               # previous 1, new 2
(Invoke-Ranger acquire --repo agentkit --base main --branch try/b --task t --owner me --request-id b).data.path   # ...\pool\agentkit-2
(Invoke-Ranger repo set agentkit --max-slots 1).error.code                                                         # limit_below_slots

Remove-Item -LiteralPath $root -Recurse -Force
```

Expected outcomes are noted in the comments. See the [CLI contract](contracts/ranger-cli.md) for the result fields.
