# Research: Per-User Command Bin

## Decision: A common per-user command directory

Use `~/.local/bin` on every platform, the per-user command folder that uv and other tools already use.
An earlier version used `%LOCALAPPDATA%/Programs/AgentKit/bin` on Windows; one folder on every platform is simpler, and it is often already on PATH.
Because the folder is shared, only single files go there: the Ranger binary and Clerk's shims or link.
`-Clear` removes the folder from PATH only if the installer added it and no other commands remain in it.
The Unix directory is not guaranteed to be on PATH; print shell-specific manual guidance instead of editing startup files.
Windows has a user PATH, which the installer can update.

**Alternatives considered**: Per-shell profile edits do not cover every shell. System-wide directories require elevated access.

## Decision: Copy Ranger, run Clerk from the checkout

Ranger is compiled, so it never runs live from source; the installer rebuilds it on every run anyway.
Publishing it as a single framework-dependent file lets one `ranger` binary run on its own in the shared folder.
A real binary avoids `cmd.exe` launcher quirks on Windows, such as argument reinterpretation and the Ctrl+C batch prompt,
and programs that start commands without a shell can find it. The install record keeps its hash, so `-Clear` removes only that copy.
An installation from before this change linked `tools/ranger/ranger`, which no longer exists; that link is treated as owned and replaced.

Clerk is a PowerShell script of several files that always needs `pwsh`, so it stays in the checkout and edits take effect immediately.
The selected content root can be a separate composition without tool source, so Clerk's entry must not rely on the content alias.
Unix symlinks must resolve their own targets before finding checkout-relative dependencies.

## Windows validation

Windows command shims must preserve the existing PowerShell-facing Clerk parameter contract, including array arguments.
Batch shims can alter argument parsing, so they cannot be treated as transparent without Windows verification.
Check actual behavior on Windows and report it as unverified when unavailable.
