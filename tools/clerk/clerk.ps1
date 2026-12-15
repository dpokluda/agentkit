<#
.SYNOPSIS
Maintains the records: saves and reads a job's memento, reports what still applies and captures one approved local check.
.DESCRIPTION
Commands:
  save    Turns a draft into a validated memento. Clerk adds the save time, the observed code and the result of each referenced check.
  show    Reads a memento, or a legacy version 1 checkpoint, without touching the worktree or evidence.
  status  Compares a memento and each referenced check with the live worktree. It never runs anything.
  verify  Runs one approved native command once in the worktree and keeps its evidence. It has no time limit.

Readable output goes to stdout and errors to stderr. With -Json, stdout carries one versioned envelope and nothing else.
Exit codes: 0 completed, 2 invalid input, 3 refused, 4 failed operation or unsuccessful verification.
See tools/clerk/README.md for the full contract.
.PARAMETER Command
save, show, status or verify.
.PARAMETER Path
The memento file. Its parent must already exist outside source checkouts.
.PARAMETER Draft
For save: a JSON file with the authored fields. Clerk-owned fields are refused.
.PARAMETER Worktree
For save and verify: the job's worktree, which must be the Git top-level directory.
.PARAMETER ExpectedRevision
For save: the revision you last read. Required to update an existing memento.
.PARAMETER Job
For status: the job ID you expect the memento to belong to.
.PARAMETER Executable
For verify: the absolute path of an approved native .exe or .com.
.PARAMETER ArgumentList
For verify: the exact arguments, passed without a shell.
.PARAMETER Evidence
For verify: a new directory for the evidence. Its parent must already exist outside source checkouts.
.PARAMETER Json
Writes the versioned JSON envelope instead of readable text.
.EXAMPLE
clerk save -Path C:\private\job-17\memento.json -Draft C:\private\job-17\draft.json -Worktree C:\work\slot-01
.EXAMPLE
clerk show -Path C:\private\job-17\memento.json
.EXAMPLE
clerk status -Path C:\private\job-17\memento.json -Job job-17 -Json
.EXAMPLE
clerk verify -Worktree C:\work\slot-01 -Executable 'C:\Program Files\PowerShell\7\pwsh.exe' `
    -ArgumentList '-NoProfile', '-File', '.\tests\Run.ps1' -Evidence C:\private\job-17\unit-1
#>
#Requires -Version 7.0
[CmdletBinding()]
param(
    [Parameter(Position = 0)][string]$Command,
    [string]$Path,
    [string]$Draft,
    [string]$Worktree,
    [string]$ExpectedRevision,
    [string]$Job,
    [string]$Executable,
    [AllowEmptyCollection()][AllowEmptyString()][string[]]$ArgumentList = @(),
    [string]$Evidence,
    [switch]$Json
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
. (Join-Path $PSScriptRoot 'Clerk.Common.ps1')

$warnings = [Collections.Generic.List[object]]::new()

function Resolve-ClerkWorktree([string]$Value) {
    $resolved = Invoke-ClerkStep 'invalid_arguments' 2 { Resolve-ClerkPath $Value 'Worktree' }
    $item = Get-ClerkItem $resolved
    if ($null -eq $item -or -not $item.PSIsContainer) {
        throw (New-ClerkError 'invalid_arguments' "Worktree must be an existing directory: '$resolved'." 2)
    }

    return $resolved
}

# Returns the fingerprint of an observed candidate in a verification record, or null when that code was not observed.
function Get-ClerkObservedFingerprint($Observation) {
    if ($Observation -is [Collections.IDictionary] -and $Observation['state'] -eq 'observed') {
        return $Observation['fingerprint']
    }

    return $null
}

<#
.SYNOPSIS
Turns one evidence reference into an observed check entry, reading the result from the evidence file rather than the caller.
#>
function ConvertTo-ClerkObservedCheck([string]$Name, $Reference, [string]$WorktreePath) {
    $evidencePath = Invoke-ClerkStep 'invalid_draft' 2 { Resolve-ClerkPath ([string]$Reference) "Evidence for check '$Name'" }
    try {
        $attempt = ConvertFrom-ClerkJson ([IO.File]::ReadAllText($evidencePath, [Text.Encoding]::UTF8))
        if ($attempt -isnot [Collections.IDictionary]) {
            throw 'The file is not a JSON object.'
        }

        $hash = Get-ClerkRevision $evidencePath
    } catch {
        $reason = "Evidence for check '$Name' could not be read: $($_.Exception.Message)"
        $warnings.Add([ordered]@{ code = 'evidence_missing'; message = $reason })
        return [ordered]@{ source = 'missing'; reason = $reason }
    }

    if (-not $attempt['worktree'] -or -not (Test-ClerkSamePath ([string]$attempt['worktree']) $WorktreePath)) {
        throw (New-ClerkError 'foreign_evidence' "Evidence for check '$Name' was captured in '$($attempt['worktree'])', not in this job's worktree." 3)
    }

    # The tested code is the code before the attempt; a check can change the code it runs on.
    $tested = Get-ClerkObservedFingerprint $attempt['candidateBefore']
    $entry = [ordered]@{
        source = 'observed'
        path = $evidencePath
        sha256 = $hash
        outcome = $attempt['outcome']
        attemptedAtUtc = $attempt['attemptedAtUtc']
        testedFingerprint = $tested
    }
    if ($null -eq $tested) {
        $entry.reason = 'The code was not observed before this attempt.'
    }

    return $entry
}

function Invoke-ClerkSave {
    $mementoPath = Invoke-ClerkStep 'invalid_arguments' 2 { Resolve-ClerkPath $Path 'Path' }
    $draftPath = Invoke-ClerkStep 'invalid_arguments' 2 { Resolve-ClerkPath $Draft 'Draft' }
    $worktreePath = Resolve-ClerkWorktree $Worktree
    Invoke-ClerkStep 'unsafe_destination' 3 { Assert-ClerkDestination $mementoPath $worktreePath }

    try {
        $authored = ConvertFrom-ClerkJson ([IO.File]::ReadAllText($draftPath, [Text.Encoding]::UTF8))
    } catch {
        throw (New-ClerkError 'invalid_draft' "The draft could not be read as JSON: $($_.Exception.Message)" 2)
    }
    if ($authored -isnot [Collections.IDictionary]) {
        throw (New-ClerkError 'invalid_draft' 'The draft must be a JSON object.' 2)
    }

    foreach ($owned in @('schemaVersion', 'savedAtUtc', 'candidate')) {
        if ($authored.Contains($owned)) {
            throw (New-ClerkError 'clerk_owned_field' "Clerk sets '$owned'; remove it from the draft." 2)
        }
    }

    # Copy authored keys exactly as written, so a miscased or misspelled field fails the schema instead of being repaired.
    $record = [ordered]@{ schemaVersion = 2 }
    $checksKey = $null
    foreach ($key in @($authored.Keys)) {
        if ($key -ceq 'checks') {
            $checksKey = $key
        } else {
            $record[$key] = $authored[$key]
        }
    }

    $record.savedAtUtc = [DateTimeOffset]::UtcNow.ToString('o')
    $live = Get-ClerkCandidate $worktreePath
    $candidate = [ordered]@{ worktree = $worktreePath; repository = $live.repository; state = $live.state; fingerprint = $live.fingerprint }
    if ($live.state -ne 'observed') {
        $candidate.reasons = @($live.reasons)
    }
    $record.candidate = $candidate

    if ($null -ne $checksKey) {
        $draftChecks = $authored[$checksKey]
        if ($draftChecks -is [Collections.IDictionary]) {
            $checks = [ordered]@{}
            foreach ($name in @($draftChecks.Keys)) {
                $entry = $draftChecks[$name]
                if ($entry -is [Collections.IDictionary] -and $entry.Contains('evidence')) {
                    if (@($entry.Keys | Where-Object { $_ -cne 'evidence' }).Count) {
                        throw (New-ClerkError 'clerk_owned_field' "Check '$name' references evidence, so it holds only 'evidence'; Clerk reads the result." 2)
                    }

                    $checks[$name] = ConvertTo-ClerkObservedCheck $name $entry['evidence'] $worktreePath
                } elseif ($entry -is [Collections.IDictionary] -and $entry['source'] -ceq 'observed') {
                    throw (New-ClerkError 'clerk_owned_field' "Check '$name' is observed; reference its evidence file instead of writing the result." 2)
                } else {
                    $checks[$name] = $entry
                }
            }

            $record.checks = $checks
        } else {
            $record.checks = $draftChecks
        }
    }

    $content = ConvertTo-Json -InputObject $record -Depth 12
    $problems = @(Get-ClerkMementoProblems $content)
    if ($problems.Count) {
        throw (New-ClerkError 'invalid_draft' "The completed memento does not match the schema; nothing was written. $($problems -join ' ')" 2)
    }

    $lock = Invoke-ClerkStep 'write_failed' 4 { Open-ClerkLock $mementoPath }
    try {
        $existing = Get-ClerkItem $mementoPath
        if ($null -ne $existing) {
            if ($existing.PSIsContainer) {
                throw (New-ClerkError 'unsafe_destination' "The memento path is a directory: '$mementoPath'." 3)
            }

            try {
                $previous = Read-ClerkRecord $mementoPath
            } catch {
                throw (New-ClerkError 'unsupported_record' "An unrelated file is at the memento path; it was not replaced. $($_.Exception.Message)" 3)
            }

            if ($previous.kind -eq 'legacy') {
                throw (New-ClerkError 'legacy_checkpoint' `
                    "A version 1 checkpoint is at '$mementoPath'. It is not updated; save the memento to a new location." 3)
            }
            if (-not $ExpectedRevision) {
                throw (New-ClerkError 'stale_revision' 'A memento already exists. Read it with show and pass its revision as -ExpectedRevision.' 3)
            }
            if ($previous.revision -ne $ExpectedRevision) {
                throw (New-ClerkError 'stale_revision' 'The memento changed since that revision was read; nothing was overwritten.' 3)
            }

            $old = $previous.record
            if ($old['jobId'] -cne $record['jobId'] -or $old['owner'] -cne $record['owner'] -or
                -not (Test-ClerkSamePath ([string]$old['candidate']['worktree']) $worktreePath)) {
                throw (New-ClerkError 'identity_mismatch' 'The memento belongs to a different job, owner or worktree; use a new location.' 3)
            }
        } elseif ($ExpectedRevision) {
            throw (New-ClerkError 'stale_revision' 'The memento no longer exists; nothing was recreated with an old revision.' 3)
        }

        Write-ClerkFileAtomically $mementoPath $content $ExpectedRevision
    } finally {
        $lock.Dispose()
    }

    return [ordered]@{
        path = $mementoPath
        revision = Get-ClerkRevision $mementoPath
        savedAtUtc = $record.savedAtUtc
        jobId = $record['jobId']
        candidate = $candidate
    }
}

