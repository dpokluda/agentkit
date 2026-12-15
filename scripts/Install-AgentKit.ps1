#Requires -Version 7.0
<#
.SYNOPSIS
Links the public AgentKit into a home directory and both agent profiles.
.DESCRIPTION
Creates agentkit first, then profile links that point through that home alias.
Any occupied link location, including an already-correct or broken link, stops preflight
without changes, unless Force is set. Force replaces existing links (symbolic links and
junctions, including broken ones) by unlinking them; their targets are never changed.
A real file or directory at a link location stops installation preflight, with or without Force.
Clear removes only links at the listed installation locations, leaving real entries
and link targets alone. It does not require the source content or create any entries.
Clear and Force cannot be combined. Linked profile parents are rejected in either mode.
Later link-creation errors stop the script; earlier links remain because there is no rollback.
WhatIf previews link creation and replacement without changing files or creating profile folders.

When HomeRoot is the current user's home, the installer also sets up the tools, using ~/.local/bin, the per-user
command folder that other tools such as uv also use. It builds Ranger and Clerk as single files for this platform
and copies them there as `ranger` and `clerk`. On Windows the installer adds the folder to the user PATH if needed;
on macOS and Linux it prints instructions if the folder is not on PATH and does not edit shell startup files.
The install record keeps each copy's hash, so Clear removes only the installer's own commands, along with
Unix legacy PATH blocks, and leaves the build output in place. Launchers and links from earlier installs are
replaced. On Windows Clear removes ~/.local/bin from PATH only if the installer added it and the folder is now empty.
Legacy Windows checkout PATH entries require manual review.
An isolated HomeRoot never builds tools or changes PATH.
Ranger's workspace operations remain Windows-only; making the command available on Unix does not
add support for those operations.

On Unix, add ~/.local/bin to your shell's PATH if needed. The installer does not install PowerShell, Git,
or the .NET SDK, and it does not change system-wide configuration.

The installer prints one line per completed step and a summary. Redirect stream 6 to silence it.

OPINIONS.md and VOICE.md live in each agent's root and are consulted through GLOBAL's
directions. They are not installed as automatically loaded modular rules.
.PARAMETER ContentRoot
AgentKit content root. Defaults to the parent of this script's directory.
An explicit relative path is resolved against the caller before navigating home.
Not required to exist when Clear is set.
.PARAMETER HomeRoot
Existing home directory. Defaults to HOME; use a temporary directory for a trial install.
.PARAMETER Force
Replaces existing links at the link locations. Real files and directories are still refused.
.PARAMETER Clear
Removes installed links without reinstalling. Real files, directories, and link targets are preserved.
.EXAMPLE
.\Install-AgentKit.ps1 -HomeRoot $temporaryHome -WhatIf
Previews the links without changing the temporary home.
.EXAMPLE
.\Install-AgentKit.ps1 -Force -WhatIf
Previews which existing links in the real profile would be replaced, without changing anything.
.EXAMPLE
.\Install-AgentKit.ps1 -HomeRoot $temporaryHome -Clear -WhatIf
Previews removal of installation links from the temporary home.
#>
[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'Medium')]
param(
    [ValidateNotNullOrEmpty()]
    [string]$ContentRoot = (Split-Path -Path $PSScriptRoot -Parent),

    [ValidateNotNullOrEmpty()]
    [string]$HomeRoot = $HOME,

    [switch]$Force,

    [switch]$Clear
)

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'
if ($Force -and $Clear) {
    throw 'Use either -Force or -Clear, not both.'
}

function Get-ExistingItem {
    param([string]$Path)

    try {
        # Read hidden entries and broken links as occupied; this never forces a write.
        return Get-Item -LiteralPath $Path -Force -ErrorAction Stop
    } catch [System.Management.Automation.ItemNotFoundException] {
        return $null
    }
}

function Test-Link($Item) {
    return [bool]($Item.Attributes -band [IO.FileAttributes]::ReparsePoint)
}

# Removes only the link itself. A non-recursive delete of a directory link never traverses its target.
function Remove-ExistingLink([string]$Path) {
    $item = Get-ExistingItem -Path $Path
    if ($null -eq $item) {
        return
    }
    if (-not (Test-Link $item)) {
        throw "Link location '$Path' is no longer a link; nothing was removed."
    }

    if ($item.Attributes -band [IO.FileAttributes]::Directory) {
        [IO.Directory]::Delete($Path)
    } else {
        [IO.File]::Delete($Path)
    }
}

