# CLI contract: Clerk 0.1.0

Commands, result fields, error codes and exit codes are unchanged from the [Clerk commands contract](../../002-clerk-commands/contracts/clerk-cli.md).
Only the way Clerk is called changes.

```text
clerk save   --path <memento.json> --draft <draft.json> --worktree <dir> [--expected-revision <sha256>] [--json]
clerk show   --path <memento.json> [--json]
clerk status --path <memento.json> --job <job-id> [--json]
clerk verify --worktree <dir> --evidence <new dir> [--json] -- <absolute executable> [arguments...]
clerk --help | --version
```

| Before | After |
| --- | --- |
| `clerk save -Path p` | `clerk save --path p` |
| `-Draft`, `-Worktree`, `-Job`, `-Evidence` | `--draft`, `--worktree`, `--job`, `--evidence` |
| `-ExpectedRevision` | `--expected-revision` |
| `-Executable e -ArgumentList a, b` | `-- e a b` |
| `-Json` | `--json` |

Unknown commands or options, and a missing required option, are `invalid_arguments` with exit code 2.
With `--json` the envelope is unchanged: `{ "schemaVersion": 1, "ok", "data", "error": { "code", "message" }, "warnings": [ { "code", "message" } ] }`.