function Invoke-ClerkShow {
    $mementoPath = Invoke-ClerkStep 'invalid_arguments' 2 { Resolve-ClerkPath $Path 'Path' }
    $item = Get-ClerkItem $mementoPath
    if ($null -eq $item -or $item.PSIsContainer) {
        throw (New-ClerkError 'record_missing' "No memento exists at '$mementoPath'." 2)
    }

    $read = Read-ClerkRecord $mementoPath
    return [ordered]@{ path = $mementoPath; revision = $read.revision; legacy = $read.kind -eq 'legacy'; record = $read.record }
}

<#
.SYNOPSIS
Assesses one check entry against the live code. Only intact evidence whose before, after and live code all match is current.
#>
function Get-ClerkCheckCoverage([string]$Name, $Entry, $LiveFingerprint) {
    $result = [ordered]@{
        name = $Name
        source = $Entry['source']
        outcome = $Entry['outcome']
        testedFingerprint = $Entry['testedFingerprint']
        coverage = 'none'
        reasons = @()
    }
    if ($Entry['source'] -ne 'observed') {
        return $result
    }

    try {
        if (-not [IO.File]::Exists([string]$Entry['path'])) {
            throw 'The evidence file is missing.'
        }
        if ((Get-ClerkRevision ([string]$Entry['path'])) -ne $Entry['sha256']) {
            throw 'The evidence file changed after the memento was saved.'
        }

        $attempt = ConvertFrom-ClerkJson ([IO.File]::ReadAllText([string]$Entry['path'], [Text.Encoding]::UTF8))
    } catch {
        $result.coverage = 'unverified'
        $result.reasons = @("$($_.Exception.Message) The saved summary is history only.")
        return $result
    }

    $before = Get-ClerkObservedFingerprint $attempt['candidateBefore']
    $after = Get-ClerkObservedFingerprint $attempt['candidateAfter']

    if (-not $before -or -not $after -or -not $LiveFingerprint) {
        $result.coverage = 'unknown'
        $result.reasons = @('The code before or after the attempt, or the live code, was not observed.')
    } elseif ($before -ne $after) {
        $result.coverage = 'stale'
        $result.reasons = @('The check changed the code it ran on, so it does not verify any code.')
    } elseif ($before -ne $LiveFingerprint) {
        $result.coverage = 'stale'
        $result.reasons = @('The tested code differs from the live code.')
    } else {
        $result.coverage = 'current'
    }

    return $result
}

