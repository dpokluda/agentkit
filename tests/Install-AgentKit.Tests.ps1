#Requires -Version 7.0
[CmdletBinding()]
param()

Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

if ($IsWindows) {
    Write-Host 'SKIP Unix installer tests: this suite exercises Bash/Zsh setup.'
    exit 0
}

$repoRoot = Split-Path -Path $PSScriptRoot -Parent
$testRoot = Join-Path ([IO.Path]::GetTempPath()) "AgentKit Installer Tests-$([guid]::NewGuid().ToString('N'))"
$checkout = Join-Path $testRoot 'checkout'
$homeRoot = Join-Path $testRoot 'user home'
$fakeBin = Join-Path $testRoot 'fake bin'
$installer = Join-Path $checkout 'scripts/Install-AgentKit.ps1'
$originalEnvironment = @{
    HOME = $env:HOME
    SHELL = $env:SHELL
    ZDOTDIR = $env:ZDOTDIR
    PATH = $env:PATH
    AGENTKIT_PUBLISH_LOG = $env:AGENTKIT_PUBLISH_LOG
    AGENTKIT_DOTNET_ARGS = $env:AGENTKIT_DOTNET_ARGS
    AGENTKIT_PWSH_ARGS = $env:AGENTKIT_PWSH_ARGS
    AGENTKIT_DOTNET_PUBLISH_EXIT = $env:AGENTKIT_DOTNET_PUBLISH_EXIT
    AGENTKIT_RANGER_EXIT = $env:AGENTKIT_RANGER_EXIT
    AGENTKIT_PWSH_EXIT = $env:AGENTKIT_PWSH_EXIT
    AGENTKIT_NO_SDK = $env:AGENTKIT_NO_SDK
}
$pwsh = (Get-Process -Id $PID).Path
$failures = [Collections.Generic.List[string]]::new()
$passed = 0

function Assert([bool]$Condition, [string]$Message) {
    if (-not $Condition) {
        throw $Message
    }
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

function Set-UnixExecutable([string]$Path) {
    $mode = [IO.UnixFileMode]::UserRead -bor [IO.UnixFileMode]::UserWrite -bor [IO.UnixFileMode]::UserExecute
    [IO.File]::SetUnixFileMode($Path, $mode)
}

function Write-UnixScript([string]$Path, [string]$Content) {
    [IO.File]::WriteAllText($Path, $Content.Replace("`r`n", "`n"), [Text.UTF8Encoding]::new($false))
    Set-UnixExecutable $Path
}

function Set-TestEnvironment([string]$HomePath, [string]$Shell) {
    $env:HOME = $HomePath
    $env:SHELL = $Shell
    $env:ZDOTDIR = $null
    $env:PATH = "$fakeBin`:$($originalEnvironment.PATH)"
    $env:AGENTKIT_PUBLISH_LOG = Join-Path $testRoot 'publish.log'
    $env:AGENTKIT_DOTNET_ARGS = Join-Path $testRoot 'dotnet.args'
    $env:AGENTKIT_PWSH_ARGS = Join-Path $testRoot 'pwsh.args'
    $env:AGENTKIT_DOTNET_PUBLISH_EXIT = '0'
    $env:AGENTKIT_RANGER_EXIT = '0'
    $env:AGENTKIT_PWSH_EXIT = '0'
    $env:AGENTKIT_NO_SDK = '0'
}

function Invoke-Installer([string]$HomePath, [string]$Shell, [string[]]$Arguments = @()) {
    Set-TestEnvironment $HomePath $Shell
    $output = & $pwsh -NoLogo -NoProfile -NonInteractive -File $installer -ContentRoot $repoRoot -HomeRoot $HomePath @Arguments 2>&1
    return [pscustomobject]@{ Exit = $LASTEXITCODE; Output = ($output -join "`n") }
}

function Invoke-IsolatedInstaller([string]$HomePath, [string]$Shell, [string[]]$Arguments = @()) {
    $env:HOME = $originalEnvironment.HOME
    $env:SHELL = $Shell
    $env:ZDOTDIR = $null
    $env:PATH = "$fakeBin`:$($originalEnvironment.PATH)"
    $env:AGENTKIT_PUBLISH_LOG = Join-Path $testRoot 'publish.log'
    $output = & $pwsh -NoLogo -NoProfile -NonInteractive -File $installer -ContentRoot $repoRoot -HomeRoot $HomePath @Arguments 2>&1
    return [pscustomobject]@{ Exit = $LASTEXITCODE; Output = ($output -join "`n") }
}

function Invoke-FreshShell([string]$Shell, [string]$Mode) {
    $command = 'command -v ranger && command -v clerk'
    $output = & $Shell $Mode '-c' $command 2>&1
    return [pscustomobject]@{ Exit = $LASTEXITCODE; Output = ($output -join "`n") }
}

function Get-InstallerBlock([string]$Path) {
    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        return ''
    }
    return [IO.File]::ReadAllText($Path)
}

