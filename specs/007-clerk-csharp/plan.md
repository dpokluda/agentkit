# Implementation Plan: Clerk on the shared tool interface

**Branch**: `main` | **Spec Kit feature**: `007-clerk-csharp` | **Date**: 2026-12-15 | **Spec**: [Clerk on the shared tool interface](spec.md)

## Summary

Port Clerk from PowerShell to C# on .NET 10 with System.CommandLine, following Ranger's project layout and response pattern.
Keep every command, result field, error code and exit code; only the way Clerk is called changes, as listed in the [CLI contract](contracts/clerk-cli.md).
Install Clerk like Ranger, as one copied file, and remove the PowerShell Clerk, its launchers and its PowerShell tests.

## Technical Context

- **Platform and dependencies:** .NET 10, System.CommandLine 2.0.0 as in Ranger, JsonSchema.Net for memento validation, installed Git.
- **Storage:** Unchanged: mementos, drafts and evidence folders chosen by the caller; the memento schema is embedded in the binary.
- **Testing:** Light, by developer direction: a few MSTest cases through the built `clerk` entry point, for the happy path and the major refusals.
- **Scale:** One job at a time; no performance work.

## Constitution Check

[Constitution 1.2.0](../../.specify/memory/constitution.md): passed before research and after design.

1. **Preserve work:** Same lock, atomic replace, revision and identity checks; existing mementos and evidence stay readable and fingerprints unchanged.
2. **Honest evidence:** Same coverage rules; evidence is read from files, never from the caller.
3. **Human authority:** No new automation; `verify` still runs only the command it is given.
4. **Proportional simplicity:** A direct port with no shared library between Ranger and Clerk; two small tools duplicate a few lines of envelope code.
5. **Explicit contracts:** The new interface is the constitution's shared one, documented in the README and the contract in the same change.

## Complexity Tracking

| Item | Why it is needed |
| --- | --- |
| JsonSchema.Net dependency | The memento contract is a JSON Schema. PowerShell's `Test-Json` uses the same library, so validation behavior stays the same without hand-written checks. |

## Project Structure

### Documentation (this feature)

[Decisions](research.md) | [CLI contract](contracts/clerk-cli.md) | [Validation guide](quickstart.md) | [Tasks](tasks.md)

### Source Code (repository root)

- `tools/clerk/Clerk.csproj`, `Program.cs` (commands and output), `Commands.cs` (save, show, status, verify), `Records.cs` (paths, records, locking),
  `Candidate.cs` (Git fingerprint) and the embedded `memento.schema.json`.
- `tests/Clerk.Tests/`: MSTest cases that run the built tool as a process.
- Removed: `tools/clerk/clerk.ps1`, `tools/clerk/Clerk.Common.ps1`, the Unix launcher `tools/clerk/clerk`, `tests/Clerk.Tests.ps1`.
- `scripts/Install-AgentKit.ps1`: build and copy Clerk like Ranger; replace earlier Clerk launchers it recognizes.
- Documentation: Clerk README, `clerk` skill, Chief, README, `AGENTS.md`, experiment guide, roadmap.
