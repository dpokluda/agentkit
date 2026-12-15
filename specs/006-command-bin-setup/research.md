# Research: Per-User Command Bin

## Decision: A common per-user command directory

Use `~/.local/bin` on macOS and Linux, and `%LOCALAPPDATA%/Programs/AgentKit/bin` on Windows.
The Unix directory is not guaranteed to be on PATH; print shell-specific manual guidance instead of editing startup files.
Windows has a user PATH, which the installer can update.

**Alternatives considered**: Per-shell profile edits do not cover every shell. System-wide directories require elevated access.

## Decision: Target the installer checkout

The selected content root can be a separate composition without tool source, so tool commands must not rely on the content alias.
Unix symlinks must resolve their own targets before finding checkout-relative dependencies.
On Windows, a native apphost requires its published dependencies alongside it; a link to only the executable is insufficient.

## Windows validation

Windows command shims must preserve the existing PowerShell-facing Clerk parameter contract, including array arguments.
Batch shims can alter argument parsing, so they cannot be treated as transparent without Windows verification.
Check actual behavior on Windows and report it as unverified when unavailable.
