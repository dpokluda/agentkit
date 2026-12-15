# Data model: Ranger slot names and capacity

No state file gains or loses a field, and no schema version changes.

## Registration (`repositories.json`)

| Field | Change |
| --- | --- |
| `name` | Unchanged. Now also refuses Windows device names before the first period. Fixed after registration. |
| `poolRoot` | Unchanged. Fixed after registration. |
| `maxSlots` | Can now be changed with `repo set`. Must stay at least the highest slot index in the catalog. |

## Slot (catalog `<repo-id>.json`)

| Field | Change |
| --- | --- |
| `index` | Unchanged: 1 to `maxSlots`, the lowest free number at acquisition. |
| `workspaceId` | Unchanged; does not include the name or path. |
| `path` | New slots: `<poolRoot>\<name>-<index>`. A recorded `<poolRoot>\slot-<NN>` path makes the catalog need attention. |

## Limit change result

Returned as `data` by `repo set`; see the [CLI contract](contracts/ranger-cli.md).

| Field | Meaning |
| --- | --- |
| `name` | The registered name. |
| `poolRoot` | The registration's pool, for confirmation. |
| `previousMaxSlots` | The limit before the command. |
| `maxSlots` | The limit after the command; equal to `previousMaxSlots` when nothing changed. |
| `highestSlot` | The highest slot index in the catalog, or 0 when the pool is empty. |
