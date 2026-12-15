# Installer Contract: Per-User Command Bin

- Current-home installs put commands in `~/.local/bin` on every platform: a single-file Ranger binary copied there,
  and Clerk through a link on macOS/Linux or command shims on Windows.
- The install record keeps the copied Ranger's SHA-256 hash; only a file with that hash, or the former Unix launcher link, is replaced or cleared.
- Windows shims name the installer checkout by full path; a checkout path containing `%` is refused.
- Unix installation does not edit shell startup files. If the bin is absent from the installer's PATH, it prints manual guidance.
- Windows adds the command bin to the per-user PATH if needed. Existing terminals retain their previous environment.
- On Windows, `-Clear` removes the bin from PATH only if the installer added it and no other commands remain in it.
- Conflicting or uncertain command entries are not replaced, including with `-Force`.
- `-Clear` removes recognized owned commands and validated legacy blocks, leaving unrelated files and checkout contents intact.
- Legacy Windows checkout PATH entries are retained for manual review because the previous installer did not record their ownership.
- Isolated homes do not build tools or alter the real user's environment; `-WhatIf` writes nothing.
- Agent profile links still use the independently selected content root through the home alias.
