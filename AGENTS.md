# AgentKit - Agent Instructions

## Purpose and Architecture

AgentKit is a public collection of agent instructions, agent profiles, skills, and local tools for supervised agentic development.
Its workflow components are Chief, which coordinates the work, Ranger, which maintains the workspaces, and Clerk, which maintains the records.
[docs/agentic-workflow.md](docs/agentic-workflow.md) explains how they fit together and which parts are implemented or planned.

## Sources of Truth

- **Rules:** the [constitution](.specify/memory/constitution.md) governs every feature, plan, and review.
- **Current behavior:** the code, the tool READMEs, and the skills.
  When a README disagrees with the code, the code is right and the README needs fixing.
- **Design and roadmap:** [docs/agentic-workflow.md](docs/agentic-workflow.md).
- **Work in progress:** the spec, plan, and tasks in each feature folder under `specs/`.
- **Engineering and writing standards:** [instructions/OPINIONS.md](instructions/OPINIONS.md) and [instructions/VOICE.md](instructions/VOICE.md).

## Repository Map

- `agents/`: agent profiles, including `chief.agent.md`.
- `skills/`: skills, including `ranger/` and `clerk/`.
- `instructions/`: `GLOBAL.md`, `OPINIONS.md`, and `VOICE.md`, which the installer links into agent profiles.
- `tools/ranger/`: the `ranger` CLI (C#, .NET 10).
- `tools/clerk/`: the `clerk` command (`clerk.ps1`) and the memento schema.
- `tools/specify/`: scripts that install, check, and update the Specify CLI and this repository's Spec Kit files.
- `scripts/Install-AgentKit.ps1`: links this content into Copilot and Claude profiles.
- `tests/`: `Ranger.Tests` (xUnit), `Clerk.Tests.ps1`, and `Install-AgentKit.Tests.ps1`.
- `templates/AGENTS.md`: a starter for other repositories, not instructions for this one.
- `.specify/` and `.github/skills/speckit-*`: Spec Kit files managed by the Specify CLI.

## Repository-Specific Conventions

Use the component names exactly as the constitution defines them: Chief, Ranger, Clerk, memento, checkpoint, and Night Shift.
Use Spec Kit (`/speckit-specify`, `/speckit-plan`, `/speckit-tasks`, `/speckit-implement`) for changes to behavior, contracts, or persisted state.
Renames, documentation fixes, and routine corrections do not need a feature spec.
Do not hand-edit Spec Kit's managed files; refresh them with `tools/specify/update-specify.ps1 -Repo`.
The constitution and the feature folders under `specs/` are authored content and are edited directly.

## Local Development and Validation

Ranger needs the .NET 10 SDK, installed Git, and PowerShell 7:

```powershell
dotnet build .\tools\ranger\Ranger.csproj
dotnet test .\tests\Ranger.Tests\Ranger.Tests.csproj
```

Clerk and the installer need PowerShell 7 and installed Git:

```powershell
pwsh -NoProfile -NonInteractive -File .\tests\Clerk.Tests.ps1
pwsh -NoProfile -File .\tests\Install-AgentKit.Tests.ps1
```

Clerk's launch-failure test starts a file that is not a valid executable.
On some Windows machines this opens an "Unsupported 16-Bit Application" dialog, and the run waits until it is dismissed.
To avoid the dialog, run the tests with Windows error dialogs suppressed:

```powershell
pwsh -NoProfile -NonInteractive -Command {
    Add-Type -Namespace Native -Name Kernel -MemberDefinition '[DllImport("kernel32.dll")] public static extern uint SetErrorMode(uint mode);'
    [void][Native.Kernel]::SetErrorMode(0x8003)
    & .\tests\Clerk.Tests.ps1
    exit $LASTEXITCODE
}
```

## Testing and Changes

Tests use disposable Git repositories and explicit temporary state; they never use the real user profile or the live AgentKit installation.
Ranger's default state root, `%LOCALAPPDATA%\AgentKit\ranger`, is real user state; pass `--state-root` with a temporary directory for manual experiments.
Update the tool README, the skill, and `docs/agentic-workflow.md` in the same change when behavior or a component's role changes.

## Operational Safety

This repository is public.
Private agents, work-specific content, runtime state, mementos, transcripts, verification evidence, and credentials stay outside it.
`Install-AgentKit.ps1` targets the real `$HOME` profile when `-HomeRoot` is omitted; run it that way only with the developer's approval.
The live agent profile may link to a different AgentKit checkout, so editing this one does not change the installed agents.

## References

- [README](README.md)
- [Constitution](.specify/memory/constitution.md)
- [Agentic workflow design and roadmap](docs/agentic-workflow.md)
- [Ranger README](tools/ranger/README.md) and [Clerk README](tools/clerk/README.md)
- [Spec Kit helpers](tools/specify/README.md)
