#Requires -Version 7.0
<#
.SYNOPSIS
Shared path, record, evidence and candidate functions for the clerk command.
.DESCRIPTION
A memento holds an authored handoff and the candidate Clerk observed when saving it.
Candidate records distinguish observed content from unknown coverage; ignored and external inputs remain outside the fingerprint.
These functions do not discover jobs, run project checks or authorize writes.
#>

$script:ClerkSchemaPath = Join-Path $PSScriptRoot 'memento.schema.json'
$script:ClerkComparison = if ($IsWindows) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }

<#
.SYNOPSIS
Creates an error carrying the contract code, the process exit code and optional result data.
#>
function New-ClerkError([string]$Code, [string]$Message, [int]$ExitCode, $Data = $null) {
    $exception = [InvalidOperationException]::new($Message)
    $exception.Data['clerkCode'] = $Code
    $exception.Data['clerkExit'] = $ExitCode
    $exception.Data['clerkData'] = $Data
    return $exception
}

<#
.SYNOPSIS
Runs one step and reports any plain failure under the given contract code; errors that already carry a code pass through.
#>
function Invoke-ClerkStep([string]$Code, [int]$ExitCode, [scriptblock]$Step) {
    try {
        & $Step
    } catch {
        if ($_.Exception.Data.Contains('clerkCode')) {
            throw
        }

        throw (New-ClerkError $Code $_.Exception.Message $ExitCode)
    }
}

# Newer PowerShell versions infer JSON dates unless told to preserve authored strings.
function ConvertFrom-ClerkJson([string]$Text) {
    $options = @{ AsHashtable = $true; ErrorAction = 'Stop' }
    if ((Get-Command ConvertFrom-Json).Parameters.ContainsKey('DateKind')) {
        $options.DateKind = 'String'
    }

    return ConvertFrom-Json -InputObject $Text @options
}

function Get-ClerkRevision([string]$Path) {
    return (Get-FileHash -LiteralPath $Path -Algorithm SHA256).Hash
}

