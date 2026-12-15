#Requires -Version 7.0
[CmdletBinding()]
param()

$ErrorActionPreference = 'Stop'
$PSNativeCommandUseErrorActionPreference = $false
$tools = Join-Path (Split-Path $PSScriptRoot -Parent) 'tools\clerk'
$clerk = Join-Path $tools 'clerk.ps1'
$mementoSchema = Join-Path $tools 'memento.schema.json'
$git = (Get-Command git -CommandType Application | Select-Object -First 1).Source
$pwsh = (Get-Process -Id $PID).Path
$testRoot = Join-Path ([IO.Path]::GetTempPath()) "AgentKit.ClerkTests-$([guid]::NewGuid().ToString('N'))"
$passed = 0
$failures = [Collections.Generic.List[string]]::new()

foreach ($required in @($clerk, $mementoSchema)) {
    if (-not (Test-Path -LiteralPath $required -PathType Leaf)) { throw "Required file missing: '$required'." }
}

function Assert([bool]$Condition, [string]$Message) {
    if (-not $Condition) { throw $Message }
}

function Test-Case([string]$Name, [scriptblock]$Action) {
    try {
        & $Action
        $script:passed++
        Write-Host "PASS $Name"
    } catch {
        $script:failures.Add("${Name}: $($_.Exception.Message)")
        Write-Warning "FAIL ${Name}: $($_.Exception.Message)"
    }
}

function Invoke-TestGit([string]$Worktree, [string[]]$Arguments) {
    & $git -c core.hooksPath= -c commit.gpgsign=false -c core.autocrlf=false -C $Worktree @Arguments
    if ($LASTEXITCODE -ne 0) { throw "Fixture Git failed ($LASTEXITCODE): $($Arguments -join ' ')" }
}

function New-Fixture([string]$Name) {
    $root = Join-Path $testRoot $Name
    $worktree = Join-Path $root 'worktree [candidate]'
    $private = Join-Path $root 'private evidence [job]'
    [void][IO.Directory]::CreateDirectory($worktree)
    [void][IO.Directory]::CreateDirectory($private)
    Invoke-TestGit $worktree @('-c', 'init.templateDir=', 'init', '--quiet', '--initial-branch=main')
    [IO.File]::WriteAllText((Join-Path $worktree 'tracked [data].txt'), 'original tracked content')
    [IO.File]::WriteAllText((Join-Path $worktree '.gitignore'), "ignored.txt`n")
    Invoke-TestGit $worktree @('add', '--all')
    Invoke-TestGit $worktree @('-c', 'user.name=Fixture', '-c', 'user.email=fixture@example.invalid',
        'commit', '--quiet', '--no-gpg-sign', '-m', 'Synthetic fixture')
    return [pscustomobject]@{
        Root = $root
        Worktree = $worktree
        Private = $private
        Memento = Join-Path $private 'current [memento].json'
    }
}

# Runs clerk in this process and returns its exit code and parsed JSON envelope.
function Invoke-Clerk([string]$Command, [hashtable]$Options) {
    $output = & $clerk $Command @Options -Json
    $exit = $LASTEXITCODE
    $jsonOptions = @{}
    if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) { $jsonOptions.DateKind = 'String' }
    return [pscustomobject]@{ Exit = $exit; Result = (($output -join "`n") | ConvertFrom-Json @jsonOptions) }
}

