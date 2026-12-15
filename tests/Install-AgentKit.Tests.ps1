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
$testRoot = Join-Path ([IO.Path]::GetTempPath()) "AgentKit Installer Test's-$([guid]::NewGuid().ToString('N'))"
$checkout = Join-Path $testRoot 'checkout'
$homeRoot = Join-Path $testRoot 'user home'
$fakeBin = Join-Path $testRoot 'fake bin'
$installer = Join-Path $checkout 'scripts/Install-AgentKit.ps1'
$originalEnvironment = @{
    HOME = $env:HOME
    SHELL = $env:SHELL
    ZDOTDIR = $env:ZDOTDIR
    XDG_CONFIG_HOME = $env:XDG_CONFIG_HOME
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
    $env:XDG_CONFIG_HOME = Join-Path $HomePath '.config'
    $env:PATH = "$fakeBin`:/usr/bin:/bin:/usr/sbin:/sbin"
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
    $env:XDG_CONFIG_HOME = $originalEnvironment.XDG_CONFIG_HOME
    $env:PATH = "$fakeBin`:/usr/bin:/bin:/usr/sbin:/sbin"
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

    Test-Case 'Commands in a shared bin work without shell profile changes' {
        $binHome = Join-Path $testRoot 'home-common-bin'
        [void][IO.Directory]::CreateDirectory((Join-Path $binHome '.config/powershell'))
        $profileFile = Join-Path $binHome '.config/powershell/profile.ps1'
        $originalProfile = "`$env:AGENTKIT_USER_PROFILE_TEST = 'preserved'`n"
        [IO.File]::WriteAllText($profileFile, $originalProfile)
        $installed = Invoke-Installer $binHome '/bin/fish'
        Assert ($installed.Exit -eq 0) "Install with an unrecognized shell failed: $($installed.Output)"
        Assert ($installed.Output -match 'not on this process.s PATH' -and $installed.Output -match 'fish_add_path') `
            "Missing PATH guidance was not shown: $($installed.Output)"
        $bin = Join-Path $binHome '.local/bin'
        Assert ((Test-Path -LiteralPath (Join-Path $bin 'ranger'))) 'Ranger was not installed in the user bin.'
        Assert ((Test-Path -LiteralPath (Join-Path $bin 'clerk'))) 'Clerk was not installed in the user bin.'
        Assert ([IO.File]::ReadAllText($profileFile) -ceq $originalProfile) 'Install changed the PowerShell profile.'
        Assert (-not (Test-Path -LiteralPath (Join-Path $binHome '.bashrc'))) 'Install created a Bash profile.'
        $env:PATH = "$bin`:$env:PATH"
        $command = '$ErrorActionPreference = "Stop"; (Get-Command ranger -CommandType Application).Source; (Get-Command clerk -CommandType Application).Source'
        $found = & $pwsh -NoLogo -NoProfile -NonInteractive -Command $command 2>&1
        Assert ($LASTEXITCODE -eq 0 -and ($found -join "`n").Contains((Join-Path $bin 'ranger'))) "Fresh PowerShell failed: $($found -join "`n")"
        & (Join-Path $bin 'ranger') 'arg with spaces'
        Assert ($LASTEXITCODE -eq 0 -and ([IO.File]::ReadAllText($env:AGENTKIT_DOTNET_ARGS)).Contains('arg with spaces')) `
            'Installed Ranger entry point did not forward arguments.'
        & (Join-Path $bin 'clerk') 'argument with spaces'
        Assert ($LASTEXITCODE -eq 0 -and ([IO.File]::ReadAllText($env:AGENTKIT_PWSH_ARGS)).Contains('argument with spaces')) `
            'Installed Clerk entry point did not forward arguments.'
        $env:AGENTKIT_RANGER_EXIT = '3'
        & (Join-Path $bin 'ranger') 'failure'
        Assert ($LASTEXITCODE -eq 3) 'Installed Ranger entry point did not propagate failure.'
        $env:AGENTKIT_PWSH_EXIT = '4'
        & (Join-Path $bin 'clerk') 'failure'
        Assert ($LASTEXITCODE -eq 4) 'Installed Clerk entry point did not propagate failure.'
        $reinstalled = Invoke-Installer $binHome '/bin/fish' @('-Force')
        Assert ($reinstalled.Exit -eq 0) "Repeat install failed: $($reinstalled.Output)"
        $cleared = Invoke-Installer $binHome '/bin/fish' @('-Clear')
        Assert ($cleared.Exit -eq 0) "Clear failed: $($cleared.Output)"
        Assert (-not (Test-Path -LiteralPath (Join-Path $bin 'ranger'))) 'Clear left the installed command.'
        Assert ([IO.File]::ReadAllText($profileFile) -ceq $originalProfile) 'Clear changed unrelated PowerShell profile content.'
    }

    Test-Case 'Existing unrelated command is protected' {
        $binHome = Join-Path $testRoot 'home-bin-conflict'
        $bin = Join-Path $binHome '.local/bin'
        [void][IO.Directory]::CreateDirectory($bin)
        $otherRanger = Join-Path $bin 'ranger'
        [IO.File]::WriteAllText($otherRanger, 'user-owned command')
        $installed = Invoke-Installer $binHome '/bin/bash' @('-Force')
        Assert ($installed.Exit -ne 0) 'Installer overwrote a conflicting command.'
        Assert ([IO.File]::ReadAllText($otherRanger) -ceq 'user-owned command') 'Installer changed a conflicting command.'
        Assert (-not (Test-Path -LiteralPath (Join-Path $binHome 'agentkit'))) 'Conflict was detected after profile changes.'
    }

    Test-Case 'Unrecorded link and changed owned link are protected' {
        $binHome = Join-Path $testRoot 'home-bin-ownership'
        $bin = Join-Path $binHome '.local/bin'
        [void][IO.Directory]::CreateDirectory($bin)
        $rangerLink = Join-Path $bin 'ranger'
        New-Item -ItemType SymbolicLink -Path $rangerLink -Target (Join-Path $checkout 'tools/ranger/ranger') | Out-Null
        $installed = Invoke-Installer $binHome '/bin/bash'
        Assert ($installed.Exit -ne 0) 'Installer adopted an unrecorded user link.'
        Assert ((Get-Item -LiteralPath $rangerLink -Force).LinkType -eq 'SymbolicLink') 'Installer removed the user link.'
        [IO.File]::Delete($rangerLink)

        $installed = Invoke-Installer $binHome '/bin/bash'
        Assert ($installed.Exit -eq 0) "Install failed: $($installed.Output)"
        [IO.File]::Delete($rangerLink)
        [IO.File]::WriteAllText($rangerLink, 'user replacement')
        $clear = Invoke-Installer $binHome '/bin/bash' @('-Clear')
        Assert ($clear.Exit -ne 0) 'Clear accepted a changed owned command.'
        Assert ([IO.File]::ReadAllText($rangerLink) -ceq 'user replacement') 'Clear changed a user replacement.'
        Assert ((Test-Path -LiteralPath (Join-Path $binHome 'agentkit'))) 'Clear partially removed profile links before refusing.'
    }

    Test-Case 'Clear removes legacy blocks without a command record' {
        $legacyHome = Join-Path $testRoot 'home-legacy-only'
        [void][IO.Directory]::CreateDirectory($legacyHome)
        $legacyPath = Join-Path $legacyHome '.bashrc'
        [IO.File]::WriteAllText($legacyPath, "# Before`n# >>> AgentKit managed PATH v1 >>>`nexport PATH=/legacy`n# <<< AgentKit managed PATH v1 <<<`n# After`n")
        $clear = Invoke-Installer $legacyHome '/bin/bash' @('-Clear')
        Assert ($clear.Exit -eq 0) "Legacy clear failed: $($clear.Output)"
        Assert ([IO.File]::ReadAllText($legacyPath) -ceq "# Before`n# After`n") 'Legacy clear changed unrelated content.'
    }

    Test-Case 'Corrupt command ownership record is refused before clear' {
        $binHome = Join-Path $testRoot 'home-corrupt-record'
        [void][IO.Directory]::CreateDirectory($binHome)
        $installed = Invoke-Installer $binHome '/bin/bash'
        Assert ($installed.Exit -eq 0) "Install failed: $($installed.Output)"
        $record = Join-Path $binHome '.local/share/agentkit/command-install.json'
        [IO.File]::WriteAllText($record, '{ invalid')
        $clear = Invoke-Installer $binHome '/bin/bash' @('-Clear')
        Assert ($clear.Exit -ne 0) 'Clear accepted a corrupt ownership record.'
        Assert ((Test-Path -LiteralPath (Join-Path $binHome 'agentkit'))) 'Clear partially removed profile links before refusing.'
        Assert ((Test-Path -LiteralPath (Join-Path $binHome '.local/bin/ranger'))) 'Clear removed a command before refusing.'
        Assert ([IO.File]::ReadAllText($record) -ceq '{ invalid') 'Clear changed the corrupt record.'
    }

    foreach ($shell in $availableShells) {
        $shellHome = Join-Path $testRoot "home-$($shell.Name)"
        [void][IO.Directory]::CreateDirectory($shellHome)
        $configFile = if ($shell.Name -eq 'zsh') {
            Join-Path $shellHome '.zshrc'
        } else {
            Join-Path $shellHome '.bashrc'
        }
        $legacyProfile = "# User-owned setting`nexport USER_SETUP=preserved`n# >>> AgentKit managed PATH v1 >>>`nexport PATH=`"`$PATH:/old/agentkit`"`n# <<< AgentKit managed PATH v1 <<<`n"
        [IO.File]::WriteAllText($configFile, $legacyProfile)

        Test-Case "Install exposes both commands in fresh $($shell.Name) shells" {
            $first = Invoke-Installer $shellHome $shell.Path
            Assert ($first.Exit -eq 0) "Install failed: $($first.Output)"
            Assert ((Test-Path -LiteralPath (Join-Path $checkout 'tools/ranger/bin/publish/Ranger.dll'))) 'Ranger was not published.'
            $profile = Get-InstallerBlock $configFile
            Assert ($profile -ceq $legacyProfile) 'Install changed an existing shell startup file.'
            if ($shell.Name -eq 'bash') {
                Assert (-not (Test-Path -LiteralPath (Join-Path $shellHome '.profile'))) 'Install created a Bash login profile.'
            }
            $bin = Join-Path $shellHome '.local/bin'
            $env:PATH = "$bin`:$env:PATH"
            foreach ($mode in @('-i')) {
                $fresh = Invoke-FreshShell $shell.Path $mode
                Assert ($fresh.Exit -eq 0) "Fresh $($shell.Name) shell failed in mode $mode`: $($fresh.Output)"
                Assert ($fresh.Output.Contains((Join-Path $bin 'ranger'))) 'The ranger command did not resolve to the user bin.'
                Assert ($fresh.Output.Contains((Join-Path $bin 'clerk'))) 'The clerk command did not resolve to the user bin.'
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

            [IO.File]::AppendAllText($configFile, "export PATH=`"`$PATH:/user/custom`"`n")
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

    Test-Case 'PowerShell started directly discovers commands and clear preserves its profile' {
        $shell = $availableShells[0]
        $profileHome = Join-Path $testRoot "PowerShell user's home"
        $psConfig = Join-Path $profileHome '.config/powershell'
        [void][IO.Directory]::CreateDirectory($psConfig)
        $profileFile = Join-Path $psConfig 'profile.ps1'
        $userContent = "`$env:AGENTKIT_USER_PROFILE_TEST = 'preserved'`n"
        [IO.File]::WriteAllText($profileFile, $userContent)

        $installed = Invoke-Installer $profileHome $shell.Path
        Assert ($installed.Exit -eq 0) "Install failed: $($installed.Output)"
        $profileAfterInstall = [IO.File]::ReadAllText($profileFile)
        Assert ($profileAfterInstall -ceq $userContent) 'Install changed existing PowerShell profile content.'
        $bin = Join-Path $profileHome '.local/bin'
        $env:PATH = "$bin`:$env:PATH"
        $command = '$ErrorActionPreference = "Stop"; (Get-Command ranger -CommandType Application).Source; (Get-Command clerk -CommandType Application).Source; if ($env:AGENTKIT_USER_PROFILE_TEST -ne "preserved") { exit 1 }'
        $fresh = & $pwsh -NoLogo -NonInteractive -Command $command 2>&1
        Assert ($LASTEXITCODE -eq 0) "Fresh PowerShell could not find the commands: $($fresh -join "`n")"
        Assert (($fresh -join "`n").Contains((Join-Path $bin 'ranger'))) 'PowerShell resolved the wrong ranger.'
        Assert (($fresh -join "`n").Contains((Join-Path $bin 'clerk'))) 'PowerShell resolved the wrong clerk.'

        $countCommand = '($env:PATH -split ":") | Where-Object { $_ -eq $env:AGENTKIT_TEST_RANGER_PATH } | Measure-Object | Select-Object -ExpandProperty Count'
        $env:AGENTKIT_TEST_RANGER_PATH = $bin
        try {
            $count = & $pwsh -NoLogo -NonInteractive -Command $countCommand 2>&1
            Assert ($LASTEXITCODE -eq 0 -and $count -eq 1) "PowerShell duplicated the inherited Ranger path: $count"
        } finally {
            $env:AGENTKIT_TEST_RANGER_PATH = $null
        }

        $repeat = Invoke-Installer $profileHome $shell.Path @('-Force')
        Assert ($repeat.Exit -eq 0) "Repeat failed: $($repeat.Output)"
        Assert ([IO.File]::ReadAllText($profileFile) -ceq $profileAfterInstall) 'Repeated install changed the PowerShell profile.'
        $cleared = Invoke-Installer $profileHome $shell.Path @('-Clear')
        Assert ($cleared.Exit -eq 0) "Clear failed: $($cleared.Output)"
        Assert ([IO.File]::ReadAllText($profileFile) -ceq $userContent) 'Clear did not restore the original PowerShell profile.'
        $freshAfterClear = & $pwsh -NoLogo -NonInteractive -Command 'if (Get-Command ranger,clerk -CommandType Application -ErrorAction SilentlyContinue) { exit 1 }' 2>&1
        Assert ($LASTEXITCODE -eq 0) "Clear left commands on the PATH: $($freshAfterClear -join "`n")"
    }

    Test-Case 'Malformed PowerShell profile is left alone on install and refused on clear' {
        $shell = $availableShells[0]
        $profileHome = Join-Path $testRoot 'home-powershell-malformed'
        $psConfig = Join-Path $profileHome '.config/powershell'
        [void][IO.Directory]::CreateDirectory($psConfig)
        $profileFile = Join-Path $psConfig 'profile.ps1'
        $content = "# >>> AgentKit managed PATH v1 >>>`n# unfinished`n"
        [IO.File]::WriteAllText($profileFile, $content)
        $result = Invoke-Installer $profileHome $shell.Path
        Assert ($result.Exit -eq 0) "Install unexpectedly checked the PowerShell profile: $($result.Output)"
        Assert ([IO.File]::ReadAllText($profileFile) -ceq $content) 'Malformed profile was changed.'
        $clear = Invoke-Installer $profileHome $shell.Path @('-Clear')
        Assert ($clear.Exit -ne 0 -and $clear.Output -match 'incomplete|ambiguous|marker') "Malformed profile was not refused on clear: $($clear.Output)"
        Assert ((Test-Path -LiteralPath (Join-Path $profileHome 'agentkit'))) 'Malformed profile caused partial clear.'
    }

    Test-Case 'PowerShell as default shell works without XDG_CONFIG_HOME' {
        $profileHome = Join-Path $testRoot 'home-powershell-default'
        [void][IO.Directory]::CreateDirectory($profileHome)
        Set-TestEnvironment $profileHome $pwsh
        $env:XDG_CONFIG_HOME = $null
        $installed = & $pwsh -NoLogo -NoProfile -NonInteractive -File $installer -ContentRoot $repoRoot -HomeRoot $profileHome 2>&1
        Assert ($LASTEXITCODE -eq 0) "Install failed: $($installed -join "`n")"
        $bin = Join-Path $profileHome '.local/bin'
        $env:PATH = "$bin`:$env:PATH"
        $fresh = & $pwsh -NoLogo -NonInteractive -Command '(Get-Command ranger -CommandType Application -ErrorAction Stop).Source' 2>&1
        Assert ($LASTEXITCODE -eq 0 -and ($fresh -join "`n").Contains((Join-Path $bin 'ranger'))) `
            "PowerShell did not find the user-bin command: $($fresh -join "`n")"
        $cleared = & $pwsh -NoLogo -NoProfile -NonInteractive -File $installer -HomeRoot $profileHome -Clear 2>&1
        Assert ($LASTEXITCODE -eq 0) "Clear failed: $($cleared -join "`n")"
        Assert (-not (Test-Path -LiteralPath (Join-Path $profileHome '.config/powershell/profile.ps1'))) `
            'Install created a PowerShell profile.'
    }

    Test-Case 'Linked PowerShell profile parent is untouched on install and refused on clear' {
        $shell = $availableShells[0]
        $profileHome = Join-Path $testRoot 'home-powershell-linked'
        $configDir = Join-Path $profileHome '.config'
        $targetDir = Join-Path $testRoot 'linked-powershell-target'
        [void][IO.Directory]::CreateDirectory($configDir)
        [void][IO.Directory]::CreateDirectory($targetDir)
        New-Item -ItemType SymbolicLink -Path (Join-Path $configDir 'powershell') -Target $targetDir | Out-Null
        $result = Invoke-Installer $profileHome $shell.Path
        Assert ($result.Exit -eq 0) "Linked profile parent blocked install: $($result.Output)"
        Assert (-not (Test-Path -LiteralPath (Join-Path $targetDir 'profile.ps1'))) 'Linked profile target was modified.'
        $clear = Invoke-Installer $profileHome $shell.Path @('-Clear')
        Assert ($clear.Exit -ne 0 -and $clear.Output -match 'not a real directory') "Linked profile parent was not refused on clear: $($clear.Output)"
        Assert ((Test-Path -LiteralPath (Join-Path $profileHome 'agentkit'))) 'Linked profile parent caused partial clear.'
    }

    $bash = $availableShells | Where-Object Name -eq 'bash' | Select-Object -First 1
    if ($bash) {
        Test-Case 'Bash install respects an existing login startup file' {
            $bashHome = Join-Path $testRoot 'home-bash-login-precedence'
            [void][IO.Directory]::CreateDirectory($bashHome)
            [IO.File]::WriteAllText((Join-Path $bashHome '.bash_profile'), "# Existing login configuration`n")
            $installed = Invoke-Installer $bashHome $bash.Path
            Assert ($installed.Exit -eq 0) "Install failed: $($installed.Output)"
            Assert ((Get-InstallerBlock (Join-Path $bashHome '.bash_profile')) -ceq "# Existing login configuration`n") `
                'The existing Bash login startup file was changed.'
            Assert (-not (Test-Path -LiteralPath (Join-Path $bashHome '.profile'))) 'Installer created a lower-priority Bash login file.'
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

    Test-Case 'Missing .NET SDK fails without shell configuration changes' {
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
        Assert (-not (Test-Path -LiteralPath (Join-Path $previewHome '.config/powershell/profile.ps1'))) 'WhatIf created a PowerShell profile.'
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

    Test-Case 'Malformed legacy markers are left alone on install and refused before clear' {
        $shell = $availableShells[0]
        $malformedHome = Join-Path $testRoot 'home-malformed'
        [void][IO.Directory]::CreateDirectory($malformedHome)
        [IO.File]::WriteAllText((Join-Path $malformedHome '.bashrc'), "# >>> AgentKit managed PATH v1 >>>`nexport PATH=/unexpected")
        $result = Invoke-Installer $malformedHome $shell.Path
        Assert ($result.Exit -eq 0) "Malformed legacy block blocked install: $($result.Output)"
        $clear = Invoke-Installer $malformedHome $shell.Path @('-Clear')
        Assert ($clear.Exit -ne 0 -and $clear.Output -match 'incomplete|ambiguous|marker') `
            "Malformed block was not refused on clear: $($clear.Output)"
        Assert ((Test-Path -LiteralPath (Join-Path $malformedHome 'agentkit'))) 'Malformed block caused partial clear.'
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