function Invoke-ClerkStatus {
    $mementoPath = Invoke-ClerkStep 'invalid_arguments' 2 { Resolve-ClerkPath $Path 'Path' }
    if ([string]::IsNullOrWhiteSpace($Job)) {
        throw (New-ClerkError 'invalid_arguments' 'Job is required; status compares only the memento of the job you expect.' 2)
    }

    $data = [ordered]@{
        path = $mementoPath
        record = 'missing'
        revision = $null
        jobId = $Job
        handoff = $null
        checks = @()
        currentPasses = 0
        reasons = @()
    }

    $item = Get-ClerkItem $mementoPath
    if ($null -eq $item) {
        $data.reasons = @('No memento exists at this path.')
        return $data
    }

    try {
        $read = Read-ClerkRecord $mementoPath
    } catch {
        $data.record = 'unknown'
        $data.reasons = @($_.Exception.Message)
        return $data
    }

    $data.revision = $read.revision
    $record = $read.record
    if ($read.kind -eq 'legacy') {
        $data.record = 'unknown'
        $data.reasons = @('This is a version 1 checkpoint; status needs a memento.')
        return $data
    }
    if ($record['jobId'] -cne $Job) {
        $data.record = 'unknown'
        $data.reasons = @("The memento belongs to job '$($record['jobId'])', not '$Job'; nothing was compared.")
        return $data
    }

    $data.record = 'present'
    $saved = $record['candidate']
    $live = Get-ClerkCandidate ([string]$saved['worktree'])
    $handoff = [ordered]@{
        state = 'unknown'
        worktree = $saved['worktree']
        savedFingerprint = $saved['fingerprint']
        currentFingerprint = $live.fingerprint
        reasons = @()
        limitations = @($live.limitations)
    }
    if ($saved['state'] -eq 'observed' -and $live.state -eq 'observed') {
        $handoff.state = if ($saved['fingerprint'] -eq $live.fingerprint) { 'current' } else { 'stale' }
        if ($handoff.state -eq 'stale') {
            $handoff.reasons = @('The code changed since the memento was saved.')
        }
    } else {
        $handoff.reasons = @(@($saved['reasons']) + @($live.reasons) | Where-Object { $_ })
        if (-not $handoff.reasons.Count) {
            $handoff.reasons = @('The saved or live code was not observed.')
        }
    }
    $data.handoff = $handoff

    $data.checks = @(foreach ($name in @($record['checks'].Keys)) {
        Get-ClerkCheckCoverage $name $record['checks'][$name] $live.fingerprint
    })
    $data.currentPasses = @($data.checks | Where-Object { $_.outcome -eq 'passed' -and $_.coverage -eq 'current' }).Count
    return $data
}

