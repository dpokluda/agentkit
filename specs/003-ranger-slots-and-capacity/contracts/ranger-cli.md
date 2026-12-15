# CLI contract changes: Ranger 0.2.0

Every other command, option, exit code and result shape is unchanged.

## Slot paths

`acquire`, `list`, `inspect` and `release` report new slots at `<poolRoot>\<name>-<index>`, such as `E:\ranger\agentkit\agentkit-1`.

## `ranger repo set`

```text
ranger repo set <name> --max-slots <positive-int> [--state-root <directory>] [--json]
```

Success, exit 0:

```json
{
  "ok": true,
  "data": {
    "name": "agentkit",
    "poolRoot": "E:\\ranger\\agentkit",
    "previousMaxSlots": 5,
    "maxSlots": 10,
    "highestSlot": 5
  },
  "error": null,
  "warnings": [],
  "schemaVersion": 1
}
```

When the limit is already the requested value, the result is the same shape with equal limits and nothing is written.
Readable output prints the repository, pool and the previous and new limit.

| Error code | Exit | When |
| --- | --- | --- |
| `invalid_arguments` | 2 | Missing or non-positive `--max-slots`. |
| `repo_not_found` | 2 | No registration has that name. |
| `limit_below_slots` | 3 | The limit is lower than the highest slot index in use; the message names that slot's path. |
| `state_busy` | 3 | Another mutation holds the state lock. |
| `state_needs_attention` | 4 | The registry, catalog or pool needs attention, including slots in the old layout. |

## Registration names

`repo add` also refuses names whose part before the first period is a Windows device name
(`con`, `prn`, `aux`, `nul`, `com1`-`com9`, `lpt1`-`lpt9`), with `invalid_arguments` and exit 2.

## Old-layout catalogs

A catalog with a slot at `<poolRoot>\slot-<NN>` fails every command that reads it with `state_needs_attention`.
The message says the slot uses the layout from before Ranger 0.2.0, and that registering again with a new, empty pool is the way forward.
No file in the old pool is changed.
