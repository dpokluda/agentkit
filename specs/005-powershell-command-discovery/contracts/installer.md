# Installer Contract: PowerShell Command Discovery

On Unix current-home installs, configure PowerShell's current-user, all-hosts profile as well as the default Bash or Zsh configuration when applicable.
PowerShell can also be the default shell.
New PowerShell sessions with profiles enabled find `ranger` and `clerk` by name.
Repeated install is idempotent and clear removes the managed block without removing tool files.
Preview and isolated-home installs do not modify current-user configuration.
Malformed managed blocks and unsafe profile paths are errors.
Sessions started with `-NoProfile` bypass the managed profile.