<#
.SYNOPSIS
Runs one approved native executable once and keeps its evidence, including failed and blocked attempts.
#>
function Invoke-ClerkVerify {
    $evidenceDirectory = Invoke-ClerkStep 'invalid_arguments' 2 { Resolve-ClerkPath $Evidence 'Evidence' }
    $worktreePath = Resolve-ClerkWorktree $Worktree
    if ([string]::IsNullOrWhiteSpace($Executable) -or -not [IO.Path]::IsPathFullyQualified($Executable)) {
        throw (New-ClerkError 'invalid_arguments' 'Executable is required and must be the absolute path of an approved native executable.' 2)
    }

    $executablePath = Invoke-ClerkStep 'invalid_arguments' 2 { Resolve-ClerkPath $Executable 'Executable' }
    $program = Get-ClerkItem $executablePath
    if ($null -eq $program -or $program.PSIsContainer) {
        throw (New-ClerkError 'invalid_arguments' "Executable does not exist as a file: '$executablePath'." 2)
    }
    if ($IsWindows -and [IO.Path]::GetExtension($executablePath) -notin @('.exe', '.com')) {
        throw (New-ClerkError 'invalid_arguments' 'Executable must be a native .exe or .com; supply an approved interpreter for scripts.' 2)
    }
    if (@($ArgumentList | Where-Object { $null -eq $_ }).Count) {
        throw (New-ClerkError 'invalid_arguments' 'ArgumentList cannot contain null; supply an empty array for no arguments.' 2)
    }

    Invoke-ClerkStep 'unsafe_destination' 3 { Assert-ClerkDestination $evidenceDirectory $worktreePath }
    if ($null -ne (Get-ClerkItem $evidenceDirectory)) {
        throw (New-ClerkError 'evidence_exists' "The evidence directory already exists; choose a new one: '$evidenceDirectory'." 3)
    }

    # Preflight is complete; only now allocate evidence and start the approved command.
    New-Item -ItemType Directory -Path $evidenceDirectory -Confirm:$false | Out-Null
    $record = [ordered]@{
        schemaVersion = 1
        worktree = $worktreePath
        executable = $executablePath
        argumentList = @($ArgumentList)
        attemptedAtUtc = [DateTimeOffset]::UtcNow.ToString('o')
        startedAtUtc = $null
        completedAtUtc = $null
        exitCode = $null
        outcome = 'blocked'
        candidateBefore = Get-ClerkCandidate $worktreePath
        candidateAfter = $null
        freshness = 'unknown'
        stdoutPath = Join-Path $evidenceDirectory 'stdout.log'
        stderrPath = Join-Path $evidenceDirectory 'stderr.log'
        stdoutSha256 = $null
        stderrSha256 = $null
        evidencePath = Join-Path $evidenceDirectory 'verification.json'
        error = $null
        reasons = @()
    }

    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = $executablePath
    $start.WorkingDirectory = $worktreePath
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    foreach ($argument in $ArgumentList) {
        $start.ArgumentList.Add($argument)
    }

    $process = [Diagnostics.Process]::new()
    $process.StartInfo = $start
    $stdoutFile = $null
    $stderrFile = $null
    try {
        $stdoutFile = [IO.File]::Open($record.stdoutPath, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::Read)
        $stderrFile = [IO.File]::Open($record.stderrPath, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::Read)
        if (-not $process.Start()) {
            throw 'Approved executable did not start.'
        }

        $record.startedAtUtc = $process.StartTime.ToUniversalTime().ToString('o')

        # Drain both raw streams concurrently so a full stderr pipe cannot block stdout.
        $stdoutCopy = $process.StandardOutput.BaseStream.CopyToAsync($stdoutFile)
        $stderrCopy = $process.StandardError.BaseStream.CopyToAsync($stderrFile)
        $process.WaitForExit()
        $record.exitCode = $process.ExitCode
        [void]$stdoutCopy.GetAwaiter().GetResult()
        [void]$stderrCopy.GetAwaiter().GetResult()

        $stdoutFile.Flush($true)
        $stderrFile.Flush($true)
        $record.outcome = if ($record.exitCode -eq 0) { 'passed' } else { 'failed' }
    } catch {
        $record.error = $_.Exception.Message
        $record.outcome = 'blocked'
    } finally {
        $record.completedAtUtc = [DateTimeOffset]::UtcNow.ToString('o')
        if ($null -ne $stdoutFile) {
            $stdoutFile.Dispose()
        }
        if ($null -ne $stderrFile) {
            $stderrFile.Dispose()
        }

        $process.Dispose()
    }

    # Command success and code coverage are independent: a passing command can change the code it was checking.
    $record.candidateAfter = Get-ClerkCandidate $worktreePath
    if ($record.candidateBefore.state -eq 'observed' -and $record.candidateAfter.state -eq 'observed') {
        $record.freshness = if ($record.candidateBefore.fingerprint -eq $record.candidateAfter.fingerprint) { 'current' } else { 'stale' }
        if ($record.freshness -eq 'stale') {
            $record.reasons = @('The code changed while the command ran; this evidence does not verify the resulting code.')
        }
    } else {
        $record.reasons = @($record.candidateBefore.reasons) + @($record.candidateAfter.reasons)
    }

    if (Test-Path -LiteralPath $record.stdoutPath -PathType Leaf) {
        $record.stdoutSha256 = (Get-FileHash -LiteralPath $record.stdoutPath).Hash
    }
    if (Test-Path -LiteralPath $record.stderrPath -PathType Leaf) {
        $record.stderrSha256 = (Get-FileHash -LiteralPath $record.stderrPath).Hash
    }

    # Keep failed, blocked and stale evidence too, before reporting the result.
    $content = ConvertTo-Json -InputObject $record -Depth 12
    $stream = [IO.File]::Open($record.evidencePath, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes($content)
        $stream.Write($bytes, 0, $bytes.Length)
        $stream.Flush($true)
    } finally {
        $stream.Dispose()
    }

    if ([IO.File]::ReadAllText($record.evidencePath, [Text.Encoding]::UTF8) -cne $content) {
        throw (New-ClerkError 'persistence_unverified' "The evidence was written but could not be confirmed: '$($record.evidencePath)'." 4 $record)
    }

    $unsuccessful = switch ($true) {
        ($record.outcome -eq 'blocked') { "The command could not run: $($record.error)"; break }
        ($record.outcome -eq 'failed') { "The command failed with exit code $($record.exitCode)."; break }
        ($record.freshness -eq 'stale') { 'The command passed, but it changed the code it ran on.'; break }
        ($record.freshness -ne 'current') { 'The command passed, but the code was not observed, so it does not verify the current work.'; break }
    }
    if ($unsuccessful) {
        throw (New-ClerkError 'verification_unsuccessful' "$unsuccessful Evidence: '$($record.evidencePath)'." 4 $record)
    }

    return $record
}

