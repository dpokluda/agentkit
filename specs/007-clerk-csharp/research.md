# Decisions: Clerk on the shared tool interface

## Same behavior, new entry point

- **Decision:** Port each PowerShell function to C# one to one, keeping messages, error codes, exit codes and result fields.
- **Rationale:** Chief and saved jobs depend on the contract; the spec changes only how Clerk is called.

## Fingerprint compatibility

- **Decision:** Build the fingerprint basis exactly as before: the same fields in the same order, compact JSON with only quotes, backslashes
  and control characters escaped, then SHA-256 of its UTF-8 bytes in uppercase hex.
- **Rationale:** A different byte layout would make every saved memento and evidence file look stale.
  The port is checked by fingerprinting the same worktree with both implementations.

## Memento schema

- **Decision:** Validate with JsonSchema.Net, the library behind PowerShell's `Test-Json`, and embed `memento.schema.json` in the binary.
- **Rationale:** The same library keeps validation behavior; embedding keeps Clerk a single copied file. The schema file stays the source of truth.

## `verify` arguments

- **Decision:** `clerk verify --worktree <dir> --evidence <dir> -- <executable> [arguments...]`. Everything after `--` is passed as given.
  Response-file expansion (`@file`) is turned off so arguments are never rewritten.
- **Rationale:** A command's own arguments often start with dashes; `--` is the standard way to pass them through.

## Destination checks

- **Decision:** Keep the existing rules except "outside the AgentKit source checkout", which relied on the script's location.
  The rule that every destination is outside any Git checkout already covers it.
- **Rationale:** A copied binary has no source checkout to compare with.

## Version

- **Decision:** Clerk 0.1.0, reported by `--version` like Ranger.
