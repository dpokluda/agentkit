# Research: PowerShell Command Discovery

## Decision: Configure the current-user, all-hosts PowerShell profile

PowerShell started directly does not read Bash or Zsh startup files.
The profile path reported by `$PROFILE.CurrentUserAllHosts` covers interactive PowerShell hosts and respects platform configuration.
Use a separate marked PowerShell block, with a deduplicating PATH update.

**Alternative**: Relying on the parent shell misses terminals that launch PowerShell directly.
Changing system-wide environment configuration is outside the installer's per-user scope.