function Format-ClerkText([string]$Name, $Data) {
    switch ($Name) {
        'save' {
            "Saved memento: $($Data.path)"
            "Revision: $($Data.revision)"
            "Job: $($Data.jobId); code: $($Data.candidate.state)"
        }
        'show' {
            if ($Data.legacy) {
                "Legacy version 1 checkpoint: $($Data.path)"
                "Owner: $($Data.record['owner']); worktree: $($Data.record['worktree']); saved: $($Data.record['savedAtUtc'])"
            } else {
                $record = $Data.record
                "Memento: $($Data.path)"
                "Job: $($record['jobId']); owner: $($record['owner']); status: $($record['status']); worker: $($record['worker']['state'])"
                foreach ($blocker in @($record['blockers'])) { "Blocker: $blocker" }
                "Next action: $($record['nextAction'])"
                foreach ($name in @($record['checks'].Keys)) {
                    $check = $record['checks'][$name]
                    "Check ${name}: $($check['source']) $($check['outcome'])".TrimEnd()
                }
            }
            "Revision: $($Data.revision)"
            ''
            $Data.record['note']
        }
        'status' {
            "Record: $($Data.record) ($($Data.path))"
            if ($Data.handoff) {
                "Handoff: $($Data.handoff.state)"
                foreach ($check in $Data.checks) {
                    $result = @($check.source, $check.outcome | Where-Object { $_ }) -join ' '
                    "Check $($check.name): $result, coverage $($check.coverage)"
                }
                "Current passes: $($Data.currentPasses)"
            }
            foreach ($reason in @($Data.reasons) + @(if ($Data.handoff) { $Data.handoff.reasons })) { "Note: $reason" }
        }
        'verify' {
            "Outcome: $($Data.outcome); exit code: $($Data.exitCode); code coverage: $($Data.freshness)"
            "Evidence: $($Data.evidencePath)"
        }
    }
}

