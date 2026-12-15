# Implementation Plan: Ranger slot names and capacity

**Branch**: `main` | **Spec Kit feature**: `003-ranger-slots-and-capacity` | **Date**: 2026-12-14 | **Spec**: [Ranger slot names and capacity](spec.md)

**Input**: [Feature specification](spec.md)

## Summary

Name each new slot `<registered name>-<n>` inside the repository's pool, so app projects built from slots are recognizable.
Add `ranger repo set <name> --max-slots <n>` to change a registration's slot limit, refusing a limit below the highest slot in use.
Slots made under the old `slot-NN` naming are reported with a specific needs-attention message and never touched.
Everything else, including workspace IDs, leases, options and JSON shapes, stays as it is.

## Technical Context

- **Platform and dependencies:** Windows, .NET 10, System.CommandLine and installed Git, as today. No new package.
- **Storage:** The existing state root. The limit lives in `repositories.json`; slot paths in each catalog. No schema version change.
- **Scale:** One developer, a handful of repositories and slots. No performance work.
- **Testing:** Light, per the user's direction: extend the existing xUnit fixtures with a few happy-path and main-refusal cases.

## Constitution Check

[Constitution 1.1.0](../../.specify/memory/constitution.md): passed before research and after design. No exceptions.

1. **Preserve work:** Old-layout slots are reported, never renamed or moved. A limit change writes only the registry entry.
2. **Honest evidence:** The refusal names the slot that blocks a lower limit; the result reports the previous and new limit.
3. **Human authority:** Ranger changes the limit only on an explicit command; Chief runs it only when the user asks.
4. **Proportional simplicity:** One path rule and one small command. No rename, pool move, migration or new state file.
5. **Explicit contracts:** The [CLI contract](contracts/ranger-cli.md) documents the new command, result and error; the package version moves to 0.2.0.

## Project Structure

### Documentation (this feature)

[Decisions](research.md) | [Data model](data-model.md) | [CLI contract](contracts/ranger-cli.md) | [Validation guide](quickstart.md)

### Source Code (repository root)

- `tools/ranger/StateStore.cs`: the slot path rule and the old-layout message in catalog validation.
- `tools/ranger/WorkspaceManager.cs`: the reserved-name check at registration and the new limit change.
- `tools/ranger/Program.cs`: the `repo set` subcommand and its readable output.
- `tools/ranger/Models.cs`: the limit-change result.
- `tools/ranger/Ranger.csproj`: version 0.2.0.
- `tests/Ranger.Tests/`: update hard-coded `slot-01` paths and add the new cases to the existing test classes.
- Documentation: the [Ranger README](../../tools/ranger/README.md), the [skill](../../skills/ranger/SKILL.md),
  [Chief](../../agents/chief.agent.md), the [experiment guide](../../docs/run-an-experiment.md) and the [roadmap](../../docs/agentic-workflow.md).
