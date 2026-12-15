# Validation guide: Close an experiment and recycle its slots

```powershell
dotnet test .\tests\Ranger.Tests\Ranger.Tests.csproj
```

Expected: all tests pass, including recycling a clean slot and reusing its folder, and the refusals for a leased slot and uncommitted changes.

End to end: run a two-candidate Chief experiment, answer the close-out form with one accepted and one discarded job,
then confirm with `ranger list` that both slots are gone from the inventory and with `git branch` that only the accepted branch remains.