$exitCode = 0
$data = $null
$problem = $null
try {
    $data = switch ($Command) {
        'save' { Invoke-ClerkSave }
        'show' { Invoke-ClerkShow }
        'status' { Invoke-ClerkStatus }
        'verify' { Invoke-ClerkVerify }
        default { throw (New-ClerkError 'invalid_arguments' 'Command must be save, show, status or verify.' 2) }
    }
} catch {
    $exception = $_.Exception
    if ($exception.Data.Contains('clerkCode')) {
        $problem = [ordered]@{ code = $exception.Data['clerkCode']; message = $exception.Message }
        $exitCode = $exception.Data['clerkExit']
        $data = $exception.Data['clerkData']
    } else {
        $problem = [ordered]@{ code = 'operation_failed'; message = $exception.Message }
        $exitCode = 4
    }
}

if ($Json) {
    $envelope = [ordered]@{ schemaVersion = 1; ok = $null -eq $problem; data = $data; error = $problem; warnings = @($warnings) }
    Write-Output (ConvertTo-Json -InputObject $envelope -Depth 20)
} else {
    if ($null -ne $data) {
        Format-ClerkText $Command $data | Write-Output
    }
    foreach ($warning in $warnings) {
        [Console]::Error.WriteLine("clerk ${Command} warning: $($warning.message)")
    }
    if ($null -ne $problem) {
        [Console]::Error.WriteLine("clerk ${Command}: $($problem.message)")
    }
}

exit $exitCode