# Reads the user PATH without expanding variables such as %USERPROFILE%, so a rewrite keeps them.
function Get-UserPathEntries {
    $key = [Microsoft.Win32.Registry]::CurrentUser.OpenSubKey('Environment')
    try {
        $value = if ($key) { $key.GetValue('Path', '', [Microsoft.Win32.RegistryValueOptions]::DoNotExpandEnvironmentNames) } else { '' }
        return @(([string]$value) -split ';' | Where-Object { $_ })
    } finally {
        if ($key) { $key.Dispose() }
    }
}

function Test-SamePathEntry([string]$Entry, [string]$Path) {
    $expanded = [Environment]::ExpandEnvironmentVariables($Entry).TrimEnd('\')
    return [string]::Equals($expanded, $Path.TrimEnd('\'), [StringComparison]::OrdinalIgnoreCase)
}

# Writes the user PATH and notifies running programs, such as Explorer, so newly started apps see it.
function Set-UserPathEntries([string[]]$Entries) {
    $key = [Microsoft.Win32.Registry]::CurrentUser.CreateSubKey('Environment')
    try {
        $key.SetValue('Path', ($Entries -join ';'), [Microsoft.Win32.RegistryValueKind]::ExpandString)
    } finally {
        $key.Dispose()
    }

    Add-Type -Namespace AgentKitInstaller -Name NativeMethods -MemberDefinition @'
[DllImport("user32.dll", CharSet = CharSet.Unicode)]
public static extern IntPtr SendMessageTimeout(IntPtr window, uint message, UIntPtr wParam, string lParam, uint flags, uint timeout, out UIntPtr result);
'@
    $result = [UIntPtr]::Zero
    $broadcast = [IntPtr]0xffff
    $settingChange = 0x1A
    $abortIfHung = 2
    [void][AgentKitInstaller.NativeMethods]::SendMessageTimeout($broadcast, $settingChange, [UIntPtr]::Zero, 'Environment', $abortIfHung, 5000, [ref]$result)
}

function Test-AnyPathEntry([string]$Entry, [string[]]$Paths) {
    foreach ($path in $Paths) {
        if (Test-SamePathEntry $Entry $path) { return $true }
    }
    return $false
}

function Get-UnixClearProfileFiles([string]$HomePath) {
    $paths = [Collections.Generic.List[string]]::new()
    foreach ($name in @('.bashrc', '.bash_profile', '.bash_login', '.profile', '.zshrc')) {
        $paths.Add((Join-Path $HomePath $name))
    }
    if ($env:ZDOTDIR -and [IO.Path]::IsPathRooted($env:ZDOTDIR)) {
        $paths.Add((Join-Path $env:ZDOTDIR '.zshrc'))
    }
    return @($paths | Select-Object -Unique)
}

function Get-UnixPathBlockSpan([string]$Content) {
    $startMarker = '# >>> AgentKit managed PATH v1 >>>'
    $endMarker = '# <<< AgentKit managed PATH v1 <<<'
    $startIndex = $Content.IndexOf($startMarker, [StringComparison]::Ordinal)
    $endIndex = $Content.IndexOf($endMarker, [StringComparison]::Ordinal)
    $secondStart = if ($startIndex -ge 0) { $Content.IndexOf($startMarker, $startIndex + $startMarker.Length, [StringComparison]::Ordinal) } else { -1 }
    $secondEnd = if ($endIndex -ge 0) { $Content.IndexOf($endMarker, $endIndex + $endMarker.Length, [StringComparison]::Ordinal) } else { -1 }

    if ($startIndex -lt 0 -and $endIndex -lt 0) {
        return $null
    }
    if ($startIndex -lt 0 -or $endIndex -lt 0 -or $secondStart -ge 0 -or $secondEnd -ge 0 -or $startIndex -ge $endIndex) {
        throw 'An installer-owned shell PATH block is incomplete or ambiguous. Inspect the shell startup file before retrying.'
    }
    if (($startIndex -gt 0 -and $Content[$startIndex - 1] -ne "`n") -or
        ($endIndex -gt 0 -and $Content[$endIndex - 1] -notin @("`n", "`r"))) {
        throw 'An installer-owned shell PATH marker is not on its own line. Inspect the shell startup file before retrying.'
    }

    $afterStart = $startIndex + $startMarker.Length
    if ($afterStart -lt $Content.Length -and $Content[$afterStart] -notin @("`n", "`r")) {
        throw 'An installer-owned shell PATH marker is not on its own line. Inspect the shell startup file before retrying.'
    }

    $afterEnd = $endIndex + $endMarker.Length
    if ($afterEnd -lt $Content.Length -and $Content[$afterEnd] -notin @("`n", "`r")) {
        throw 'An installer-owned shell PATH marker is not on its own line. Inspect the shell startup file before retrying.'
    }
    if ($afterEnd -lt $Content.Length -and $Content[$afterEnd] -eq "`r") {
        $afterEnd++
    }
    if ($afterEnd -lt $Content.Length -and $Content[$afterEnd] -eq "`n") {
        $afterEnd++
    }
    return [pscustomobject]@{ Start = $startIndex; Length = $afterEnd - $startIndex }
}

function ConvertTo-UnixShellLiteral([string]$Value) {
    if ($Value.Contains(':') -or $Value.Contains("`n") -or $Value.Contains("`r")) {
        throw "Tool path '$Value' cannot be represented safely in a Unix PATH entry."
    }
    return "'" + $Value.Replace("'", "'\''") + "'"
}

function Remove-UnixPathBlock([string]$Content, $Span) {
    return $Content.Remove($Span.Start, $Span.Length)
}

function Get-ProfileContent([string]$Path) {
    $item = Get-ExistingItem $Path
    if ($null -eq $item) {
        return ''
    }
    if ($item.PSIsContainer -or (Test-Link $item)) {
        throw "Shell startup location '$Path' is not a regular file. No shell configuration was changed."
    }
    return [IO.File]::ReadAllText($Path)
}

function Assert-RealDirectoryIfPresent([string]$Path) {
    $item = Get-ExistingItem $Path
    if ($null -ne $item -and (-not $item.PSIsContainer -or (Test-Link $item))) {
        throw "Installation directory '$Path' is not a real directory. No links were changed."
    }
}

function Get-CommandRecord([string]$Path) {
    $item = Get-ExistingItem $Path
    if ($null -eq $item) { return $null }
    if ($item.PSIsContainer -or (Test-Link $item)) {
        throw "Command installation record '$Path' is not a regular file."
    }
    try {
        $record = [IO.File]::ReadAllText($Path) | ConvertFrom-Json -AsHashtable -ErrorAction Stop
    } catch {
        throw "Command installation record '$Path' is invalid: $($_.Exception.Message)"
    }
    $hashKeys = @('rangerSha256', 'clerkSha256')
    $extraKeys = @($record.Keys | Where-Object { $_ -notin @('schemaVersion', 'checkout', 'pathAdded') })
    if ($record -isnot [System.Collections.IDictionary] -or
        -not $record.Contains('schemaVersion') -or -not $record.Contains('checkout') -or -not $record.Contains('pathAdded') -or
        $record.schemaVersion -ne 1 -or $record.checkout -isnot [string] -or
        -not [IO.Path]::IsPathFullyQualified($record.checkout) -or $record.pathAdded -isnot [bool] -or
        @($extraKeys | Where-Object { $_ -notin $hashKeys -or $record[$_] -isnot [string] -or $record[$_] -notmatch '^[0-9A-F]{64}$' }).Count) {
        throw "Command installation record '$Path' has an unsupported format."
    }
    return $record
}

# Tools are copied into the shared command folder; only a file whose hash matches the record is the installer's own.
# Earlier installs linked a checkout launcher on Unix instead, and that link is owned too.
function Test-OwnedTool($Item, $Record, [string]$HashKey, [string]$OldLink) {
    if ($null -eq $Item -or $null -eq $Record) { return $false }
    if ($OldLink -and (Test-ExpectedLink $Item $OldLink)) { return $true }
    if ($Item.PSIsContainer -or (Test-Link $Item) -or -not $Record.Contains($HashKey)) { return $false }
    return (Get-FileHash -LiteralPath $Item.FullName -Algorithm SHA256).Hash -eq $Record[$HashKey]
}

function Save-CommandRecord([string]$Path, $Record) {
    [void][IO.Directory]::CreateDirectory((Split-Path -Path $Path -Parent))
    [IO.File]::WriteAllText($Path, ($Record | ConvertTo-Json), [Text.UTF8Encoding]::new($false))
}

function Test-ExpectedLink($Item, [string]$Target) {
    if ($null -eq $Item -or -not (Test-Link $Item)) { return $false }
    $actual = [string]$Item.Target
    if (-not [IO.Path]::IsPathFullyQualified($actual)) { return $false }
    $comparison = if ($IsWindows) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
    return [string]::Equals([IO.Path]::GetFullPath($actual).TrimEnd([IO.Path]::DirectorySeparatorChar),
        [IO.Path]::GetFullPath($Target).TrimEnd([IO.Path]::DirectorySeparatorChar), $comparison)
}

function Write-UnixPathInstructions([string]$Bin) {
    $shellPath = ConvertTo-UnixShellLiteral $Bin
    $powerShellPath = $Bin.Replace("'", "''")
    Write-Host "The command directory '$Bin' is not on this process's PATH. Add it to your shell configuration:"
    Write-Host ('  Bash/Zsh: export PATH="$PATH":' + $shellPath)
    Write-Host ("  Fish: fish_add_path -a $shellPath")
    Write-Host ('  PowerShell: $env:PATH += ' + "':$powerShellPath'")
    Write-Host "For another shell, add this directory to its PATH using that shell's documentation."
}

function Write-Step([string]$Message) {
    Write-Host "  $Message"
}

# Earlier installs ran Clerk's PowerShell script through these Windows shims. Their exact text identifies them
# as the installer's own files, so an upgrade or Clear can remove them.
function Get-LegacyClerkShims([string]$Checkout) {
    $clerk = Join-Path $Checkout 'tools\clerk\clerk.ps1'
    return [ordered]@{
        'clerk.cmd' = (@('@echo off', 'rem AgentKit command shim v2', "pwsh -NoLogo -NoProfile -File `"$clerk`" %*", 'exit /b %errorlevel%') -join "`r`n") + "`r`n"
        'clerk.ps1' = (@('# AgentKit command shim v2', "& '$($clerk.Replace("'", "''"))' @args", 'exit $LASTEXITCODE') -join "`r`n") + "`r`n"
    }
}

# Builds a tool as one file for this platform, so a copy in the shared command folder runs on its own
# with the installed .NET runtime. A .NET tool package is avoided because a rebuild keeps its version,
# and a same-version tool install can reuse a stale cached package.
function Publish-Tool($Tool) {
    $runtime = [System.Runtime.InteropServices.RuntimeInformation]::RuntimeIdentifier
    $output = & dotnet publish $Tool.Project --configuration Release --runtime $runtime --self-contained false `
        -p:PublishSingleFile=true --output $Tool.Output --nologo 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "Building $($Tool.Title) failed with exit code $LASTEXITCODE. No links were created.`n$($output -join "`n")"
    }
}

$checkoutRoot = Split-Path -Path $PSScriptRoot -Parent
$contentPath = if (-not $Clear) { (Resolve-Path -LiteralPath $ContentRoot -ErrorAction Stop).ProviderPath }
$homePath = (Resolve-Path -LiteralPath $HomeRoot -ErrorAction Stop).ProviderPath
if (-not (Test-Path -LiteralPath $homePath -PathType Container)) {
    throw "HomeRoot must be an existing directory: '$homePath'."
}

# Tools come from the checkout that runs the installer, even when ContentRoot is a separate composition without tools.
$executableSuffix = if ($IsWindows) { '.exe' } else { '' }
$tools = foreach ($tool in @(@{ Name = 'ranger'; Title = 'Ranger' }, @{ Name = 'clerk'; Title = 'Clerk' })) {
    $toolRoot = Join-Path $checkoutRoot "tools/$($tool.Name)"
    $output = Join-Path $toolRoot 'bin/publish'
    [pscustomobject]@{
        Name = $tool.Name
        Title = $tool.Title
        Project = Join-Path $toolRoot "$($tool.Title).csproj"
        Output = $output
        Built = Join-Path $output "$($tool.Title)$executableSuffix"
        HashKey = "$($tool.Name)Sha256"
        Command = $null
        OldLink = $null
    }
}
$isUnix = $IsMacOS -or $IsLinux
$currentHomePath = (Resolve-Path -LiteralPath $HOME -ErrorAction Stop).ProviderPath
$pathComparison = if ($IsWindows) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
$homePathForComparison = $homePath.TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
$currentHomeForComparison = $currentHomePath.TrimEnd([IO.Path]::DirectorySeparatorChar, [IO.Path]::AltDirectorySeparatorChar)
$isCurrentHome = [string]::Equals($homePathForComparison, $currentHomeForComparison, $pathComparison)
$installTools = ($IsWindows -or $isUnix) -and $isCurrentHome
$legacyToolFolders = @((Join-Path $checkoutRoot 'tools\clerk'), (Join-Path $checkoutRoot 'tools\ranger\bin\publish'))
$commandBin = $null
$recordPath = $null
$record = $null
$legacyShims = [ordered]@{}
$unixProfileFiles = @()
if ($isCurrentHome -and -not ($IsWindows -or $isUnix) -and -not $Clear) {
    throw 'Tool setup is supported on Windows, macOS and Linux only.'
}
if ($installTools) {
    $localRoot = Join-Path $homePath '.local'
    $commandBin = Join-Path $localRoot 'bin'
    $recordDir = Join-Path $localRoot 'share/agentkit'
    foreach ($directory in @($localRoot, $commandBin, (Join-Path $localRoot 'share'), $recordDir)) {
        Assert-RealDirectoryIfPresent $directory
    }
    $recordPath = Join-Path $recordDir 'command-install.json'
    foreach ($tool in $tools) {
        $tool.Command = Join-Path $commandBin "$($tool.Name)$executableSuffix"
    }
}
if ($installTools -and $isUnix) {
    [void](ConvertTo-UnixShellLiteral $commandBin)
    if ($Clear) {
        $profileDirectory = Split-Path -Path $PROFILE.CurrentUserAllHosts -Parent
        foreach ($directory in @($profileDirectory, (Split-Path -Path $profileDirectory -Parent))) {
            Assert-RealDirectoryIfPresent $directory
        }
        $unixProfileFiles = @((Get-UnixClearProfileFiles $homePath) + $PROFILE.CurrentUserAllHosts | Select-Object -Unique)
        foreach ($profileFile in $unixProfileFiles) {
            $profileContent = Get-ProfileContent $profileFile
            [void](Get-UnixPathBlockSpan $profileContent)
        }
    }
}
if ($installTools) {
    $record = Get-CommandRecord $recordPath
    if ($record -and -not $Clear) {
        $comparison = if ($IsWindows) { [StringComparison]::OrdinalIgnoreCase } else { [StringComparison]::Ordinal }
        if (-not [string]::Equals($record.checkout, $checkoutRoot, $comparison)) {
            throw "Commands are recorded for another checkout '$($record.checkout)'. Clear that installation first."
        }
    }
    $recordCheckout = if ($record) { $record.checkout } else { $checkoutRoot }
    if ($isUnix) {
        foreach ($tool in $tools) {
            $tool.OldLink = Join-Path $recordCheckout "tools/$($tool.Name)/$($tool.Name)"
        }
    } else {
        $legacyShims = Get-LegacyClerkShims $recordCheckout
    }
    if (-not $Clear -or $record) {
        foreach ($tool in $tools) {
            $item = Get-ExistingItem $tool.Command
            if ($null -ne $item -and -not (Test-OwnedTool $item $record $tool.HashKey $tool.OldLink)) {
                throw "Command location '$($tool.Command)' is occupied by an unowned entry. No links were changed."
            }
        }
        foreach ($name in $legacyShims.Keys) {
            $path = Join-Path $commandBin $name
            $item = Get-ExistingItem $path
            if ($null -ne $item -and (-not $record -or $item.PSIsContainer -or (Test-Link $item) -or
                [IO.File]::ReadAllText($path) -cne $legacyShims[$name])) {
                throw "Command location '$path' is occupied by an unowned entry. No links were changed."
            }
        }
    }
}
if (-not $installTools) {
    Write-Verbose 'Tools are not built and the user environment is left unchanged because HomeRoot is not the current user''s home.'
} elseif (-not $Clear) {
    foreach ($tool in $tools) {
        if (-not (Test-Path -LiteralPath $tool.Project -PathType Leaf)) {
            throw "$($tool.Title) project not found at '$($tool.Project)'. No links were created."
        }
    }
    $sdks = if (Get-Command dotnet -CommandType Application -ErrorAction SilentlyContinue) { @(& dotnet --list-sdks) } else { @() }
    if (-not ($sdks | Where-Object { [version](($_ -split ' ')[0] -replace '-.*$', '') -ge [version]'10.0' })) {
        throw 'The .NET 10 SDK or later is required to build the tools, but none was found. No links were created.'
    }
}
$aliasPath = Join-Path $homePath 'agentkit'
$mappings = @(
    @{ Location = 'agentkit'; Artifact = ''; Directory = $true },
    @{ Location = '.copilot\agents'; Artifact = 'agents'; Directory = $true },
    @{ Location = '.claude\agents'; Artifact = 'agents'; Directory = $true },
    @{ Location = '.copilot\skills'; Artifact = 'skills'; Directory = $true },
    @{ Location = '.claude\skills'; Artifact = 'skills'; Directory = $true },
    @{ Location = '.copilot\copilot-instructions.md'; Artifact = 'instructions\GLOBAL.md'; Directory = $false },
    @{ Location = '.copilot\OPINIONS.md'; Artifact = 'instructions\OPINIONS.md'; Directory = $false },
    @{ Location = '.copilot\VOICE.md'; Artifact = 'instructions\VOICE.md'; Directory = $false },
    @{ Location = '.claude\CLAUDE.md'; Artifact = 'instructions\GLOBAL.md'; Directory = $false },
    @{ Location = '.claude\OPINIONS.md'; Artifact = 'instructions\OPINIONS.md'; Directory = $false },
    @{ Location = '.claude\VOICE.md'; Artifact = 'instructions\VOICE.md'; Directory = $false }
)

$replaced = @{}
foreach ($mapping in $mappings) {
    if (-not $Clear) {
        $required = if ($mapping.Artifact) { Join-Path $contentPath $mapping.Artifact } else { $contentPath }
        $type = if ($mapping.Directory) { 'Container' } else { 'Leaf' }
        if (-not (Test-Path -LiteralPath $required -PathType $type)) {
            throw "Required AgentKit file or directory not found: '$required'. No links were created."
        }
    }
    $location = Join-Path $homePath $mapping.Location
    $parent = Get-ExistingItem -Path (Split-Path -Path $location -Parent)
    if ($null -ne $parent -and (-not $parent.PSIsContainer -or (Test-Link $parent))) {
        throw "Link location '$location' has a linked or non-directory parent. No links were created."
    }

    $existing = Get-ExistingItem -Path $location
    if ($null -ne $existing) {
        if ($Clear -and -not (Test-Link $existing)) {
            Write-Verbose "Preserving real file or directory at '$location'."
            continue
        }
        if (-not $Force -and -not $Clear) {
            throw "Link location '$location' is already occupied. No links were created; move it manually or use -Force to replace existing links."
        }
        if (-not (Test-Link $existing)) {
            throw "Link location '$location' is a real file or directory. -Force replaces only links, so no links were created; move it manually."
        }
        $replaced[$mapping.Location] = [string]$existing.Target
    }
}

if ($Clear) {
    Write-Host "Removing AgentKit from '$homePath'"
    $removed = 0
    $locations = @($mappings.Location)
    [array]::Reverse($locations)
    foreach ($relative in $locations) {
        if (-not $replaced.Contains($relative)) { continue }
        $location = Join-Path $homePath $relative
        if (-not $PSCmdlet.ShouldProcess($location, 'Remove existing link; preserve its target')) {
            if ($WhatIfPreference) { continue }
            throw "Link removal declined at '$location'. The script stopped; earlier removals remain."
        }
        Remove-ExistingLink $location
        Write-Step "Removed link $relative"
        $removed++
    }

    $pathRemoved = @()
    $unixBlocksRemoved = 0
    $commandsRemoved = 0
    if ($installTools -and $record) {
        foreach ($name in $legacyShims.Keys) {
            $path = Join-Path $commandBin $name
            if ($null -eq (Get-ExistingItem $path)) { continue }
            if (-not $PSCmdlet.ShouldProcess($path, 'Remove earlier AgentKit command shim')) {
                if ($WhatIfPreference) { continue }
                throw "Removing command shim '$path' was declined. Earlier removals remain."
            }
            [IO.File]::Delete($path)
            Write-Step "Removed command shim '$path'"
            $commandsRemoved++
        }
        foreach ($tool in $tools) {
            $item = Get-ExistingItem $tool.Command
            if ($null -eq $item) { continue }
            if ($PSCmdlet.ShouldProcess($tool.Command, "Remove the installed $($tool.Title)")) {
                if (Test-Link $item) { Remove-ExistingLink $tool.Command } else { [IO.File]::Delete($tool.Command) }
                Write-Step "Removed '$($tool.Command)'"
                $commandsRemoved++
            } elseif (-not $WhatIfPreference) {
                throw "Removing '$($tool.Command)' was declined. Earlier removals remain."
            }
        }
    }
    if ($installTools -and $IsWindows) {
        $entries = Get-UserPathEntries
        $pathsToRemove = @()

        # ~/.local/bin is shared with other tools, so it leaves PATH only if this installer added it and nothing else uses it.
        $ownNames = @($legacyShims.Keys) + @($tools | ForEach-Object { Split-Path -Path $_.Command -Leaf })
        $others = @(Get-ChildItem -LiteralPath $commandBin -Force -ErrorAction SilentlyContinue | Where-Object { $_.Name -notin $ownNames })
        if ($record -and $record.pathAdded -and $others.Count -eq 0) {
            $pathsToRemove += $commandBin
        } elseif ($record -and $record.pathAdded) {
            Write-Step "Kept '$commandBin' on the user PATH because other commands still use it"
        }
        $kept = @($entries | Where-Object { -not (Test-AnyPathEntry $_ $pathsToRemove) })
        $pathRemoved = @($entries | Where-Object { Test-AnyPathEntry $_ $pathsToRemove })
        if ($pathRemoved.Count -and $PSCmdlet.ShouldProcess('user PATH', "Remove $(($pathRemoved | ForEach-Object { "'$_'" }) -join ', ')")) {
            Set-UserPathEntries $kept
            foreach ($entry in $pathRemoved) { Write-Step "Removed '$entry' from the user PATH" }
        } elseif ($pathRemoved.Count -and -not $WhatIfPreference) {
            throw 'Removing the AgentKit tools from the user PATH was declined. The links were removed.'
        }
        if (@($entries | Where-Object { Test-AnyPathEntry $_ $legacyToolFolders }).Count) {
            Write-Warning 'Legacy checkout directories remain on the user PATH because their ownership cannot be verified. Review them manually.'
        }
    } elseif ($installTools -and $isUnix) {
        foreach ($profileFile in $unixProfileFiles) {
            $profileContent = Get-ProfileContent $profileFile
            $span = Get-UnixPathBlockSpan $profileContent
            if ($null -eq $span) { continue }
            if (-not $PSCmdlet.ShouldProcess($profileFile, 'Remove the installer-owned PATH block')) {
                if ($WhatIfPreference) { continue }
                throw "Removing the tool PATH block from '$profileFile' was declined. The links were removed."
            }
            [IO.File]::WriteAllText($profileFile, (Remove-UnixPathBlock $profileContent $span), [Text.UTF8Encoding]::new($false))
            Write-Step "Removed the installer-owned PATH block from '$profileFile'"
            $unixBlocksRemoved++
        }
    }
    if ($installTools -and $record) {
        if ($PSCmdlet.ShouldProcess($recordPath, 'Remove AgentKit command installation record')) {
            [IO.File]::Delete($recordPath)
        } elseif (-not $WhatIfPreference) {
            throw "Removing command installation record '$recordPath' was declined. Earlier removals remain."
        }
    }

    if (-not $WhatIfPreference) {
        if ($IsWindows) {
            Write-Host "Done: removed $removed profile links, $commandsRemoved command entries, and $($pathRemoved.Count) user PATH entries."
        } else {
            Write-Host "Done: removed $removed profile links, $commandsRemoved command entries, and $unixBlocksRemoved legacy PATH blocks."
        }
        if ($installTools) {
            Write-Host "The build output stays under each tool's bin\publish folder; Ranger's state and slots are unchanged."
        }
    }
    return
}

Write-Host "Installing AgentKit from '$contentPath' into '$homePath'"
if ($installTools) {
    foreach ($tool in $tools) {
        if ($PSCmdlet.ShouldProcess($tool.Output, "Build $($tool.Title) from '$($tool.Project)'")) {
            Write-Step "Building $($tool.Title)..."
            Publish-Tool $tool
            Write-Step "Built $($tool.Title) into '$($tool.Output)'"
        } elseif (-not $WhatIfPreference) {
            throw "Building $($tool.Title) was declined. No links were created."
        }
    }
}

$created = 0
$replacedCount = 0
Push-Location -LiteralPath $homePath
try {
    foreach ($mapping in $mappings) {
        $pointsTo = if ($mapping.Artifact) { Join-Path $aliasPath $mapping.Artifact } else { $contentPath }
        $location = Join-Path $homePath $mapping.Location
        $isReplacement = $replaced.Contains($mapping.Location)
        $action = if ($isReplacement) {
            "Replace the link to '$($replaced[$mapping.Location])' with a link that points to '$pointsTo'"
        } else {
            "Create link that points to '$pointsTo'"
        }
        if (-not $PSCmdlet.ShouldProcess($location, $action)) {
            if ($WhatIfPreference) { continue }
            throw "Link creation declined at '$location'. The script stopped; earlier links remain."
        }
        if ($isReplacement) {
            Remove-ExistingLink $location
        }
        $parent = Split-Path -Path $mapping.Location -Parent
        if ($parent -and -not (Test-Path -LiteralPath $parent -PathType Container)) {
            New-Item -ItemType Directory -Path $parent -Confirm:$false | Out-Null
        }
        New-Item -ItemType SymbolicLink -Path $mapping.Location -Target $pointsTo -Confirm:$false | Out-Null
        if ($isReplacement) {
            Write-Step "Replaced link $($mapping.Location) -> $pointsTo"
            $replacedCount++
        } else {
            Write-Step "Linked $($mapping.Location) -> $pointsTo"
            $created++
        }
    }
} finally {
    Pop-Location
}

$pathAdded = $false
if ($installTools) {
    $entries = if ($IsWindows) { @(Get-UserPathEntries) } else { @() }
    $needsPath = $IsWindows -and -not @($entries | Where-Object { Test-SamePathEntry $_ $commandBin }).Count
    $ownedPath = if ($record) { $record.pathAdded } else { $false }
    $newRecord = [ordered]@{ schemaVersion = 1; checkout = $checkoutRoot; pathAdded = $ownedPath }
    foreach ($tool in $tools) {
        if ($record -and $record.Contains($tool.HashKey)) {
            $newRecord[$tool.HashKey] = $record[$tool.HashKey]
        }
    }
    if (-not $record -or $record.pathAdded -ne $ownedPath) {
        if ($PSCmdlet.ShouldProcess($recordPath, 'Record AgentKit command ownership')) {
            Save-CommandRecord $recordPath $newRecord
        } elseif (-not $WhatIfPreference) {
            throw 'Recording command ownership was declined. The profile links remain.'
        }
    }

    # Earlier installs ran Clerk through shims; they are replaced by the copied clerk.
    foreach ($name in $legacyShims.Keys) {
        $path = Join-Path $commandBin $name
        if ($null -eq (Get-ExistingItem $path)) { continue }
        if ($PSCmdlet.ShouldProcess($path, 'Remove earlier AgentKit command shim')) {
            [IO.File]::Delete($path)
            Write-Step "Removed earlier command shim '$path'"
        } elseif (-not $WhatIfPreference) {
            throw "Removing command shim '$path' was declined. Earlier changes remain."
        }
    }

    foreach ($tool in $tools) {
        # Replace an installed copy only after checking again that the file there is still the installer's own.
        $item = Get-ExistingItem $tool.Command
        if ($null -ne $item -and -not (Test-OwnedTool $item $record $tool.HashKey $tool.OldLink)) {
            throw "Command location '$($tool.Command)' changed after preflight. It was not replaced."
        }
        if (-not $PSCmdlet.ShouldProcess($tool.Command, "Copy $($tool.Title) from '$($tool.Built)'")) {
            if ($WhatIfPreference) { continue }
            throw "Installing $($tool.Title) as '$($tool.Command)' was declined. Earlier changes remain."
        }

        [void][IO.Directory]::CreateDirectory($commandBin)
        if ($null -ne $item -and (Test-Link $item)) {
            Remove-ExistingLink $tool.Command
        }
        try {
            Copy-Item -LiteralPath $tool.Built -Destination $tool.Command -Force
        } catch {
            throw "Copying $($tool.Title) to '$($tool.Command)' failed; a running $($tool.Name) keeps its file locked. $($_.Exception.Message)"
        }

        $newRecord[$tool.HashKey] = (Get-FileHash -LiteralPath $tool.Command -Algorithm SHA256).Hash
        try {
            Save-CommandRecord $recordPath $newRecord
        } catch {
            throw "$($tool.Title) was copied, but recording its ownership failed. Delete '$($tool.Command)' before retrying: $($_.Exception.Message)"
        }
        Write-Step "Installed $($tool.Title) as '$($tool.Command)'"
    }

    if ($IsWindows) {
        if ($needsPath -and $PSCmdlet.ShouldProcess('user PATH', "Add '$commandBin'")) {
            try {
                Set-UserPathEntries ($entries + $commandBin)
            } catch {
                throw "Updating the user PATH failed and may have partially applied. Inspect '$commandBin' in PATH before retrying: $($_.Exception.Message)"
            }
            $env:PATH = (@($env:PATH) + $commandBin) -join ';'
            $newRecord.pathAdded = $true
            try {
                Save-CommandRecord $recordPath $newRecord
            } catch {
                throw "The user PATH was changed, but recording ownership failed. Remove '$commandBin' from PATH manually if needed: $($_.Exception.Message)"
            }
            $pathAdded = $true
            Write-Step "Added '$commandBin' to the user PATH"
        } elseif ($needsPath -and -not $WhatIfPreference) {
            throw 'Adding the command directory to the user PATH was declined. Earlier changes remain.'
        }
    }
}

if (-not $WhatIfPreference) {
    $installed = if ($installTools) { ", installed Ranger and Clerk in '$commandBin'" } else { '' }
    Write-Host "Done: $created new and $replacedCount replaced profile links$installed."
    if ($pathAdded) {
        Write-Host 'Terminals and apps that were already running keep their old PATH; restart them to use the commands.'
    } elseif ($installTools -and $isUnix -and @($env:PATH -split ':') -cnotcontains $commandBin) {
        Write-UnixPathInstructions $commandBin
    }
}
