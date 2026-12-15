# Data Model: Per-User Command Bin

## Installed command entry

- **Location**: Platform-specific per-user bin directory.
- **Target**: The checkout running the installer, independent of the content root.
- **Ownership**: Recognize only installer-owned entries; preserve unrelated files or uncertain links.
- **Lifecycle**: Install creates entries, repeat install is idempotent, clear removes owned entries without deleting targets.

## Legacy PATH block

- **Location**: Existing supported shell startup files.
- **Validation**: Markers are absent or a single ordered pair on separate lines.
- **Lifecycle**: Install leaves them unchanged; clear removes validated blocks.
