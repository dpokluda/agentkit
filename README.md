# AgentKit

A personal collection of tools, agents, skills, and instructions to support agentic development workflows.

## Components

| Name | Role |
| --- | --- |
| **chief** | **Coordinates the work.** Delegation, orchestration and supervision. Agent profile in `agents/chief.agent.md`. |
| **ranger** | **Maintains the workspaces.** Worktree provisioning and lifecycle management. CLI in `tools/ranger/`, skill in `skills/ranger/`. |
| **clerk** | **Maintains the records.** Session state, checkpoints, recovery, reporting and handover. `clerk` command in `tools/clerk/`, skill in `skills/clerk/`. |

At each checkpoint, Clerk saves a *memento*, the record it keeps for each job, defined in `tools/clerk/memento.schema.json`.
A bounded unattended *night shift* mode for Chief is planned but not implemented.
See [the agentic workflow design and roadmap](docs/agentic-workflow.md) for how the components fit together and what comes next.

## Structure

- **`AGENTS.md`**: Instructions for agents working on this repository.
- **`.specify/`**: Spec Kit configuration, templates, and the project [constitution](.specify/memory/constitution.md).
- **`agents/`**: Custom agents with specialized roles and responsibilities.
  Profiles are consolidated in `agents/*.agent.md`; both runtimes link to this same collection.
- **`instructions/`**: Reusable instructions, guidelines, and conventions for AI agents.
  `GLOBAL.md` covers behavior and safety, `OPINIONS.md` covers engineering practices, and `VOICE.md` covers writing preferences.
- **`memory/`**: Reserved for sanitized examples, templates, or documentation, not live memory, transcripts, or checkpoints.
  Runtime capture stays in an authorized private project or persistent session-artifact area outside this public repository.
- **`skills/`**: Reusable capabilities and workflows that agents can invoke.
  Each skill directory includes its `SKILL.md` and any helper scripts.
- **`scripts/`**: Local agent-profile setup through `Install-AgentKit.ps1`.
- **`docs/`**: Design overview and roadmap for the workflow components.
- **`specs/`**: Spec Kit feature folders with each feature's spec, plan, and tasks.
- **`templates/`**: Starter repository instructions, including `AGENTS.md`.
- **`tests/`**: PowerShell installer and Clerk regression tests, and .NET Ranger tests.
- **`tools/`**: Specify helpers, the `ranger` CLI, and the `clerk` checkpoint and local-verification helpers, separate from profile installation.

## Usage

The components are intended to be used independently or combined as needed, depending on the agent, environment, and workflow.

This public set includes the `chief` and `principal-strategy-reviewer` agent profiles.
The shared skills are `clerk`, `csharp-stylefix`, `csharp-xmldoc`, `instruction-review`, `ranger`, `session-id`, `strategy-review`,
`technical-whitepaper`, and `teams-thread-extract`.
The session-ID and Teams skills include their local helper scripts.

The current `study-book-author` family is deliberately excluded as a unit, including its agent profiles, skill, and reference workflows.
It needs a separate public-only extraction rather than shipping references to private-context dependencies.
The current `ado-pr-review` and `investigate-icm` agents are also excluded.
Work-specific content belongs in a separately reviewed private overlay, not in this repository or behind a public `.gitignore`.
The public installer does not create or compose private content.

## Spec Kit helpers

The three Specify helpers in `tools/specify/` are standalone PowerShell scripts, separate from the agent-profile installer.
See [what Specify and Spec Kit are](tools/specify/README.md) for the distinction between the CLI, repository setup, and coding-agent workflow.
Use PowerShell 7; on a new Windows machine, install it with `winget install --id Microsoft.PowerShell --exact`, then start `pwsh`.

- `tools/specify/install-specify.ps1` installs the latest stable CLI from its official GitHub release.
  It requires Git, uv, and Python 3.11 or newer, and reports a command for any missing prerequisite rather than installing it automatically.
  It refuses to replace an existing Specify installation and does not initialize a repository or change PATH.
- `tools/specify/check-specify.ps1` checks repository versions locally with `-Repo` and checks the latest CLI release with `-Global`.
- `tools/specify/update-specify.ps1` updates repository integrations and shared assets with `-Repo`, or the uv-managed CLI with `-Global`.
  Use `-Force` only after reviewing modified repository-managed files; `-WhatIf` previews updates.

Check and update default to `-Repo`; both scopes can be selected together.
Run repository operations from the target repository root, invoking the helpers by their full paths or after adding `tools/specify/` to PATH.
The profile installer does not add the scripts to PATH.
CLI installation and global updates preserve the configured package indexes for dependencies.
Repository updates leave authored specs, plans, and the constitution unchanged; optional extensions and presets are not updated by these helpers.

