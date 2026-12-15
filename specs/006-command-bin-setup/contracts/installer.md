# Installer Contract: Per-User Command Bin

- Current-home installs expose checkout-backed commands in `~/.local/bin` on macOS/Linux or `%LOCALAPPDATA%/Programs/AgentKit/bin` on Windows.
- Unix installation does not edit shell startup files. If the bin is absent from the installer's PATH, it prints manual guidance.
- Windows adds the command bin to the per-user PATH. Existing terminals retain their previous environment.
- Conflicting or uncertain command entries are not replaced, including with `-Force`.
- `-Clear` removes recognized owned commands and validated legacy blocks, leaving unrelated files and checkout contents intact.
- Legacy Windows checkout PATH entries are retained for manual review because the previous installer did not record their ownership.
- Isolated homes do not build tools or alter the real user's environment; `-WhatIf` writes nothing.
- Agent profile links still use the independently selected content root through the home alias.
