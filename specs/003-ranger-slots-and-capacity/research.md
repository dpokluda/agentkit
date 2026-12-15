# Decisions: Ranger slot names and capacity

## Slot path

- **Decision:** A slot's path is `<pool>\<registered name>-<index>`, using the name exactly as registered and an unpadded index.
  The path stays derived from the registration, as today, so catalog validation keeps comparing each recorded path with the rule.
- **Rationale:** One rule, one place, and the existing check that a recorded path matches its slot still protects against edited catalogs.
- **Alternatives considered:** Storing a naming scheme per registration to keep old pools working; rejected because no old pools exist to keep.

## Old-layout slots

- **Decision:** While validating a catalog, a slot whose recorded path is the old `slot-NN` path fails with `state_needs_attention`
  and a message that names the old layout and the recovery: register again with a new, empty pool.
- **Rationale:** Every command already reads the catalog first, so `list`, `inspect`, `doctor`, `acquire` and `repo set` all stop without touching files.
- **Alternatives considered:** Renaming old slot folders automatically; rejected because they may hold unreviewed candidates.

## Valid names

- **Decision:** Keep the existing name pattern and also refuse names whose part before the first period is a Windows device name,
  such as `con`, `nul`, `com1` or `lpt1`, with `invalid_arguments`.
- **Rationale:** Slot folders always end in `-<digits>`, so the existing pattern already rules out trailing periods and spaces.
  Device names followed by a period, such as `nul.x-1`, are the remaining way a registered name could produce an unusable folder.
- **Alternatives considered:** A full Windows file-name validator; more than the remaining risk needs.

## Limit change

- **Decision:** Add `repo set <name> --max-slots <n>`. Under the state lock, read the registry, the catalog and the pool check,
  refuse a limit below the highest slot index in the catalog with `limit_below_slots` (exit 3), and otherwise replace only the registry entry.
  Every cataloged slot counts, including `creating` and `needs-attention` ones, because each one occupies its index.
  The same limit succeeds without a write.
- **Rationale:** Catalog validation already refuses a slot index above the limit, so the refusal keeps state valid by construction.
  Requiring a clean pool check matches the spec: a repository that needs attention is resolved first.
- **Alternatives considered:** Counting only leased slots; rejected because retained candidates still occupy their numbers.

## Version

- **Decision:** Version 0.2.0. Slot paths and the command set change, and the installer publishes from source, so nothing else needs updating.