function New-Fixture {
    [void][IO.Directory]::CreateDirectory((Join-Path $checkout 'scripts'))
    [void][IO.Directory]::CreateDirectory((Join-Path $checkout 'tools'))
    [void][IO.Directory]::CreateDirectory($homeRoot)
    [void][IO.Directory]::CreateDirectory($fakeBin)

    Copy-Item -LiteralPath (Join-Path $repoRoot 'scripts/Install-AgentKit.ps1') -Destination (Join-Path $checkout 'scripts/Install-AgentKit.ps1')
    Copy-Item -LiteralPath (Join-Path $repoRoot 'tools/clerk') -Destination (Join-Path $checkout 'tools/clerk') -Recurse
    Copy-Item -LiteralPath (Join-Path $repoRoot 'tools/ranger') -Destination (Join-Path $checkout 'tools/ranger') -Recurse

    Write-UnixScript (Join-Path $fakeBin 'dotnet') @'
#!/bin/sh
if [ "$1" = "--list-sdks" ]; then
    if [ "${AGENTKIT_NO_SDK:-0}" = "1" ]; then
        exit 0
    fi
    printf '10.0.100 [fixture]\n'
    exit 0
fi
if [ "$1" = "publish" ]; then
    output=
    while [ "$#" -gt 0 ]; do
        if [ "$1" = "--output" ]; then
            shift
            output=$1
        fi
        shift
    done
    mkdir -p "$output"
    : > "$output/Ranger.dll"
    printf '%s\n' "$output" >> "$AGENTKIT_PUBLISH_LOG"
    exit "${AGENTKIT_DOTNET_PUBLISH_EXIT:-0}"
fi
printf '%s\n' "$@" >> "$AGENTKIT_DOTNET_ARGS"
exit "${AGENTKIT_RANGER_EXIT:-0}"
'@
    Write-UnixScript (Join-Path $fakeBin 'pwsh') @'
#!/bin/sh
printf '%s\n' "$@" >> "$AGENTKIT_PWSH_ARGS"
exit "${AGENTKIT_PWSH_EXIT:-0}"
'@
}

function Restore-TestEnvironment {
    foreach ($name in $originalEnvironment.Keys) {
        $value = $originalEnvironment[$name]
        if ($null -eq $value) {
            [Environment]::SetEnvironmentVariable($name, $null, 'Process')
        } else {
            [Environment]::SetEnvironmentVariable($name, $value, 'Process')
        }
    }
}

function Remove-TestRoot([string]$Path) {
    $resolvedRoot = [IO.Path]::GetFullPath($Path)
    $tempRoot = [IO.Path]::GetFullPath([IO.Path]::GetTempPath())
    if (-not $resolvedRoot.StartsWith($tempRoot, [StringComparison]::Ordinal)) {
        throw "Refusing to remove a fixture outside the temp directory: '$resolvedRoot'."
    }
    if (Test-Path -LiteralPath $resolvedRoot) {
        Remove-Item -LiteralPath $resolvedRoot -Recurse -Force
    }
}