On a new machine, run from this AgentKit checkout:

```powershell
pwsh -NoProfile -File .\tools\specify\install-specify.ps1 -WhatIf
pwsh -NoProfile -File .\tools\specify\install-specify.ps1
```

The installer verifies the executable even when its directory is not yet on PATH and prints the command to add it when needed.

## Install into an isolated profile first

Use **PowerShell 7** and a stable source checkout.
`scripts/Install-AgentKit.ps1` defaults `-ContentRoot` to its parent AgentKit directory, not the caller's working directory.
An explicit relative `-ContentRoot` is resolved against the caller before the script navigates to `-HomeRoot`.
The name describes its purpose: configuring local agent profiles with links to the authoring source.
It does not configure models, MCP registrations, credentials, or tool permissions, or install Git, PowerShell, or the .NET SDK.
When `-HomeRoot` is your own home on Windows, macOS, or Linux, the installer also sets up the tools so they can be found by name.
Commands go in `~/.local/bin` on every platform, the per-user command folder that other tools such as uv also use.
Ranger and Clerk are built with the .NET 10 SDK as single files for the current platform and copied there as `ranger` and `clerk`
(`ranger.exe` and `clerk.exe` on Windows).
Every install rebuilds and copies them again, so rerun the installer after changing a tool's source.
Launchers and links from earlier installs are replaced.
On Windows, the installer adds the folder to the user PATH if needed.
Restart existing terminals and apps to pick up a changed Windows PATH.
`-Clear` removes the installer's own commands, and removes the folder from PATH only if the installer added it and no other commands remain in it.
On macOS and Linux, no shell profiles are changed.
That directory is not guaranteed to be on PATH: if it is missing, the installer prints commands for Bash/Zsh, Fish, and PowerShell.
Those commands change the current session; add the appropriate command to your shell configuration if you want it to persist.
The tools are built from the installer checkout, not `-ContentRoot` or `~/agentkit`.
An isolated `-HomeRoot` never builds tools, installs commands, or changes PATH.
Ranger's workspace operations still support Windows only; having its command on PATH on macOS or Linux does not add runtime support there.
The installer prints each step it completes and a summary; `-WhatIf` lists the planned steps instead.

From this checkout, preview and optionally exercise a temporary profile:

```powershell
$testHome = Join-Path ([IO.Path]::GetTempPath()) ("agentkit-preview-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory -Path $testHome | Out-Null
pwsh -NoProfile -File .\scripts\Install-AgentKit.ps1 -HomeRoot $testHome -WhatIf
pwsh -NoProfile -File .\scripts\Install-AgentKit.ps1 -HomeRoot $testHome
```

Every example above targets a temporary home, not the live profile.
If `-HomeRoot` is omitted, the installer targets `$HOME`; do that only after a separately approved live cutover.
Keep the host-recognized `.copilot` and `.claude` directory names.
`-HomeRoot` must already exist.
The installer first creates `HomeRoot/agentkit` as a directory symbolic link to `ContentRoot`.
Agent profile links point through that alias; the command entries use the installer checkout independently.
Do not install live links from a review worktree that may later be removed.

### Installed links

| Link location under `HomeRoot` | Points to |
| --- | --- |
| `agentkit` | `ContentRoot` |
| `.copilot/agents` | `HomeRoot/agentkit/agents` |
| `.claude/agents` | `HomeRoot/agentkit/agents` |
| `.copilot/skills` | `HomeRoot/agentkit/skills` |
| `.claude/skills` | `HomeRoot/agentkit/skills` |
| `.copilot/copilot-instructions.md` | `HomeRoot/agentkit/instructions/GLOBAL.md` |
| `.copilot/OPINIONS.md` | `HomeRoot/agentkit/instructions/OPINIONS.md` |
| `.copilot/VOICE.md` | `HomeRoot/agentkit/instructions/VOICE.md` |
| `.claude/CLAUDE.md` | `HomeRoot/agentkit/instructions/GLOBAL.md` |
| `.claude/OPINIONS.md` | `HomeRoot/agentkit/instructions/OPINIONS.md` |
| `.claude/VOICE.md` | `HomeRoot/agentkit/instructions/VOICE.md` |

Agent and skill collections are links to the entire selected authoring directories.
New entries appear through both profiles without rerunning installation, subject to the host's discovery cache.
Definitions written through those collection links belong to the selected content checkout; they are not automatically committed.
The installer does not translate or filter agent formats, so verify discovery in the chosen host.
The project template is not installed globally: copy `templates/AGENTS.md` into a new repository and complete its project-specific sections.

### Content selection

