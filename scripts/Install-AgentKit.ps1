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

When HomeRoot is the current user's home on Windows, the installer also sets up the tools in
this checkout, so agents can run them by name. It publishes Ranger to tools\ranger\bin\publish
with the .NET 10 SDK, then adds that folder and tools\clerk to the user PATH. Both tools run from
the checkout. Clear removes both PATH entries and leaves the published Ranger in place. An isolated
HomeRoot never builds tools or changes PATH.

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

function Write-Step([string]$Message) {
    Write-Host "  $Message"
}

# Publishes into a fixed, Git-ignored folder rather than installing a .NET tool, because a rebuilt Ranger keeps
# its version and a same-version tool install can reuse a stale cached package.
function Publish-Ranger([string]$Project, [string]$Destination) {
    $output = & dotnet publish $Project --configuration Release --output $Destination --nologo 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw "Building Ranger failed with exit code $LASTEXITCODE. A running ranger locks its files. No links were created.`n$($output -join "`n")"
    }
}

$checkoutRoot = Split-Path -Path $PSScriptRoot -Parent
$contentPath = if (-not $Clear) { (Resolve-Path -LiteralPath $ContentRoot -ErrorAction Stop).ProviderPath }
$homePath = (Resolve-Path -LiteralPath $HomeRoot -ErrorAction Stop).ProviderPath
if (-not (Test-Path -LiteralPath $homePath -PathType Container)) {
    throw "HomeRoot must be an existing directory: '$homePath'."
}

# Tools come from the checkout that runs the installer, even when ContentRoot is a separate composition without tools.
$clerkFolder = Join-Path $checkoutRoot 'tools\clerk'
$rangerProject = Join-Path $checkoutRoot 'tools\ranger\Ranger.csproj'
$rangerFolder = Join-Path $checkoutRoot 'tools\ranger\bin\publish'
$toolFolders = @($clerkFolder, $rangerFolder)
$installTools = $IsWindows -and [string]::Equals($homePath.TrimEnd('\'), $HOME.TrimEnd('\'), [StringComparison]::OrdinalIgnoreCase)
if (-not $installTools) {
    Write-Verbose 'Tools are not built and the user PATH is left unchanged because HomeRoot is not the current user''s home.'
} elseif (-not $Clear) {
    if (-not (Test-Path -LiteralPath (Join-Path $clerkFolder 'clerk.ps1') -PathType Leaf)) {
        throw "Clerk not found at '$clerkFolder'. No links were created."
    }
    if (-not (Test-Path -LiteralPath $rangerProject -PathType Leaf)) {
        throw "Ranger project not found at '$rangerProject'. No links were created."
    }
    $sdks = if (Get-Command dotnet -CommandType Application -ErrorAction SilentlyContinue) { @(& dotnet --list-sdks) } else { @() }
    if (-not ($sdks | Where-Object { [version](($_ -split ' ')[0] -replace '-.*$', '') -ge [version]'10.0' })) {
        throw 'The .NET 10 SDK or later is required to build Ranger, but none was found. No links were created.'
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
    if ($installTools) {
        $entries = Get-UserPathEntries
        $kept = @($entries | Where-Object { -not (Test-AnyPathEntry $_ $toolFolders) })
        $pathRemoved = @($entries | Where-Object { Test-AnyPathEntry $_ $toolFolders })
        if ($pathRemoved.Count -and $PSCmdlet.ShouldProcess('user PATH', "Remove $(($pathRemoved | ForEach-Object { "'$_'" }) -join ', ')")) {
            Set-UserPathEntries $kept
            foreach ($entry in $pathRemoved) { Write-Step "Removed '$entry' from the user PATH" }
        } elseif ($pathRemoved.Count -and -not $WhatIfPreference) {
            throw 'Removing the AgentKit tools from the user PATH was declined. The links were removed.'
        }
    }

    if (-not $WhatIfPreference) {
        Write-Host "Done: removed $removed links and $($pathRemoved.Count) user PATH entries."
        if ($installTools -and (Test-Path -LiteralPath $rangerFolder)) {
            Write-Host "The published Ranger stays in '$rangerFolder'; Ranger's state and slots are unchanged."
        }
    }
    return
}

Write-Host "Installing AgentKit from '$contentPath' into '$homePath'"
if ($installTools) {
    if ($PSCmdlet.ShouldProcess($rangerFolder, "Build Ranger from '$rangerProject'")) {
        Write-Step 'Building Ranger...'
        Publish-Ranger $rangerProject $rangerFolder
        Write-Step "Built Ranger into '$rangerFolder'"
    } elseif (-not $WhatIfPreference) {
        throw 'Building Ranger was declined. No links were created.'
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

$pathAdded = @()
if ($installTools) {
    $entries = @(Get-UserPathEntries)
    foreach ($folder in $toolFolders) {
        if ($entries | Where-Object { Test-SamePathEntry $_ $folder }) {
            Write-Step "'$folder' is already on the user PATH"
        } else {
            $pathAdded += $folder
        }
    }
    if ($pathAdded.Count -and $PSCmdlet.ShouldProcess('user PATH', "Add $(($pathAdded | ForEach-Object { "'$_'" }) -join ', ')")) {
        Set-UserPathEntries ($entries + $pathAdded)
        $env:PATH = (@($env:PATH) + $pathAdded) -join ';'
        foreach ($folder in $pathAdded) { Write-Step "Added '$folder' to the user PATH" }
    } elseif ($pathAdded.Count -and -not $WhatIfPreference) {
        throw 'Adding the AgentKit tools to the user PATH was declined. The links remain.'
    }
}

if (-not $WhatIfPreference) {
    $tools = if ($installTools) { ', built Ranger' } else { '' }
    Write-Host "Done: $created new and $replacedCount replaced links$tools, $($pathAdded.Count) user PATH entries added."
    if ($pathAdded.Count) {
        Write-Host 'Terminals and apps that were already running keep their old PATH; restart them to use ranger and clerk.'
    }
}