function Test-ClerkSamePath([string]$Left, [string]$Right) {
    return $Left.TrimEnd('\', '/').Equals($Right.TrimEnd('\', '/'), $script:ClerkComparison)
}

<#
.SYNOPSIS
Validates a complete memento against the version 2 schema and returns the reasons it fails, or an empty list.
#>
function Get-ClerkMementoProblems([string]$Json) {
    $problems = $null
    $valid = $Json | Test-Json -SchemaFile $script:ClerkSchemaPath -ErrorAction SilentlyContinue -ErrorVariable problems
    if ($valid) {
        return @()
    }

    return @($problems | ForEach-Object { $_.Exception.Message })
}

<#
.SYNOPSIS
Reads the record at a path as a version 2 memento or a version 1 legacy checkpoint.
.DESCRIPTION
Anything else, including an unparseable file or a memento that fails the schema, is reported as unsupported_record.
The revision is the SHA-256 of the file's bytes.
#>
function Read-ClerkRecord([string]$Path) {
    try {
        $text = [IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8)
        $revision = Get-ClerkRevision $Path
        $record = ConvertFrom-ClerkJson $text
    } catch {
        throw (New-ClerkError 'unsupported_record' "Record could not be read as JSON: '$Path'. $($_.Exception.Message)" 4)
    }

    if ($record -isnot [Collections.IDictionary]) {
        throw (New-ClerkError 'unsupported_record' "Record is not a JSON object: '$Path'." 4)
    }

    if ($record['schemaVersion'] -eq 1) {
        return @{ kind = 'legacy'; record = $record; revision = $revision }
    }

    $problems = @(Get-ClerkMementoProblems $text)
    if ($problems.Count) {
        throw (New-ClerkError 'unsupported_record' "Record is not a valid version 2 memento: '$Path'. $($problems -join ' ')" 4)
    }

    return @{ kind = 'memento'; record = $record; revision = $revision }
}

<#
.SYNOPSIS
Takes the cooperating-writer lock beside a memento. The empty lock file stays in place.
#>
function Open-ClerkLock([string]$Path) {
    $lockPath = "$Path.lock"
    Assert-ClerkUnlinkedPath $lockPath
    return [IO.File]::Open($lockPath, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
}

<#
.SYNOPSIS
Replaces a file with new content through a flushed temporary sibling, then confirms the content by reading it back.
.DESCRIPTION
Call while holding the lock. An existing file must still have the expected revision.
A failed replacement leaves the previous file intact; a failed readback is reported as unverified persistence.
#>
function Write-ClerkFileAtomically([string]$Path, [string]$Content, [string]$ExpectedRevision) {
    $temporary = "$Path.$([guid]::NewGuid().ToString('N')).tmp"
    try {
        $stream = [IO.File]::Open($temporary, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
        try {
            $bytes = [Text.Encoding]::UTF8.GetBytes($Content)
            $stream.Write($bytes, 0, $bytes.Length)
            $stream.Flush($true)
        } finally {
            $stream.Dispose()
        }

        $exists = [IO.File]::Exists($Path)
        if ($exists -and (Get-ClerkRevision $Path) -ne $ExpectedRevision) {
            throw (New-ClerkError 'stale_revision' "The memento changed during the save; nothing was overwritten: '$Path'." 3)
        }

        try {
            [IO.File]::Move($temporary, $Path, $exists)
            $temporary = $null
        } catch {
            throw (New-ClerkError 'write_failed' "The memento could not be replaced; the previous file is intact: $($_.Exception.Message)" 4)
        }

        try {
            $readback = [IO.File]::ReadAllText($Path, [Text.Encoding]::UTF8)
        } catch {
            $readback = $null
        }

        if ($readback -cne $Content) {
            throw (New-ClerkError 'persistence_unverified' "The memento was written but its content could not be confirmed: '$Path'." 4)
        }
    } finally {
        if ($temporary -and [IO.File]::Exists($temporary)) {
            [IO.File]::Delete($temporary)
        }
    }
}

function Resolve-ClerkPath([string]$Path, [string]$Name) {
    if ([string]::IsNullOrWhiteSpace($Path)) {
        throw "$Name is required; no default destination or worktree is selected."
    }

    $provider = $null
    $drive = $null
    $fullPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Path, [ref]$provider, [ref]$drive)
    if ($provider.Name -ne 'FileSystem') {
        throw "$Name must be a filesystem path."
    }

    $fullPath = [IO.Path]::GetFullPath($fullPath)
    if ($fullPath.Length -gt [IO.Path]::GetPathRoot($fullPath).Length) {
        $fullPath = $fullPath.TrimEnd('\', '/')
    }

    return $fullPath
}

function Get-ClerkItem([string]$Path) {
    try {
        return Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    } catch [System.Management.Automation.ItemNotFoundException] {
        return $null
    }
}

function Assert-ClerkUnlinkedPath([string]$Path) {
    $current = $Path
    while ($current) {
        $item = Get-ClerkItem $current
        if ($null -ne $item -and ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw "Linked paths are not supported here: '$current'. Use the direct filesystem path."
        }

        $current = [IO.Path]::GetDirectoryName($current)
    }
}

<#
.SYNOPSIS
Requires an existing private parent; source checkouts and linked ancestry cannot receive mementos or evidence.
#>
function Assert-ClerkDestination([string]$Path, [string]$Worktree) {
    Assert-ClerkUnlinkedPath $Path
    $parent = [IO.Path]::GetDirectoryName($Path)
    $item = Get-ClerkItem $parent
    if ($null -eq $item -or -not $item.PSIsContainer) {
        throw "Destination parent must already be an existing directory: '$parent'."
    }

    $comparison = if ($IsWindows) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
    $toolCheckout = Split-Path (Split-Path $PSScriptRoot -Parent) -Parent
    foreach ($source in @($Worktree, $toolCheckout)) {
        $prefix = $source.TrimEnd([IO.Path]::DirectorySeparatorChar) + [IO.Path]::DirectorySeparatorChar
        if ($Path.Equals($source, $comparison) -or $Path.StartsWith($prefix, $comparison)) {
            throw "Mementos and evidence must stay outside source checkouts: '$Path'."
        }
    }

    # The destination could be in a third checkout, not just this job or the AgentKit source.
    $current = $parent
    while ($current) {
        if ($null -ne (Get-ClerkItem (Join-Path $current '.git'))) {
            throw "Mementos and evidence must stay outside Git checkouts: '$Path'."
        }

        $current = [IO.Path]::GetDirectoryName($current)
    }
}

function Get-ClerkTextHash([AllowEmptyString()][string]$Text) {
    $stream = [IO.MemoryStream]::new([Text.Encoding]::UTF8.GetBytes($Text))
    try {
        return (Get-FileHash -InputStream $stream -Algorithm SHA256).Hash
    } finally {
        $stream.Dispose()
    }
}

<#
.SYNOPSIS
Runs read-only Git with literal arguments and isolated Git settings, preserving separate stdout and error evidence.
#>
function Invoke-ClerkGitRead([string]$Executable, [string]$Worktree, [string[]]$Arguments, [int[]]$AllowedExitCodes = @(0)) {
    $start = [Diagnostics.ProcessStartInfo]::new()
    $start.FileName = $Executable
    $start.WorkingDirectory = $Worktree
    $start.UseShellExecute = $false
    $start.CreateNoWindow = $true
    $start.RedirectStandardOutput = $true
    $start.RedirectStandardError = $true
    $start.StandardOutputEncoding = [Text.Encoding]::UTF8

    # An inherited alternate index or repository must not hide the actual job's candidate.
    foreach ($name in @($start.Environment.Keys)) {
        if ($name.StartsWith('GIT_', [StringComparison]::OrdinalIgnoreCase)) {
            [void]$start.Environment.Remove($name)
        }
    }

    $start.Environment['GIT_TERMINAL_PROMPT'] = '0'
    $start.Environment['GCM_INTERACTIVE'] = 'Never'
    $start.Environment['GIT_NO_LAZY_FETCH'] = '1'

    foreach ($argument in @('--no-optional-locks', '--no-pager', '-c', 'core.fsmonitor=false',
            '-c', 'core.untrackedCache=false', '-C', $Worktree) + $Arguments) {
        $start.ArgumentList.Add($argument)
    }

    $process = [Diagnostics.Process]::new()
    $process.StartInfo = $start
    try {
        if (-not $process.Start()) {
            throw 'Git did not start.'
        }

        $stdout = $process.StandardOutput.ReadToEndAsync()
        $stderr = $process.StandardError.ReadToEndAsync()
        $process.WaitForExit()
        $output = $stdout.GetAwaiter().GetResult()
        $errorText = $stderr.GetAwaiter().GetResult()

        if ($process.ExitCode -notin $AllowedExitCodes) {
            throw "Git $($Arguments -join ' ') failed with exit code $($process.ExitCode): $($errorText.Trim())"
        }

        return $output
    } finally {
        $process.Dispose()
    }
}

<#
.SYNOPSIS
Fingerprints the exact local Git candidate, including staged changes and non-ignored untracked file bytes.
.DESCRIPTION
Unknown or unsupported observations return reasons, not a clean claim.
This is not an atomic filesystem snapshot, and it does not prove that no other writer is active.
#>
function Get-ClerkCandidate([string]$Worktree) {
    $candidate = [ordered]@{
        state = 'unknown'
        observedAtUtc = [DateTimeOffset]::UtcNow.ToString('o')
        worktree = $Worktree
        repository = $null
        head = $null
        branch = $null
        fingerprint = $null
        indexSha256 = $null
        trackedFileCount = $null
        untrackedFileCount = $null
        coverage = 'Git HEAD, branch, index entries, tracked file bytes and non-ignored untracked file bytes'
        limitations = @(
            'Ignored files, timestamps, permissions, external dependencies and environment are not fingerprinted.'
            'Snapshots are observations, not a filesystem lock; stop concurrent writers before capture or verification.'
        )
        reasons = @()
    }

    try {
        Assert-ClerkUnlinkedPath $Worktree
        $directory = Get-ClerkItem $Worktree
        if ($null -eq $directory -or -not $directory.PSIsContainer) {
            throw "Worktree directory is unavailable: '$Worktree'."
        }

        $git = Get-Command git -CommandType Application -ErrorAction Ignore | Select-Object -First 1
        if ($null -eq $git) {
            throw 'Git executable is unavailable; candidate freshness is unknown.'
        }

        # Bind coverage to this top-level checkout and physical clone, not just a branch or remote name.
        $options = @{ Executable = $git.Source; Worktree = $Worktree }
        $root = (Invoke-ClerkGitRead @options -Arguments @('rev-parse', '--show-toplevel')).Trim()
        if ($IsWindows) {
            $root = $root.Replace('/', '\')
        }

        $root = [IO.Path]::GetFullPath($root)
        $comparison = if ($IsWindows) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
        if (-not $root.TrimEnd('\', '/').Equals($Worktree.TrimEnd('\', '/'), $comparison)) {
            throw "Worktree must be the Git top-level directory for candidate coverage; observed '$root'."
        }

        $common = (Invoke-ClerkGitRead @options -Arguments @('rev-parse', '--git-common-dir')).Trim()
        if ($IsWindows) {
            $common = $common.Replace('/', '\')
        }
        if (-not [IO.Path]::IsPathRooted($common)) {
            $common = Join-Path $Worktree $common
        }

        $candidate.repository = [IO.Path]::GetFullPath($common)
        Assert-ClerkUnlinkedPath $candidate.repository

        $candidate.head = (Invoke-ClerkGitRead @options -Arguments @('rev-parse', '--verify', 'HEAD')).Trim()
        $branch = (Invoke-ClerkGitRead @options -Arguments @('symbolic-ref', '--quiet', '--short', 'HEAD') -AllowedExitCodes @(0, 1)).Trim()
        if ($branch) {
            $candidate.branch = $branch
        }

        $sparse = (Invoke-ClerkGitRead @options -Arguments @('config', '--bool', 'core.sparseCheckout') -AllowedExitCodes @(0, 1)).Trim()
        if ($sparse -eq 'true') {
            throw 'Sparse checkouts are not covered by this candidate helper.'
        }

        # Hash index entries, not short-status text: staged content can change while the worktree bytes stay identical.
        $index = Invoke-ClerkGitRead @options -Arguments @('ls-files', '--stage', '-z')
        $untracked = Invoke-ClerkGitRead @options -Arguments @('ls-files', '--others', '--exclude-standard', '-z')
        $files = [Collections.Generic.List[object]]::new()
        $trackedPaths = [Collections.Generic.List[string]]::new()
        foreach ($entry in $index.Split([char]0, [StringSplitOptions]::RemoveEmptyEntries)) {
            if ($entry -notmatch '(?s)^(?<mode>[0-9]{6}) [0-9a-f]+ (?<stage>[0-3])\t(?<path>.*)$') {
                throw 'Git returned an unsupported index entry.'
            }

            if ($Matches.mode -in @('160000', '040000') -or $Matches.stage -ne '0') {
                throw 'Submodule, sparse-index and unmerged index entries are not covered by this candidate helper.'
            }

            $trackedPaths.Add($Matches.path)
        }

        # Include file bytes and absence markers so edits, additions and deletions invalidate the same saved basis.
        $untrackedPaths = @($untracked.Split([char]0, [StringSplitOptions]::RemoveEmptyEntries))
        foreach ($relative in @($trackedPaths.ToArray()) + $untrackedPaths) {
            $local = if ($IsWindows) { $relative.Replace('/', '\') } else { $relative }
            $filePath = Join-Path $Worktree $local
            Assert-ClerkUnlinkedPath $filePath
            $item = Get-ClerkItem $filePath
            if ($null -ne $item -and $item.PSIsContainer) {
                throw "Nested repositories or directory entries are not covered: '$relative'."
            }

            $hash = if ($null -eq $item) { $null } else { (Get-FileHash -LiteralPath $filePath -Algorithm SHA256).Hash }
            $files.Add([ordered]@{ path = $relative; present = $null -ne $item; sha256 = $hash })
        }

        $candidate.indexSha256 = Get-ClerkTextHash $index
        $basis = [ordered]@{
            worktree = if ($IsWindows) { $root.ToUpperInvariant() } else { $root }
            repository = if ($IsWindows) { $candidate.repository.ToUpperInvariant() } else { $candidate.repository }
            head = $candidate.head
            branch = $candidate.branch
            indexSha256 = $candidate.indexSha256
            files = $files.ToArray()
        }

        $candidate.fingerprint = Get-ClerkTextHash (ConvertTo-Json -InputObject $basis -Depth 8 -Compress)
        $candidate.trackedFileCount = $trackedPaths.Count
        $candidate.untrackedFileCount = $untrackedPaths.Count
        $candidate.state = 'observed'
    } catch {
        $candidate.state = 'unknown'
        $candidate.fingerprint = $null
        $candidate.reasons = @($_.Exception.Message)
    }

    return [pscustomobject]$candidate
}