The installer accepts `-ContentRoot`, `-HomeRoot`, `-Force`, `-Clear`, and the ordinary `-WhatIf` and `-Confirm` options.
The selected content root must contain `agents/`, `skills/`, and an `instructions/` directory with `GLOBAL.md`, `OPINIONS.md`, and `VOICE.md`.
Keep private content outside this public repository and review it separately.
Any private composition is separate from this installer, which only links the selected root.

### Conflicts and failures

Use `-Clear` to remove links at the installation locations without reinstalling.
It preserves real files, directories, and link targets, removes the home alias last, and leaves empty profile directories in place.
It also removes verified installer-owned command entries and any Windows user PATH entry the installer recorded adding.
On Unix it removes validated legacy AgentKit PATH blocks; on Windows, older checkout PATH entries have no ownership record and are left for manual review.
The published Ranger files remain in the checkout.
Missing links are ignored, so clearing an already-cleared profile is safe.
The selected content root does not need to exist for this operation.
`-Clear -WhatIf` previews removals, and `-Clear` cannot be combined with `-Force`.
Linked or non-directory profile parents still stop preflight before changes.

```powershell
pwsh -NoProfile -File .\scripts\Install-AgentKit.ps1 -HomeRoot $testHome -Clear -WhatIf
pwsh -NoProfile -File .\scripts\Install-AgentKit.ps1 -HomeRoot $testHome -Clear
```

During installation, preflight checks required content and every intended link location before changing anything.
Without `-Force`, any occupied link location stops the script, including a regular file, directory, already-correct link, or broken link.
With `-Force`, existing links at link locations are replaced: the installer unlinks each one and creates the new link.
Symbolic links and junctions count as links, including broken ones; their targets are never changed.
A regular file or directory at a link location still stops the script, with or without `-Force`.
Linked or non-directory profile parents are also rejected rather than traversed.
Existing files and directories are never overwritten, moved, or automatically replaced.
Command entries have stricter ownership checks: an unrecorded or changed entry is never replaced, even with `-Force`.
The installer records command ownership in `~/.local/share/agentkit/command-install.json` on every platform.

`-WhatIf` runs preflight and previews the links without creating files or profile folders.
`-Force -WhatIf` also lists which existing links would be replaced and where they point now.
A declined confirmation or link-creation error stops the script with an error.
Earlier links can remain after a later runtime failure because there is deliberately no rollback or automatic cleanup.
With `-Force`, that can include a replaced link that was unlinked but not recreated.
Inspect and reconcile them manually, or rerun with `-Force` to replace the links that were created.
The installer does not silently fall back to copies or emit a successful completion status after an error.

Windows symbolic-link creation may require Developer Mode or an approved elevated process.
The installer does not change those settings or elevate itself.
Do not run concurrent profile changes during installation; preflight is not a filesystem transaction.

### Pending legacy cutover

An existing setup may link the entire `.copilot/agents`, `.copilot/skills`, `.claude/agents`, or `.claude/skills` directory through `~/ai-setup`.
The new installer **stops at those occupied link locations before any changes** unless `-Force` is set.
It does not follow them to create entries inside the legacy authoring source.
Without `-Force`, it does not unlink, move, or replace them.
With `-Force`, it unlinks them and links the selected content root instead.
Entries reachable only through the old links, such as private agents, then disappear from the profile, although their files remain.
Run `-Force -WhatIf` first and review the links it would replace.

Before any later live cutover, inventory the old entries, preserve private and independently installed components, and approve a separate migration plan.
Do not drop private or independently installed entries when reconciling an existing setup.
Do not simply retarget `~/ai-setup`: repository instructions now live under `instructions/`, and the installed instruction paths have changed.
Publishing these files does not install them or change an existing home alias or live profiles.
Private composition and live cutover require separate review.

## Discovery and dependencies

These locations target Copilot CLI and supported Copilot Agent Host harnesses, and Claude Code.
VS Code's local agent may use a different user profile location; verify discovery in the chosen harness.
Start a new session or refresh customization discovery after installing.
In Copilot CLI, use `/instructions`; in VS Code, inspect Agent Customizations and response references or debug logs.
In Claude Code, use the corresponding built-in memory, rule, agent, and skill discovery commands.

`GLOBAL.md` describes when to consult the engineering and writing preferences.
Claude Code loads both files through the `@OPINIONS.md` and `@VOICE.md` imports in `GLOBAL.md`.
Copilot CLI has no import syntax, so `GLOBAL.md` tells other agents to read both files at the start of the relevant work.
Root-level `OPINIONS.md` and `VOICE.md` are not installed as automatically loaded modular rules.
Description-only frontmatter does not provide universal task-conditional loading.
Separating the files improves maintenance but does not, by itself, reduce context use.

