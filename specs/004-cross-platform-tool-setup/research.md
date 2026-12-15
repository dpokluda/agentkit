# Research: Cross-Platform Tool Setup

## Decision: Install an owned PATH block in the default shell startup files

**Rationale**: A per-user shell startup block makes the tool commands available in future terminals, supports a reversible clear operation, and does not require changing system configuration. For Bash, use `.bashrc` and the first existing login startup file in Bash's precedence order (`.bash_profile`, `.bash_login`, `.profile`), creating `.profile` only when none exists. For Zsh, use `.zshrc`, which interactive login and non-login shells read. Add a uniquely marked block and refuse malformed or ambiguous existing blocks rather than rewriting uncertain content.

**Alternatives considered**: Editing only `.profile` misses default macOS Zsh and Bash sessions that use `.bashrc`. Editing every possible startup file adds redundant configuration and can change shells the user does not use.

**Sources**: [Bash startup files](https://www.gnu.org/software/bash/manual/html_node/Bash-Startup-Files.html), [Zsh startup files](https://zsh.sourceforge.io/Doc/Release/Files.html).

## Decision: Use exact per-user command launchers and colon-delimited PATH entries

**Rationale**: PATH entries must use the absolute checkout paths, avoid duplicates, preserve existing entries and must not contain `:`. Ranger publishes an assembly named `Ranger`, which does not match the lowercase Unix command name; Clerk is a `.ps1` file and is not directly executable by a POSIX shell. Small launchers provide the exact command names, invoke the existing runtimes, and keep the installed commands tied to the source checkout.

**Alternatives considered**: Adding only the existing Windows-oriented tool directories to PATH does not create a lowercase Ranger command or a `clerk` command on Unix. A separate package install would change the existing source-checkout lifecycle and add another install surface.

**Sources**: Repository code in `scripts/Install-AgentKit.ps1`, `tools/ranger/Ranger.csproj` and `tools/clerk/clerk.ps1`; [POSIX environment variables](https://pubs.opengroup.org/onlinepubs/9699919799.2018edition/basedefs/V1_chap08.html).

## Decision: Keep Windows behavior separate

**Rationale**: The Windows installer uses the user registry PATH and broadcasts environment changes to running applications. Unix uses shell startup files and `:`-separated paths. Keep these platform-specific paths separate so Unix behavior does not alter Windows semantics.

**Alternatives considered**: Replacing the existing Windows PATH mechanism with a shared profile abstraction would add risk without improving the current user-facing contract.

## Remaining verification

The PowerShell installer and launchers can be exercised on the current macOS host. Linux behavior must be exercised on Linux before claiming Linux validation; Windows regression behavior must be run on Windows.