[void][IO.Directory]::CreateDirectory($testRoot)
try {
    New-Fixture

    $availableShells = @()
    foreach ($name in @('bash', 'zsh')) {
        $command = Get-Command $name -CommandType Application -ErrorAction SilentlyContinue
        if ($command) {
            $availableShells += [pscustomobject]@{ Name = $name; Path = $command.Source }
        }
    }
    if (-not $availableShells.Count) {
        Write-Host 'SKIP Unix installer tests: neither Bash nor Zsh is installed.'
        exit 0
    }

    foreach ($shell in $availableShells) {
        $shellHome = Join-Path $testRoot "home-$($shell.Name)"
        [void][IO.Directory]::CreateDirectory($shellHome)
        $configFile = if ($shell.Name -eq 'zsh') {
            Join-Path $shellHome '.zshrc'
        } else {
            Join-Path $shellHome '.bashrc'
        }

        Test-Case "Install exposes both commands in fresh $($shell.Name) shells" {
            $first = Invoke-Installer $shellHome $shell.Path
            Assert ($first.Exit -eq 0) "Install failed: $($first.Output)"
            Assert ((Test-Path -LiteralPath (Join-Path $checkout 'tools/ranger/bin/publish/Ranger.dll'))) 'Ranger was not published.'
            $profile = Get-InstallerBlock $configFile
            Assert ($profile -match 'AgentKit managed PATH') `
                "The $($shell.Name) startup file has no installer-owned block. Output: $($first.Output) Profile: $profile"
            if ($shell.Name -eq 'bash') {
                Assert ((Get-InstallerBlock (Join-Path $shellHome '.profile')).Contains('AgentKit managed PATH')) `
                    'Bash login startup file has no installer-owned block.'
            }

            foreach ($mode in @('-i', '-li')) {
                $fresh = Invoke-FreshShell $shell.Path $mode
                Assert ($fresh.Exit -eq 0) "Fresh $($shell.Name) shell failed in mode $mode`: $($fresh.Output)"
                Assert ($fresh.Output.Contains((Join-Path $checkout 'tools/ranger/ranger'))) 'The ranger command did not resolve to the checkout launcher.'
                Assert ($fresh.Output.Contains((Join-Path $checkout 'tools/clerk/clerk'))) 'The clerk command did not resolve to the checkout launcher.'
            }
        }

        Test-Case "Repeated $($shell.Name) install is idempotent and clear preserves unrelated content" {
            $profileBefore = Get-InstallerBlock $configFile
            $repeat = Invoke-Installer $shellHome $shell.Path @('-Force')
            Assert ($repeat.Exit -eq 0) "Repeated install failed: $($repeat.Output)"
            $profileAfter = Get-InstallerBlock $configFile
            $markerCount = ([regex]::Matches($profileAfter, 'AgentKit managed PATH')).Count
            Assert ($markerCount -eq 2) "Repeated install created $markerCount marker lines."
            Assert ($profileAfter -ceq $profileBefore) `
                "Repeated install changed the shell startup block. Before: $($profileBefore | ConvertTo-Json -Compress) After: $($profileAfter | ConvertTo-Json -Compress)"

            [IO.File]::AppendAllText($configFile, "`n# User-owned setting`nexport USER_SETUP=preserved`nexport PATH=`"`$PATH:/user/custom`"`n")
            $beforeClear = [IO.File]::ReadAllText($configFile)
            $cleared = Invoke-Installer $shellHome $shell.Path @('-Clear')
            Assert ($cleared.Exit -eq 0) "Clear failed: $($cleared.Output)"
            $afterClear = [IO.File]::ReadAllText($configFile)
            Assert (-not $afterClear.Contains('AgentKit managed PATH')) 'Clear left the installer-owned block behind.'
            Assert ($afterClear.Contains('# User-owned setting') -and $afterClear.Contains('USER_SETUP=preserved')) 'Clear removed unrelated shell content.'
            Assert ($afterClear.Contains('/user/custom')) 'Clear removed an unrelated PATH entry.'
            Assert ((Test-Path -LiteralPath (Join-Path $checkout 'tools/ranger/bin/publish/Ranger.dll'))) 'Clear removed Ranger publish output.'
            Assert ($beforeClear.Contains('export USER_SETUP=preserved')) 'Test fixture did not contain user-owned content.'
        }
    }

    $bash = $availableShells | Where-Object Name -eq 'bash' | Select-Object -First 1
    if ($bash) {
        Test-Case 'Bash install respects an existing login startup file' {
            $bashHome = Join-Path $testRoot 'home-bash-login-precedence'
            [void][IO.Directory]::CreateDirectory($bashHome)
            [IO.File]::WriteAllText((Join-Path $bashHome '.bash_profile'), "# Existing login configuration`n")
            $installed = Invoke-Installer $bashHome $bash.Path
            Assert ($installed.Exit -eq 0) "Install failed: $($installed.Output)"
            Assert ((Get-InstallerBlock (Join-Path $bashHome '.bash_profile')).Contains('AgentKit managed PATH')) `
                'The existing Bash login startup file was not configured.'
            Assert (-not (Test-Path -LiteralPath (Join-Path $bashHome '.profile'))) 'Installer created a lower-priority Bash login file.'
            $fresh = Invoke-FreshShell $bash.Path '-li'
            Assert ($fresh.Exit -eq 0 -and $fresh.Output.Contains((Join-Path $checkout 'tools/clerk/clerk'))) `
                "Bash login shell did not read the selected startup file: $($fresh.Output)"
        }
    }

    Test-Case 'Unix command launchers preserve arguments and child exit status' {
        $shell = $availableShells[0]
        $launcherHome = Join-Path $testRoot 'home-launcher'
        [void][IO.Directory]::CreateDirectory($launcherHome)
        $installed = Invoke-Installer $launcherHome $shell.Path
        Assert ($installed.Exit -eq 0) "Install failed: $($installed.Output)"

        Set-TestEnvironment $launcherHome $shell.Path
        & (Join-Path $checkout 'tools/ranger/ranger') 'arg with spaces' 'last'
        Assert ($LASTEXITCODE -eq 0) "Ranger launcher exited $LASTEXITCODE."
        $rangerArgs = [IO.File]::ReadAllText($env:AGENTKIT_DOTNET_ARGS)
        Assert ($rangerArgs.Contains('arg with spaces') -and $rangerArgs.Contains('last')) 'Ranger launcher changed argument boundaries.'

        & (Join-Path $checkout 'tools/clerk/clerk') 'show' '-Path' 'a path with spaces'
        Assert ($LASTEXITCODE -eq 0) "Clerk launcher exited $LASTEXITCODE."
        $clerkArgs = [IO.File]::ReadAllText($env:AGENTKIT_PWSH_ARGS)
        Assert ($clerkArgs.Contains('clerk.ps1') -and $clerkArgs.Contains('a path with spaces')) 'Clerk launcher changed its script path or arguments.'
    }

    Test-Case 'Unsupported shell and missing .NET SDK fail without shell configuration changes' {
        $unsupportedHome = Join-Path $testRoot 'home-unsupported'
        [void][IO.Directory]::CreateDirectory($unsupportedHome)
        $unsupported = Invoke-Installer $unsupportedHome '/bin/fish'
        Assert ($unsupported.Exit -ne 0 -and $unsupported.Output -match 'unsupported|Bash|Zsh') `
            "Unsupported shell was not rejected: $($unsupported.Output)"
        Assert (-not (Test-Path -LiteralPath (Join-Path $unsupportedHome '.bashrc'))) 'Unsupported shell changed shell configuration.'

        $missingHome = Join-Path $testRoot 'home-missing-sdk'
        [void][IO.Directory]::CreateDirectory($missingHome)
        Set-TestEnvironment $missingHome $availableShells[0].Path
        $env:AGENTKIT_NO_SDK = '1'
        $missing = & $pwsh -NoLogo -NoProfile -NonInteractive -File $installer -ContentRoot $repoRoot -HomeRoot $missingHome 2>&1
        Assert ($LASTEXITCODE -ne 0 -and ($missing -join "`n") -match '\.NET 10|SDK') 'Missing SDK was not reported.'
        Assert (-not (Test-Path -LiteralPath (Join-Path $missingHome '.bashrc'))) 'Missing SDK changed shell configuration.'
        Assert (-not (Test-Path -LiteralPath (Join-Path $missingHome 'agentkit'))) 'Missing SDK created profile links.'
    }

    Test-Case 'WhatIf and isolated HomeRoot do not build tools or change the real user environment' {
        $shell = $availableShells[0]
        $previewHome = Join-Path $testRoot 'home-preview'
        [void][IO.Directory]::CreateDirectory($previewHome)
        Set-TestEnvironment $previewHome $shell.Path
        if (Test-Path -LiteralPath $env:AGENTKIT_PUBLISH_LOG) {
            [IO.File]::Delete($env:AGENTKIT_PUBLISH_LOG)
        }
        $preview = Invoke-Installer $previewHome $shell.Path @('-WhatIf')
        Assert ($preview.Exit -eq 0) "WhatIf failed: $($preview.Output)"
        Assert (-not (Test-Path -LiteralPath (Join-Path $previewHome '.bashrc'))) 'WhatIf created a shell startup file.'
        Assert (-not (Test-Path -LiteralPath (Join-Path $previewHome 'agentkit'))) 'WhatIf created profile links.'
        Assert (-not (Test-Path -LiteralPath $env:AGENTKIT_PUBLISH_LOG)) 'WhatIf ran the build command.'

        $isolatedHome = Join-Path $testRoot 'home-isolated'
        [void][IO.Directory]::CreateDirectory($isolatedHome)
        if (Test-Path -LiteralPath $env:AGENTKIT_PUBLISH_LOG) {
            [IO.File]::Delete($env:AGENTKIT_PUBLISH_LOG)
        }
        $installed = Invoke-IsolatedInstaller $isolatedHome $shell.Path
        Assert ($installed.Exit -eq 0) "Isolated install failed: $($installed.Output)"
        Assert (-not (Test-Path -LiteralPath $env:AGENTKIT_PUBLISH_LOG)) 'Isolated install built tools.'
        Assert (-not (Test-Path -LiteralPath (Join-Path $isolatedHome '.bashrc'))) 'Isolated install changed shell PATH configuration.'
        $cleared = Invoke-IsolatedInstaller $isolatedHome $shell.Path @('-Clear')
        Assert ($cleared.Exit -eq 0) "Isolated clear failed: $($cleared.Output)"
        Assert (-not (Test-Path -LiteralPath $env:AGENTKIT_PUBLISH_LOG)) 'Isolated clear changed tool setup.'
        Assert ($env:HOME -ceq $originalEnvironment.HOME) 'The test changed the actual HOME environment variable.'
    }

    Test-Case 'Malformed installer markers are refused before links or profile writes' {
        $shell = $availableShells[0]
        $malformedHome = Join-Path $testRoot 'home-malformed'
        [void][IO.Directory]::CreateDirectory($malformedHome)
        [IO.File]::WriteAllText((Join-Path $malformedHome '.bashrc'), "# >>> AgentKit managed PATH v1 >>>`nexport PATH=/unexpected")
        $result = Invoke-Installer $malformedHome $shell.Path
        Assert ($result.Exit -ne 0 -and $result.Output -match 'incomplete|ambiguous|marker') `
            "Malformed block was not refused: $($result.Output)"
        Assert (-not (Test-Path -LiteralPath (Join-Path $malformedHome 'agentkit'))) 'Malformed block created profile links.'
    }

    Write-Host "Result: $passed passed; $($failures.Count) failed."
    if ($failures.Count) {
        $failures | ForEach-Object { Write-Error $_ }
        exit 1
    }
} finally {
    Restore-TestEnvironment
    Remove-TestRoot $testRoot
}