Chief starts each worker in a Ranger slot: it adds the slot to the app as a project and creates a session that runs in it.
Ranger allocates the checkout but does not run the worker.
No external worker runner or automatic checkpoint hook is supplied.
The session-ID skill uses the current host's session tools and reports unavailable data rather than inventing it.
Teams extraction requires a separately configured, authorized WorkIQ connector; its renderer uses Python 3.10+ and the standard library.
The public procedures and helpers contain no actual conversations or credentials.
Installing the files does not install their tool dependencies or grant connector access.

## Supervised local workflow

Chief keeps Spec Kit as the requirements, design, and task authority while returning a review-ready candidate in a preserved local worktree.
[Run an experiment with Chief](docs/run-an-experiment.md) walks through a complete session in the GitHub Copilot app.
Select it through the host's agent selection mechanism and provide a bounded job brief:

```text
Project: <configured project>
Mode: implementation | experiment
Eligible work: <approved spec paths and task IDs, or the experiment question and candidates>
Acceptance and non-goals: <observable behavior and boundaries>
Local validation: <approved commands, prerequisites, and external side effects>
Limits: <stopping conditions and agreed resource limits; identify enforceable caps>
Job folder: <private folder outside every checkout for mementos and evidence>
Deliverable: a review-ready worktree, with evidence and an honest continuation point
```

The companion `ranger` skill inventories worktrees, distinguishes lifecycle ownership, and preserves allocated candidates.
The `clerk` and `instruction-review` skills preserve authorized execution state and propose evidence-backed improvements.
The `chief`, `ranger` and `clerk` skills also answer `help`, `details` and `usage`, such as `/chief help` or `/ranger usage`, without doing any work.
Use real returned paths and IDs, report missing or stale evidence, and keep proposed instruction edits separate from approved policy.
These skills do not create a second task tracker or automatically change standing policy.
An existing spec is not authorization to implement it, and an experiment is not acceptance of its design.
Rehearse discovery, local validation, and actual host permission boundaries before an unattended run.
These definitions do not sandbox tools, enforce spending limits, schedule jobs, install an orchestration stack, or authorize publication.

## Local workflow tools

[Ranger](tools/ranger/README.md) targets Windows/local disks and uses .NET 10, System.CommandLine, and installed Git.
It registers existing clones, inventories worktrees, allocates bounded fresh slots with durable leases, releases candidates into retained state,
and recycles a retained slot once the user has decided about its candidate.
Slot removal and an external worker runner are not implemented.
State defaults to `%LOCALAPPDATA%\AgentKit\ranger`, outside source checkouts, with an explicit `--state-root` override.
The standalone CLI reports unknown app/session metadata rather than inferring it from worktree names.

From this checkout with the .NET 10 SDK, build, test, pack, or inspect source-command help:

```powershell
dotnet build .\tools\ranger\Ranger.csproj
dotnet test .\tests\Ranger.Tests\Ranger.Tests.csproj
dotnet pack .\tools\ranger\Ranger.csproj --configuration Release
dotnet run --project .\tools\ranger\Ranger.csproj -- --help
```

These source commands may restore NuGet dependencies.
The Ranger tests additionally require PowerShell 7.
Packing creates `AgentKit.Ranger`; it does not install the tool.
Use the tool README for installation, CLI/JSON examples, exit codes, and limitations.

[Clerk](tools/clerk/README.md) is a .NET 10 command-line tool with four commands, built and tested the same way:

```powershell
dotnet test .\tests\Clerk.Tests\Clerk.Tests.csproj
dotnet run --project .\tools\clerk\Clerk.csproj -- --help
```

`clerk save` turns a draft into a validated memento, reading each check's result from its evidence file.
`clerk show` reads a memento without the worktree, and `clerk status` reports whether the handoff and each check still cover the live code.
`clerk verify` runs one approved native command once and keeps its exit code, separate output logs and code fingerprints.
Mementos and evidence need explicit, authorized private destinations outside source checkouts.
Clerk does not schedule capture, discover other jobs, or apply instruction proposals.
The `clerk` skill shows the handoff workflow without replacing Spec Kit task state.

## Acknowledgements

Chief, Ranger, and Clerk were inspired by Kun Chen's [Firstmate](https://github.com/kunchenguid/firstmate),
[Treehouse](https://github.com/kunchenguid/treehouse), and [stow](https://github.com/kunchenguid/firstmate/blob/main/skills/stow/SKILL.md).
The planned night-shift mode was inspired by his [gnhf](https://github.com/kunchenguid/gnhf).
AgentKit is not affiliated with those projects and does not install them.

## License

See [LICENSE](LICENSE) for details.