function Assert-Result($Outcome, [int]$Exit, [string]$Code) {
    $actual = if ($Outcome.Result.error) { $Outcome.Result.error.code } else { '' }
    Assert ($Outcome.Exit -eq $Exit -and $actual -eq $Code) `
        "Expected exit $Exit '$Code', got exit $($Outcome.Exit) '$actual': $($Outcome.Result.error.message)"
}

function New-FixtureDraft($Fixture, [hashtable]$Checks = @{}, [string]$Note = 'Synthetic handoff note.', [string]$Job = 'job-1') {
    $draft = [ordered]@{
        jobId = $Job
        owner = 'owner-one'
        assignment = [ordered]@{
            kind = 'task'
            reference = 'specs/001-example/tasks.md#T001'
            scope = 'Synthetic test scope.'
            authority = 'Test fixture.'
            limits = 'None.'
        }
        worker = [ordered]@{ state = 'stopped'; sessionId = 'session-1' }
        status = 'in-progress'
        blockers = @()
        nextAction = 'Inspect the result.'
        note = $Note
        checks = $Checks
    }
    $path = Join-Path $Fixture.Private 'draft.json'
    [IO.File]::WriteAllText($path, (ConvertTo-Json -InputObject $draft -Depth 8))
    return $path
}

function Save-Fixture($Fixture, [string]$Note = 'Synthetic handoff note.', [string]$ExpectedRevision, [hashtable]$Checks = @{}) {
    $options = @{ Path = $Fixture.Memento; Draft = (New-FixtureDraft $Fixture $Checks $Note); Worktree = $Fixture.Worktree }
    if ($ExpectedRevision) { $options.ExpectedRevision = $ExpectedRevision }
    Invoke-Clerk save $options
}

function Get-FixtureStatus($Fixture, [string]$Job = 'job-1') {
    Invoke-Clerk status @{ Path = $Fixture.Memento; Job = $Job }
}

function Invoke-FixtureCheck($Fixture, [string]$Name, [string]$Code) {
    Invoke-Clerk verify @{
        Worktree = $Fixture.Worktree
        Executable = $pwsh
        ArgumentList = @('-NoProfile', '-NonInteractive', '-Command', $Code)
        Evidence = (Join-Path $Fixture.Private $Name)
    }
}

function Read-Evidence($Fixture, [string]$Name) {
    Get-Content -LiteralPath (Join-Path $Fixture.Private "$Name\verification.json") -Raw | ConvertFrom-Json
}

# Mirrors the synthetic example in specs/001-memento-record/contracts/memento.md:
# unit passed on candidate A, integration failed on the current candidate B, and smoke has not run.
function New-MementoRecord {
    $candidateA = 'a' * 64
    $candidateB = 'b' * 64
    return [ordered]@{
        schemaVersion = 2
        jobId = 'job-17'
        owner = 'team-a'
        savedAtUtc = '2026-12-14T20:00:00Z'
        assignment = [ordered]@{
            kind = 'task'
            reference = 'specs/017-import/tasks.md#T017'
            scope = 'Reject empty imports.'
            authority = 'Developer approved local edits and the three listed checks.'
            limits = 'Stop at a failed check. Do not publish.'
        }
        candidate = [ordered]@{
            worktree = 'C:\work\slot-01'
            repository = 'C:\src\example\.git'
            state = 'observed'
            fingerprint = $candidateB
        }
        worker = [ordered]@{ state = 'stopped'; sessionId = 'session-2' }
        status = 'blocked'
        blockers = @('Integration check failed on empty input.')
        nextAction = 'Ask the developer to approve investigation of the failure.'
        note = 'Added input validation. Rejected silent skipping because it hid bad input.'
        checks = [ordered]@{
            unit = [ordered]@{
                source = 'observed'
                path = 'C:\private\unit\verification.json'
                sha256 = '1' * 64
                outcome = 'passed'
                attemptedAtUtc = '2026-12-14T19:00:00Z'
                testedFingerprint = $candidateA
            }
            integration = [ordered]@{
                source = 'observed'
                path = 'C:\private\integration\verification.json'
                sha256 = '2' * 64
                outcome = 'failed'
                attemptedAtUtc = '2026-12-14T19:45:00.1234567+00:00'
                testedFingerprint = $candidateB
            }
            smoke = [ordered]@{ source = 'not-run' }
        }
    }
}

function Test-MementoRecord([Collections.IDictionary]$Record) {
    ConvertTo-Json -InputObject $Record -Depth 8 | Test-Json -SchemaFile $mementoSchema -ErrorAction SilentlyContinue
}

function Remove-TestEntries([string]$Root) {
    $pending = [Collections.Generic.Stack[string]]::new()
    $directories = [Collections.Generic.List[string]]::new()
    $pending.Push($Root)
    while ($pending.Count) {
        $directory = $pending.Pop()
        $item = Get-Item -LiteralPath $directory -Force
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "Linked cleanup parent: '$directory'." }
        $directories.Add($directory)
        foreach ($child in Get-ChildItem -LiteralPath $directory -Force) {
            if ($child.Attributes -band [IO.FileAttributes]::ReparsePoint) {
                if ($child.PSIsContainer) { [IO.Directory]::Delete($child.FullName) } else { [IO.File]::Delete($child.FullName) }
            } elseif ($child.PSIsContainer) {
                $pending.Push($child.FullName)
            } else {
                $child.Attributes = [IO.FileAttributes]::Normal
                [IO.File]::Delete($child.FullName)
            }
        }
    }
    for ($index = $directories.Count - 1; $index -ge 0; $index--) { [IO.Directory]::Delete($directories[$index]) }
}

[void][IO.Directory]::CreateDirectory($testRoot)
try {
    Test-Case 'Missing destinations fail without prompting or creating defaults' {
        $fixture = New-Fixture 'required-destinations'
        Assert-Result (Invoke-Clerk save @{ Draft = (New-FixtureDraft $fixture); Worktree = $fixture.Worktree }) 2 'invalid_arguments'
        Assert-Result (Invoke-Clerk verify @{ Worktree = $fixture.Worktree; Executable = $pwsh }) 2 'invalid_arguments'
        Assert (@(Get-ChildItem -LiteralPath $fixture.Private -Force | Where-Object Name -ne 'draft.json').Count -eq 0) 'A default destination was created.'
    }

    Test-Case 'Save and show keep the handoff readable without the checkout' {
        $fixture = New-Fixture 'round-trip'
        $note = "Decision: keep this rationale.`r`nNext: inspect [data]."
        $saved = Save-Fixture $fixture $note
        Assert-Result $saved 0 ''
        Assert ($saved.Result.data.revision -eq (Get-FileHash -LiteralPath $fixture.Memento).Hash) 'Save returned the wrong revision.'
        Assert ($saved.Result.data.candidate.state -eq 'observed') 'Save did not observe the code.'
        Rename-Item -LiteralPath $fixture.Worktree -NewName 'moved away'
        $shown = Invoke-Clerk show @{ Path = $fixture.Memento }
        Assert-Result $shown 0 ''
        Assert (-not $shown.Result.data.legacy -and $shown.Result.data.revision -eq $saved.Result.data.revision) 'Show returned another record.'
        Assert ($shown.Result.data.record.note -ceq $note) 'The authored note changed.'
    }

    Test-Case 'Outdated revisions and caller-written results are refused without changing the memento' {
        $fixture = New-Fixture 'refused-updates'
        $first = Save-Fixture $fixture
        $second = Save-Fixture $fixture 'Second note.' $first.Result.data.revision
        Assert-Result $second 0 ''
        $before = [IO.File]::ReadAllText($fixture.Memento)
        Assert-Result (Save-Fixture $fixture 'Stale writer.' $first.Result.data.revision) 3 'stale_revision'
        Assert-Result (Save-Fixture $fixture 'No revision.') 3 'stale_revision'
        $claimed = Save-Fixture $fixture 'Claimed pass.' $second.Result.data.revision @{ unit = @{ source = 'observed'; outcome = 'passed' } }
        Assert-Result $claimed 2 'clerk_owned_field'
        Assert ([IO.File]::ReadAllText($fixture.Memento) -ceq $before) 'A refused save changed the memento.'
    }

    Test-Case 'A version 1 checkpoint can be shown but not updated' {
        $fixture = New-Fixture 'legacy'
        $legacy = [ordered]@{
            schemaVersion = 1; owner = 'owner-one'; worktree = $fixture.Worktree
            savedAtUtc = '2026-10-22T00:00:00Z'; note = 'Old note.'; candidate = @{}
        } | ConvertTo-Json
        [IO.File]::WriteAllText($fixture.Memento, $legacy)
        $shown = Invoke-Clerk show @{ Path = $fixture.Memento }
        Assert-Result $shown 0 ''
        Assert ($shown.Result.data.legacy -and $shown.Result.data.record.note -eq 'Old note.') 'The legacy checkpoint was not shown as legacy.'
        Assert-Result (Save-Fixture $fixture) 3 'legacy_checkpoint'
        Assert ([IO.File]::ReadAllText($fixture.Memento) -ceq $legacy) 'The legacy checkpoint changed.'
    }

    Test-Case 'A new handoff does not make a pass on older code current' {
        $fixture = New-Fixture 'a-to-b'
        Assert-Result (Invoke-FixtureCheck $fixture 'unit-a' 'exit 0') 0 ''
        $checks = @{ unit = @{ evidence = (Join-Path $fixture.Private 'unit-a\verification.json') } }
        $first = Save-Fixture $fixture 'Handoff on A.' '' $checks
        Assert-Result $first 0 ''

        $onA = Get-FixtureStatus $fixture
        $unit = $onA.Result.data.checks | Where-Object name -eq 'unit'
        Assert ($onA.Result.data.handoff.state -eq 'current' -and $unit.coverage -eq 'current' -and $onA.Result.data.currentPasses -eq 1) `
            'The pass on A was not current on A.'

        [IO.File]::WriteAllText((Join-Path $fixture.Worktree 'tracked [data].txt'), 'candidate B')
        $onB = Get-FixtureStatus $fixture
        $unit = $onB.Result.data.checks | Where-Object name -eq 'unit'
        Assert ($onB.Result.data.handoff.state -eq 'stale' -and $unit.coverage -eq 'stale' -and $onB.Result.data.currentPasses -eq 0) `
            'An edit to B did not make the handoff and the check stale.'

        Assert-Result (Save-Fixture $fixture 'Handoff on B.' $first.Result.data.revision $checks) 0 ''
        $after = Get-FixtureStatus $fixture
        $unit = $after.Result.data.checks | Where-Object name -eq 'unit'
        Assert ($after.Result.data.handoff.state -eq 'current') 'The new handoff on B is not current.'
        Assert ($unit.outcome -eq 'passed' -and $unit.coverage -eq 'stale' -and $after.Result.data.currentPasses -eq 0) `
            'A new note made the pass on A current.'
    }

    Test-Case 'Status reports missing and wrong-job records without comparing them' {
        $fixture = New-Fixture 'wrong-record'
        $missing = Get-FixtureStatus $fixture
        Assert-Result $missing 0 ''
        Assert ($missing.Result.data.record -eq 'missing') 'A missing memento was not reported.'
        Save-Fixture $fixture | Out-Null
        $wrong = Get-FixtureStatus $fixture 'job-2'
        Assert-Result $wrong 0 ''
        Assert ($wrong.Result.data.record -eq 'unknown' -and $null -eq $wrong.Result.data.handoff -and $wrong.Result.data.reasons.Count) `
            'Another job''s memento was compared.'
        [IO.File]::WriteAllText($fixture.Memento, '{"schemaVersion":99}')
        $unsupported = Get-FixtureStatus $fixture
        Assert ($unsupported.Exit -eq 0 -and $unsupported.Result.data.record -eq 'unknown') 'An unsupported record was not reported as unknown.'
    }

    Test-Case 'Candidate fingerprints stay stable in fresh PowerShell processes' {
        $fixture = New-Fixture 'fresh-process-status'
        $first = Save-Fixture $fixture
        foreach ($attempt in 1..3) {
            $json = & $pwsh -NoProfile -NonInteractive -File $clerk status -Path $fixture.Memento -Job job-1 -Json
            Assert ($LASTEXITCODE -eq 0) 'Fresh status process failed.'
            $fresh = ($json -join "`n") | ConvertFrom-Json
            Assert ($fresh.data.handoff.state -eq 'current' -and $fresh.data.handoff.currentFingerprint -eq $first.Result.data.candidate.fingerprint) `
                "Unchanged candidate fingerprint changed in fresh process $attempt."
        }
    }

    if ($IsWindows) {
        Test-Case 'Relative paths, trailing separators and Windows path casing identify the same candidate' {
            $fixture = New-Fixture 'equivalent-paths'
            New-FixtureDraft $fixture | Out-Null
            Push-Location -LiteralPath $fixture.Root
            try {
                $first = Invoke-Clerk save @{
                    Path = '.\private evidence [job]\current [memento].json'
                    Draft = '.\private evidence [job]\draft.json'
                    Worktree = '.\worktree [candidate]\'
                }
                Assert-Result $first 0 ''
                $equivalent = Invoke-Clerk status @{ Path = $fixture.Memento.ToUpperInvariant(); Job = 'job-1' }
                Assert ($equivalent.Result.data.handoff.state -eq 'current') 'Equivalent filesystem paths changed candidate identity.'
                $second = Invoke-Clerk save @{
                    Path = $fixture.Memento
                    Draft = (New-FixtureDraft $fixture)
                    Worktree = $fixture.Worktree.ToUpperInvariant()
                    ExpectedRevision = $first.Result.data.revision
                }
                Assert-Result $second 0 ''
            } finally { Pop-Location }
        }
    }

    Test-Case 'Tracked content and index-only changes invalidate coverage' {
        $fixture = New-Fixture 'tracked-stale'
        $first = Save-Fixture $fixture
        $file = Join-Path $fixture.Worktree 'tracked [data].txt'
        [IO.File]::WriteAllText($file, 'changed tracked content')
        Assert ((Get-FixtureStatus $fixture).Result.data.handoff.state -eq 'stale') 'Tracked edit was missed.'
        Invoke-TestGit $fixture.Worktree @('add', '--all')
        [IO.File]::WriteAllText($file, 'original tracked content')
        $now = (Get-FixtureStatus $fixture).Result.data.handoff
        Assert ($now.state -eq 'stale' -and $now.currentFingerprint -ne $first.Result.data.candidate.fingerprint) 'Index was not covered.'
    }

    Test-Case 'Inherited Git index overrides cannot hide changes in the actual candidate' {
        $fixture = New-Fixture 'inherited-index'
        Save-Fixture $fixture | Out-Null
        $foreignIndex = Join-Path $fixture.Private 'foreign index'
        Copy-Item -LiteralPath (Join-Path $fixture.Worktree '.git\index') -Destination $foreignIndex
        $foreignHash = (Get-FileHash -LiteralPath $foreignIndex).Hash
        $file = Join-Path $fixture.Worktree 'tracked [data].txt'
        [IO.File]::WriteAllText($file, 'staged candidate change')
        Invoke-TestGit $fixture.Worktree @('add', '--all')
        [IO.File]::WriteAllText($file, 'original tracked content')
        $previousIndex = $env:GIT_INDEX_FILE
        try {
            $env:GIT_INDEX_FILE = $foreignIndex
            Assert ((Get-FixtureStatus $fixture).Result.data.handoff.state -eq 'stale') 'An inherited alternate index hid the actual staged change.'
            Assert ((Get-FileHash -LiteralPath $foreignIndex).Hash -eq $foreignHash) 'Observation modified the foreign index.'
        } finally { $env:GIT_INDEX_FILE = $previousIndex }
    }

    Test-Case 'Added, changed and deleted non-ignored untracked content invalidates coverage' {
        $fixture = New-Fixture 'untracked-stale'
        $first = Save-Fixture $fixture
        $file = Join-Path $fixture.Worktree 'untracked [new] file.txt'
        [IO.File]::WriteAllText($file, 'first untracked bytes')
        Assert ((Get-FixtureStatus $fixture).Result.data.handoff.state -eq 'stale') 'Added untracked file was missed.'
        $second = Save-Fixture $fixture 'Includes untracked work.' $first.Result.data.revision
        [IO.File]::WriteAllText($file, 'other untracked bytes')
        Assert ((Get-FixtureStatus $fixture).Result.data.handoff.state -eq 'stale') 'Changed untracked bytes were missed.'
        Save-Fixture $fixture 'Includes changed bytes.' $second.Result.data.revision | Out-Null
        [IO.File]::Delete($file)
        Assert ((Get-FixtureStatus $fixture).Result.data.handoff.state -eq 'stale') 'Deleted untracked file was missed.'
    }

    Test-Case 'Ignored content is an explicit limitation, never claimed as covered' {
        $fixture = New-Fixture 'ignored-limit'
        Save-Fixture $fixture | Out-Null
        [IO.File]::WriteAllText((Join-Path $fixture.Worktree 'ignored.txt'), 'not included')
        $handoff = (Get-FixtureStatus $fixture).Result.data.handoff
        Assert ($handoff.state -eq 'current') 'Ignored content unexpectedly changed the documented fingerprint scope.'
        Assert (($handoff.limitations -join ' ') -match 'ignored') 'Ignored-content coverage gap was hidden.'
    }

    Test-Case 'Actual replacement failure is surfaced and preserves the previous memento' {
        $fixture = New-Fixture 'write-failure'
        $first = Save-Fixture $fixture
        $before = [IO.File]::ReadAllBytes($fixture.Memento)
        $lock = [IO.File]::Open($fixture.Memento, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
        try {
            Assert-Result (Save-Fixture $fixture 'Must fail to replace a locked memento.' $first.Result.data.revision) 4 'write_failed'
        } finally { $lock.Dispose() }
        Assert (([Convert]::ToBase64String([IO.File]::ReadAllBytes($fixture.Memento))) -eq
            [Convert]::ToBase64String($before)) 'Failed save damaged the previous memento.'
        Assert (@(Get-ChildItem -LiteralPath $fixture.Private -Filter '*.tmp' -Force).Count -eq 0) 'Failed save left a temporary file.'
    }

    Test-Case 'Missing parents and in-checkout destinations are refused before writing' {
        $fixture = New-Fixture 'unsafe-destinations'
        $draft = New-FixtureDraft $fixture
        Assert-Result (Invoke-Clerk save @{
            Path = (Join-Path $fixture.Private 'missing\memento.json'); Draft = $draft; Worktree = $fixture.Worktree
        }) 3 'unsafe_destination'
        Assert-Result (Invoke-Clerk save @{
            Path = (Join-Path $fixture.Worktree 'private.json'); Draft = $draft; Worktree = $fixture.Worktree
        }) 3 'unsafe_destination'
        Assert-Result (Invoke-Clerk verify @{
            Worktree = $fixture.Worktree; Executable = $pwsh; Evidence = (Join-Path $fixture.Worktree 'logs')
        }) 3 'unsafe_destination'
        Assert (-not (Test-Path -LiteralPath (Join-Path $fixture.Private 'missing'))) 'Missing parent was created.'
        Assert (-not (Test-Path -LiteralPath (Join-Path $fixture.Worktree 'logs'))) 'Runtime evidence entered the source checkout.'
        if ($IsWindows) {
            $commandScript = Join-Path $fixture.Root 'not-native.cmd'
            [IO.File]::WriteAllText($commandScript, '@echo must not execute implicitly')
            Assert-Result (Invoke-Clerk verify @{
                Worktree = $fixture.Worktree; Executable = $commandScript; Evidence = (Join-Path $fixture.Private 'shell-wrapper')
            }) 2 'invalid_arguments'
            Assert (-not (Test-Path -LiteralPath (Join-Path $fixture.Private 'shell-wrapper'))) 'Script preflight created evidence or ran a shell.'
        }
    }

    Test-Case 'Passing native command preserves stdout/stderr, literal arguments and actual cwd' {
        $fixture = New-Fixture 'passing-command'
        $program = Join-Path $fixture.Root 'check [arguments].ps1'
        [IO.File]::WriteAllText($program, @'
param([string]$First, [string]$Empty, [string]$Last)
[Console]::Out.WriteLine((Get-Location).Path)
[Console]::Out.WriteLine(($First, $Empty, $Last | ConvertTo-Json -Compress))
[Console]::Error.WriteLine('stderr evidence')
exit 0
'@)
        $beforeLocation = (Get-Location).Path
        $outcome = Invoke-Clerk verify @{
            Worktree = $fixture.Worktree
            Executable = $pwsh
            ArgumentList = @('-NoProfile', '-NonInteractive', '-File', $program, 'spaces [brackets] "quotes"', '', 'last')
            Evidence = (Join-Path $fixture.Private 'pass [logs]')
        }
        Assert-Result $outcome 0 ''
        $result = $outcome.Result.data
        $stdout = [IO.File]::ReadAllText($result.stdoutPath)
        $stderr = [IO.File]::ReadAllText($result.stderrPath)
        $record = Read-Evidence $fixture 'pass [logs]'
        Assert ($result.outcome -eq 'passed' -and $record.exitCode -eq 0 -and $record.freshness -eq 'current') 'Passing evidence is wrong.'
        Assert ($stdout.Contains($fixture.Worktree)) 'Command did not run from the specified worktree.'
        Assert ($stdout.Contains('spaces [brackets]') -and $stdout.Contains('\"quotes\"') -and $stdout.Contains(',"",')) 'Argument boundaries changed.'
        Assert ($stderr.Contains('stderr evidence')) 'stderr was lost or mixed with stdout.'
        Assert (-not $stdout.Contains('stderr evidence')) 'stderr leaked into stdout evidence.'
        Assert ((Get-Location).Path -eq $beforeLocation) 'Verification changed the caller location.'
        Assert ($record.startedAtUtc -and $record.completedAtUtc -and $record.candidateBefore.fingerprint) 'Evidence basis or timing missing.'
        Assert ($record.stdoutSha256 -eq (Get-FileHash -LiteralPath $result.stdoutPath).Hash) 'Recorded stdout integrity is wrong.'
    }

    Test-Case 'Failed native command stays failed with its true exit code and both logs' {
        $fixture = New-Fixture 'failing-command'
        $outcome = Invoke-FixtureCheck $fixture 'failed [logs]' "[Console]::Out.WriteLine('partial stdout'); [Console]::Error.WriteLine('check failed'); exit 7"
        Assert-Result $outcome 4 'verification_unsuccessful'
        Assert ($outcome.Result.error.message -like '*exit code 7*') 'The failure message lost the exit code.'
        $record = Read-Evidence $fixture 'failed [logs]'
        Assert ($record.outcome -eq 'failed' -and $record.exitCode -eq 7) 'Failure was turned into a pass.'
        Assert ([IO.File]::ReadAllText($record.stdoutPath).Contains('partial stdout')) 'Failure lost stdout.'
        Assert ([IO.File]::ReadAllText($record.stderrPath).Contains('check failed')) 'Failure lost stderr.'
        Assert ($record.freshness -eq 'current') 'A failed command should still identify its exact candidate.'
    }

    Test-Case 'Failure exits nonzero through the PowerShell script entry point' {
        $fixture = New-Fixture 'entrypoint-exit'
        $wrapper = Join-Path $fixture.Root 'invoke failed check.ps1'
        [IO.File]::WriteAllText($wrapper, @'
param([string]$Clerk, [string]$Worktree, [string]$Executable, [string]$Evidence)
& $Clerk verify -Worktree $Worktree -Executable $Executable -ArgumentList @('-NoProfile', '-NonInteractive', '-Command', 'exit 13') `
    -Evidence $Evidence
exit $LASTEXITCODE
'@)
        & $pwsh -NoProfile -NonInteractive -File $wrapper -Clerk $clerk -Worktree $fixture.Worktree -Executable $pwsh `
            -Evidence (Join-Path $fixture.Private 'entrypoint-failure') 2>&1 | Out-Null
        Assert ($LASTEXITCODE -eq 4) "The clerk process exited $LASTEXITCODE after a failed check."
        Assert ((Read-Evidence $fixture 'entrypoint-failure').exitCode -eq 13) 'True child exit was not retained.'
    }

    Test-Case 'Both output pipes are drained without truncation or deadlock' {
        $fixture = New-Fixture 'large-pipes'
        $outcome = Invoke-FixtureCheck $fixture 'large' "[Console]::Out.Write(('o' * 131072)); [Console]::Error.Write(('e' * 131072)); exit 0"
        Assert-Result $outcome 0 ''
        Assert ((Get-Item -LiteralPath $outcome.Result.data.stdoutPath).Length -eq 131072) 'stdout was truncated.'
        Assert ((Get-Item -LiteralPath $outcome.Result.data.stderrPath).Length -eq 131072) 'stderr was truncated.'
    }

    Test-Case 'A zero-exit command changing candidate content leaves stale evidence and is unsuccessful' {
        $fixture = New-Fixture 'command-changes-candidate'
        $outcome = Invoke-FixtureCheck $fixture 'stale' "[IO.File]::WriteAllText('generated [file].txt', 'new candidate'); exit 0"
        Assert-Result $outcome 4 'verification_unsuccessful'
        $record = Read-Evidence $fixture 'stale'
        Assert ($record.exitCode -eq 0 -and $record.outcome -eq 'passed' -and $record.freshness -eq 'stale') 'Actual exit and stale basis were conflated.'
        Assert ($record.candidateBefore.fingerprint -ne $record.candidateAfter.fingerprint) 'Changed candidate basis was lost.'
    }

    Test-Case 'Launch failures remain blocked and evidence directories are never reused' {
        $fixture = New-Fixture 'blocked-launch'
        $badExecutable = Join-Path $fixture.Root 'not [an executable].exe'
        [IO.File]::WriteAllText($badExecutable, 'not an executable image')
        Assert-Result (Invoke-Clerk verify @{
            Worktree = $fixture.Worktree; Executable = $badExecutable; Evidence = (Join-Path $fixture.Private 'blocked')
        }) 4 'verification_unsuccessful'
        $record = Read-Evidence $fixture 'blocked'
        Assert ($record.outcome -eq 'blocked' -and $null -eq $record.exitCode -and $record.error) 'Launch failure was not persisted honestly.'
        Assert-Result (Invoke-FixtureCheck $fixture 'blocked' 'exit 0') 3 'evidence_exists'
        Assert ((Read-Evidence $fixture 'blocked').outcome -eq 'blocked') 'Existing evidence was overwritten.'
    }

    Test-Case 'Unavailable Git keeps useful notes and reports unknown candidate evidence' {
        $fixture = New-Fixture 'missing-git'
        $originalPath = $env:PATH
        $env:PATH = $fixture.Private
        try {
            $saved = Save-Fixture $fixture
            Assert-Result $saved 0 ''
            $candidate = $saved.Result.data.candidate
            Assert ($candidate.state -eq 'unknown' -and $null -eq $candidate.fingerprint -and $candidate.reasons.Count) 'Missing Git was not explained.'
            $check = Invoke-FixtureCheck $fixture 'unknown' 'exit 0'
            Assert-Result $check 4 'verification_unsuccessful'
            Assert ($check.Result.data.outcome -eq 'passed' -and $check.Result.data.freshness -eq 'unknown') `
                'Missing candidate data became current verification.'
        } finally { $env:PATH = $originalPath }
    }

    Test-Case 'Submodules, sparse modes and nested repositories are explicit unknowns' {
        $fixture = New-Fixture 'submodule-gap'
        $head = (Invoke-TestGit $fixture.Worktree @('rev-parse', 'HEAD')).Trim()
        Invoke-TestGit $fixture.Worktree @('update-index', '--add', '--cacheinfo', "160000,$head,nested-submodule")
        Assert ((Save-Fixture $fixture).Result.data.candidate.state -eq 'unknown') 'Unsupported submodule was called covered.'
        $sparse = New-Fixture 'sparse-gap'
        Invoke-TestGit $sparse.Worktree @('config', '--local', 'core.sparseCheckout', 'true')
        Assert ((Save-Fixture $sparse).Result.data.candidate.state -eq 'unknown') 'Sparse mode was called covered.'
        $nested = New-Fixture 'nested-gap'
        $nestedPath = Join-Path $nested.Worktree 'nested [repository]'
        [void][IO.Directory]::CreateDirectory($nestedPath)
        Invoke-TestGit $nestedPath @('-c', 'init.templateDir=', 'init', '--quiet')
        [IO.File]::WriteAllText((Join-Path $nestedPath 'work.txt'), 'nested work')
        Assert ((Save-Fixture $nested).Result.data.candidate.state -eq 'unknown') 'Nested repository contents were silently skipped.'
    }

    if ($IsWindows) {
        Test-Case 'Junction aliases cannot redirect runtime writes into a repository' {
            $fixture = New-Fixture 'junction-destination'
            $alias = Join-Path $fixture.Private 'linked [checkout]'
            New-Item -ItemType Junction -Path $alias -Target $fixture.Worktree | Out-Null
            Assert-Result (Invoke-Clerk save @{
                Path = (Join-Path $alias 'private.json'); Draft = (New-FixtureDraft $fixture); Worktree = $fixture.Worktree
            }) 3 'unsafe_destination'
            Assert-Result (Invoke-Clerk verify @{
                Worktree = $fixture.Worktree; Executable = $pwsh; Evidence = (Join-Path $alias 'logs')
            }) 3 'unsafe_destination'
            Assert (-not (Test-Path -LiteralPath (Join-Path $fixture.Worktree 'private.json'))) 'Write followed a junction.'
        }
    }

    Test-Case 'Read-only capture runs no hooks, changes no Git state, and creates no evidence in source' {
        $fixture = New-Fixture 'no-surprises'
        $config = Join-Path $fixture.Worktree '.git\config'
        $index = Join-Path $fixture.Worktree '.git\index'
        $beforeConfig = (Get-FileHash -LiteralPath $config).Hash
        $beforeIndex = (Get-FileHash -LiteralPath $index).Hash
        $beforeIndexTime = (Get-Item -LiteralPath $index -Force).LastWriteTimeUtc
        $beforeHead = Invoke-TestGit $fixture.Worktree @('rev-parse', 'HEAD')
        $hook = Join-Path $fixture.Worktree '.git\hooks\post-index-change'
        [void][IO.Directory]::CreateDirectory((Split-Path $hook -Parent))
        [IO.File]::WriteAllText($hook, "#!/bin/sh`necho unexpected > hook-was-run.txt`n")
        Save-Fixture $fixture | Out-Null
        Get-FixtureStatus $fixture | Out-Null
        Invoke-FixtureCheck $fixture 'local-only' 'exit 0' | Out-Null
        Assert ((Get-FileHash -LiteralPath $config).Hash -eq $beforeConfig) 'Git configuration changed.'
        Assert ((Get-FileHash -LiteralPath $index).Hash -eq $beforeIndex) 'Git index content changed.'
        Assert ((Get-Item -LiteralPath $index -Force).LastWriteTimeUtc -eq $beforeIndexTime) 'Git index was refreshed.'
        Assert ((Invoke-TestGit $fixture.Worktree @('rev-parse', 'HEAD')) -eq $beforeHead) 'Git HEAD changed.'
        Assert (-not (Test-Path -LiteralPath (Join-Path $fixture.Worktree 'hook-was-run.txt'))) 'Capture executed a repository hook.'
        Assert ((Invoke-TestGit $fixture.Worktree @('status', '--porcelain')) -join '' -eq '') 'Clerk changed the source checkout.'
    }

    Test-Case 'Memento schema accepts a complete handoff and rejects missing or misspelled facts' {
        Assert (Test-MementoRecord (New-MementoRecord)) 'The contract example did not validate.'

        $successor = New-MementoRecord
        $successor.worker.sessionId = 'session-3'
        Assert (Test-MementoRecord $successor) 'A successor session could not continue the same job.'

        $noNextAction = New-MementoRecord
        $noNextAction.Remove('nextAction')
        Assert (-not (Test-MementoRecord $noNextAction)) 'A handoff without a next action validated.'

        $silentBlock = New-MementoRecord
        $silentBlock.blockers = @()
        Assert (-not (Test-MementoRecord $silentBlock)) 'A blocked job without a blocker validated.'

        $misspelled = New-MementoRecord
        $misspelled.nextStep = 'Typo of nextAction.'
        Assert (-not (Test-MementoRecord $misspelled)) 'A misspelled field was silently accepted.'
    }

    Test-Case 'Memento check references cannot claim an unobserved pass' {
        $noChecks = New-MementoRecord
        $noChecks.checks = [ordered]@{}
        Assert (Test-MementoRecord $noChecks) 'A job with no agreed checks did not validate.'

        $claimedPass = New-MementoRecord
        $claimedPass.checks.smoke.outcome = 'passed'
        Assert (-not (Test-MementoRecord $claimedPass)) 'A check that never ran recorded a pass.'

        $untested = New-MementoRecord
        $untested.checks.unit.Remove('testedFingerprint')
        Assert (-not (Test-MementoRecord $untested)) 'An observed result without its tested candidate validated.'
    }

    Test-Case 'Memento schema rejects other versions and unexplained unknown candidates' {
        $oldVersion = New-MementoRecord
        $oldVersion.schemaVersion = 1
        Assert (-not (Test-MementoRecord $oldVersion)) 'A version-1 checkpoint validated as a memento.'

        $unknown = New-MementoRecord
        $unknown.candidate = [ordered]@{
            worktree = 'C:\work\slot-01'
            repository = $null
            state = 'unknown'
            fingerprint = $null
            reasons = @('Git executable is unavailable.')
        }
        Assert (Test-MementoRecord $unknown) 'An explained unknown candidate did not validate.'

        $unknown.candidate.reasons = @()
        Assert (-not (Test-MementoRecord $unknown)) 'An unknown candidate without a reason validated.'
    }
} finally {
    Remove-TestEntries -Root $testRoot
}

if ($failures.Count) { throw "$($failures.Count) test(s) failed:`n$($failures -join "`n")" }
Write-Host "$passed checks passed. Temporary repositories and evidence removed."
