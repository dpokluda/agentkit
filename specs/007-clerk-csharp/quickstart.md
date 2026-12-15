# Validation guide: Clerk on the shared tool interface

```powershell
dotnet test .\tests\Clerk.Tests\Clerk.Tests.csproj
dotnet run --project .\tools\clerk\Clerk.csproj -- --version
dotnet run --project .\tools\clerk\Clerk.csproj -- show --help
```

Fingerprint compatibility: before the PowerShell Clerk is removed, save a memento with it for a temporary worktree,
then run `clerk status --path <memento> --job <job> --json` with the C# Clerk. The handoff state must be `current`.

Installer: run the private or public installer with `-Force -WhatIf` and confirm it plans one `clerk` copy in `~/.local/bin` and removes the earlier launchers.
