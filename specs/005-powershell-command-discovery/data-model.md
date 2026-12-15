# Data Model: PowerShell Command Discovery

## Managed profile block

- **Location**: PowerShell's current-user, all-hosts profile for the current home.
- **Content**: A uniquely marked block containing the tool directories and PATH update.
- **Validation**: Markers are absent or a single ordered pair on separate lines.
- **Lifecycle**: Install creates or replaces the block; clear removes it and preserves unrelated content.
