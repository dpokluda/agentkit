using System.Diagnostics;
using System.Text;
using AgentKit.Ranger;

namespace Ranger.Tests;

[TestClass]
public sealed class OwnershipTests
{
    [TestMethod]
    public async Task RelativePathsCaseAndJunctionAliasesResolveOnePhysicalClone()
    {
        using var fixture = await GitFixture.CreateAsync();
        var relative = await fixture.CliProcessAsync("repo", "add", "example", "--path",
            Path.GetRelativePath(fixture.Root, fixture.Repository), "--pool-root",
            Path.GetRelativePath(fixture.Root, fixture.PoolRoot), "--max-slots", "2");
        Assert.AreEqual(0, relative.ExitCode);
        var alias = Path.Combine(fixture.Root, "clone [junction alias]");
        await CreateJunctionAsync(alias, fixture.Repository);
        var repeated = await fixture.CliAsync("repo", "add", "EXAMPLE", "--path", alias.ToUpperInvariant(),
            "--pool-root", fixture.PoolRoot.ToUpperInvariant(), "--max-slots", "2");
        Assert.AreEqual(0, repeated.ExitCode);
        Assert.AreEqual(relative.Data.GetProperty("repoId").GetString(), repeated.Data.GetProperty("repoId").GetString());
        var conflict = await fixture.CliAsync("repo", "add", "other-name", "--path", alias,
            "--pool-root", Path.Combine(fixture.Root, "other pool"), "--max-slots", "1");
        Assert.AreEqual("registration_conflict", conflict.ErrorCode);
        Assert.ContainsSingle((await fixture.CliAsync("list")).Data.GetProperty("repositories").EnumerateArray());
        Directory.Delete(alias);
    }

    [TestMethod]
    public async Task ClonesOfTheSameRemoteNeverShareSlotsOrIdentity()
    {
        using var fixture = await GitFixture.CreateAsync();
        await fixture.GitAsync("remote", "add", "origin", "https://example.invalid/ranger-test.git");
        var second = Path.Combine(fixture.Root, "second [physical clone]");
        var secondPool = Path.Combine(fixture.Root, "second pool");
        await GitFixture.RunGitAsync(fixture.Root, "clone", "--quiet", "--no-hardlinks", "--no-checkout",
            "--", fixture.Repository, second);
        await GitFixture.RunGitAsync(second, "config", "core.hooksPath", Path.Combine(fixture.Root, "empty hooks"));
        await GitFixture.RunGitAsync(second, "remote", "set-url", "origin", "https://example.invalid/ranger-test.git");
        await GitFixture.RunGitAsync(second, "checkout", "--quiet", "main");
        await fixture.RegisterAsync(maxSlots: 1);
        var registration = await fixture.CliAsync("repo", "add", "second", "--path", second,
            "--pool-root", secondPool, "--max-slots", "1");
        Assert.AreEqual(0, registration.ExitCode);
        var first = await fixture.AcquireAsync("same-request", "task/one");
        var other = await fixture.CliAsync("acquire", "--repo", "second", "--base", "main",
            "--branch", "task/one", "--task", "T017", "--owner", "owner", "--request-id", "same-request");
        Assert.AreEqual(0, other.ExitCode);
        Assert.AreNotEqual(first.Data.GetProperty("repoId").GetString(), other.Data.GetProperty("repoId").GetString());
        Assert.AreNotEqual(first.Data.GetProperty("workspaceId").GetString(), other.Data.GetProperty("workspaceId").GetString());
        Assert.StartsWith(secondPool, other.Data.GetProperty("path").GetString());
        Assert.AreEqual("pool_exhausted", (await fixture.AcquireAsync("overfull", "task/overfull")).ErrorCode);
    }

    [TestMethod]
    public async Task RaisingTheLimitUnblocksAFullPoolAndLoweringBelowAUsedSlotIsRefused()
    {
        using var fixture = await GitFixture.CreateAsync();
        await fixture.RegisterAsync(maxSlots: 1);
        var first = await fixture.AcquireAsync("first", "task/first");
        var firstPath = first.Data.GetProperty("path").GetString()!;
        await File.WriteAllTextAsync(Path.Combine(firstPath, "candidate.txt"), "keep");
        var contents = WorkspaceTests.Snapshot(firstPath);
        Assert.AreEqual("pool_exhausted", (await fixture.AcquireAsync("second", "task/second")).ErrorCode);

        var raised = await fixture.CliAsync("repo", "set", "example", "--max-slots", "2");

        Assert.AreEqual(0, raised.ExitCode);
        Assert.AreEqual(1, raised.Data.GetProperty("previousMaxSlots").GetInt32());
        Assert.AreEqual(2, raised.Data.GetProperty("maxSlots").GetInt32());
        var second = await fixture.AcquireAsync("second", "task/second");
        Assert.AreEqual(Path.Combine(fixture.PoolRoot, "example-2"), second.Data.GetProperty("path").GetString());
        Assert.AreSequenceEqual(contents, WorkspaceTests.Snapshot(firstPath));

        var lowered = await fixture.CliAsync("repo", "set", "example", "--max-slots", "1");
        Assert.AreEqual("limit_below_slots", lowered.ErrorCode);
        Assert.Contains("example-2", lowered.Stderr, StringComparison.Ordinal);
        var repeated = await fixture.CliAsync("repo", "set", "example", "--max-slots", "2");
        Assert.AreEqual(0, repeated.ExitCode);
        Assert.AreEqual(2, repeated.Data.GetProperty("previousMaxSlots").GetInt32());
        Assert.AreEqual(2, repeated.Data.GetProperty("maxSlots").GetInt32());
    }

    [TestMethod]
    public async Task RecyclingAReleasedSlotKeepsItsBranchAndFreesItsNumberForTheNextJob()
    {
        using var fixture = await GitFixture.CreateAsync();
        await fixture.RegisterAsync(maxSlots: 1);
        var first = await fixture.AcquireAsync("first", "task/first");
        var path = first.Data.GetProperty("path").GetString()!;
        await File.WriteAllTextAsync(Path.Combine(path, "build.tmp"), "ignored output");
        await fixture.CliAsync("release", first.Data.GetProperty("workspaceId").GetString()!, "--lease",
            first.Data.GetProperty("leaseId").GetString()!, "--outcome", "candidate-ready");

        var recycled = await fixture.CliAsync("recycle", first.Data.GetProperty("workspaceId").GetString()!);
        var next = await fixture.AcquireAsync("second", "task/second");

        Assert.AreEqual(0, recycled.ExitCode);
        Assert.IsFalse(recycled.Data.GetProperty("branchDeleted").GetBoolean());
        Assert.AreEqual(1, recycled.Data.GetProperty("ignoredEntriesRemoved").GetInt32());
        Assert.Contains("task/first", await fixture.GitAsync("branch", "--list"));
        Assert.AreEqual(path, next.Data.GetProperty("path").GetString());
    }

    [TestMethod]
    public async Task RecyclingRefusesLeasedOrDirtySlotsUntilTheUserDiscards()
    {
        using var fixture = await GitFixture.CreateAsync();
        await fixture.RegisterAsync();
        var acquired = await fixture.AcquireAsync("first", "task/first");
        var workspace = acquired.Data.GetProperty("workspaceId").GetString()!;
        var path = acquired.Data.GetProperty("path").GetString()!;
        await File.AppendAllTextAsync(Path.Combine(path, "tracked.txt"), "candidate");

        var leased = await fixture.CliAsync("recycle", workspace);
        await fixture.CliAsync("release", workspace, "--lease", acquired.Data.GetProperty("leaseId").GetString()!, "--outcome", "stopped");
        var dirty = await fixture.CliAsync("recycle", workspace);
        var keptContent = await File.ReadAllTextAsync(Path.Combine(path, "tracked.txt"));
        var discarded = await fixture.CliAsync("recycle", workspace, "--discard");

        Assert.AreEqual("active_lease", leased.ErrorCode);
        Assert.AreEqual(("dirty_workspace", 3), (dirty.ErrorCode, dirty.ExitCode));
        Assert.EndsWith("candidate", keptContent);
        Assert.AreEqual(0, discarded.ExitCode);
        Assert.IsTrue(discarded.Data.GetProperty("branchDeleted").GetBoolean());
        Assert.IsFalse(Directory.Exists(path));
        Assert.DoesNotContain("task/first", await fixture.GitAsync("branch", "--list"));
    }

    [TestMethod]
    public async Task DetachedExternalWorktreesStayReportOnlyAndStatusParsesRenamesAndGitLocks()
    {
        using var fixture = await GitFixture.CreateAsync();
        var external = Path.Combine(fixture.Root, "external [detached checkout]");
        await fixture.GitAsync("worktree", "add", "--detach", "--", external, "main");
        await GitFixture.RunGitAsync(external, "mv", "--", "tracked.txt", "renamed [file].txt");
        await fixture.GitAsync("worktree", "lock", "--reason", "manual writer", external);
        await fixture.RegisterAsync(path: external);
        var list = await fixture.CliAsync("list");
        Assert.AreEqual(0, list.ExitCode);
        Assert.AreEqual(fixture.Repository, list.Data.GetProperty("repositories")[0].GetProperty("repositoryPath").GetString());
        var view = Assert.ContainsSingle(workspace => workspace.GetProperty("path").GetString() == external,
            list.Data.GetProperty("workspaces").EnumerateArray());
        Assert.IsTrue(view.GetProperty("detached").GetBoolean());
        Assert.IsTrue(view.GetProperty("gitLocked").GetBoolean());
        Assert.AreEqual("manual writer", view.GetProperty("lockReason").GetString());
        Assert.AreEqual(1, view.GetProperty("content").GetProperty("trackedChanges").GetInt32());
        Assert.AreEqual("renamed [file].txt", view.GetProperty("content").GetProperty("changedPaths")[0].GetString());
        var before = WorkspaceTests.Snapshot(fixture.Root);
        var refused = await fixture.CliAsync("release", view.GetProperty("workspaceId").GetString()!,
            "--lease", "not-owned", "--outcome", "stopped");
        Assert.AreEqual("external_owner", refused.ErrorCode);
        Assert.AreSequenceEqual(before, WorkspaceTests.Snapshot(fixture.Root));
    }

    [TestMethod]
    public async Task ReleasePreservesNestedRepositoriesAndIdempotencyUsesTheOriginalResolvedBase()
    {
        using var fixture = await GitFixture.CreateAsync();
        await fixture.RegisterAsync();
        var acquired = await fixture.AcquireAsync("first", "task/first");
        var slot = acquired.Data.GetProperty("path").GetString()!;
        var nested = Path.Combine(slot, "nested [repository]");
        Directory.CreateDirectory(nested);
        await GitFixture.RunGitAsync(nested, "init", "--quiet");
        await File.WriteAllTextAsync(Path.Combine(nested, "candidate.txt"), "preserve nested data");
        await File.WriteAllTextAsync(Path.Combine(fixture.Repository, "new-main.txt"), "later main revision");
        await fixture.GitAsync("add", ".");
        await fixture.GitAsync("-c", "commit.gpgsign=false", "commit", "--quiet", "-m", "Advance base");
        var retry = await fixture.AcquireAsync("first", "task/first");
        Assert.AreEqual(acquired.Data.GetProperty("baseCommit").GetString(), retry.Data.GetProperty("baseCommit").GetString());
        Assert.AreNotEqual(await fixture.GitAsync("rev-parse", "main"), retry.Data.GetProperty("baseCommit").GetString());
        var before = WorkspaceTests.Snapshot(slot);
        var release = await fixture.CliAsync("release", acquired.Data.GetProperty("workspaceId").GetString()!, "--lease",
            acquired.Data.GetProperty("leaseId").GetString()!, "--outcome", "blocked");
        Assert.AreEqual(0, release.ExitCode);
        Assert.AreSequenceEqual(before, WorkspaceTests.Snapshot(slot));
        var view = await fixture.CliAsync("inspect", acquired.Data.GetProperty("workspaceId").GetString()!);
        Assert.IsTrue(view.Data.GetProperty("content").GetProperty("untrackedEntries").GetInt32() > 0);
    }

    [TestMethod]
    [DataRow("sparse")]
    [DataRow("submodule")]
    public async Task UnsupportedRepositoryModesAreObservedButNeverAllocated(string mode)
    {
        using var fixture = await GitFixture.CreateAsync();
        if (mode == "sparse")
        {
            await fixture.GitAsync("sparse-checkout", "init", "--cone");
        }
        else
        {
            var head = await fixture.GitAsync("rev-parse", "HEAD");
            await fixture.GitAsync("update-index", "--add", "--cacheinfo", $"160000,{head},module");
            await fixture.GitAsync("-c", "commit.gpgsign=false", "commit", "--quiet", "-m", "Fixture gitlink");
        }
        await fixture.RegisterAsync();
        var before = WorkspaceTests.Snapshot(fixture.Root);
        var result = await fixture.AcquireAsync("unsupported", "task/unsupported");
        Assert.AreEqual("unsupported_repository_mode", result.ErrorCode);
        Assert.AreEqual(3, result.ExitCode);
        var inventory = await fixture.CliAsync("list");
        Assert.AreEqual(0, inventory.ExitCode);
        if (mode == "sparse")
        {
            Assert.IsTrue(inventory.Data.GetProperty("workspaces")[0].GetProperty("sparseCheckout").GetBoolean());
        }
        Assert.AreSequenceEqual(before, WorkspaceTests.Snapshot(fixture.Root));
    }

    [TestMethod]
    public async Task InProgressGitOperationsAreReportedAndBlockAllocation()
    {
        using var fixture = await GitFixture.CreateAsync();
        await fixture.GitAsync("checkout", "--quiet", "-b", "side");
        await File.WriteAllTextAsync(Path.Combine(fixture.Repository, "side.txt"), "side");
        await fixture.GitAsync("add", ".");
        await fixture.GitAsync("-c", "commit.gpgsign=false", "commit", "--quiet", "-m", "Side change");
        await fixture.GitAsync("checkout", "--quiet", "main");
        await File.WriteAllTextAsync(Path.Combine(fixture.Repository, "main.txt"), "main");
        await fixture.GitAsync("add", ".");
        await fixture.GitAsync("-c", "commit.gpgsign=false", "commit", "--quiet", "-m", "Main change");
        await fixture.GitAsync("-c", "commit.gpgsign=false", "merge", "--no-commit", "--no-ff", "side");
        await fixture.RegisterAsync();
        var before = WorkspaceTests.Snapshot(fixture.Root);
        var list = await fixture.CliAsync("list");
        Assert.Contains(operation => operation.GetString() == "MERGE_HEAD",
            list.Data.GetProperty("workspaces")[0].GetProperty("inProgressOperations").EnumerateArray());
        Assert.AreEqual("state_needs_attention", (await fixture.AcquireAsync("blocked", "task/blocked")).ErrorCode);
        Assert.AreSequenceEqual(before, WorkspaceTests.Snapshot(fixture.Root));
    }

    [TestMethod]
    public async Task InventoryDoesNotRunAConfiguredFsmonitorHook()
    {
        using var fixture = await GitFixture.CreateAsync();
        var hook = Path.Combine(fixture.Root, "fsmonitor hook");
        await File.WriteAllTextAsync(hook, "#!/bin/sh\nprintf invoked > fsmonitor-invoked.txt\nexit 1\n", new UTF8Encoding(false));
        await fixture.GitAsync("config", "core.fsmonitor", hook);
        await fixture.RegisterAsync();
        var before = WorkspaceTests.Snapshot(fixture.Root);
        var inventory = await fixture.CliAsync("list");
        Assert.AreEqual(0, inventory.ExitCode);
        Assert.IsFalse(File.Exists(Path.Combine(fixture.Repository, "fsmonitor-invoked.txt")));
        Assert.AreSequenceEqual(before, WorkspaceTests.Snapshot(fixture.Root));
    }

    private static async Task CreateJunctionAsync(string path, string target)
    {
        var script = "$ErrorActionPreference = 'Stop'; New-Item -ItemType Junction -Path '"
            + path.Replace("'", "''", StringComparison.Ordinal) + "' -Target '"
            + target.Replace("'", "''", StringComparison.Ordinal) + "' | Out-Null";
        using var process = new Process();
        process.StartInfo = new ProcessStartInfo("pwsh")
        {
            UseShellExecute = false,
            RedirectStandardError = true,
            RedirectStandardOutput = true,
            CreateNoWindow = true
        };
        foreach (var argument in new[] { "-NoProfile", "-NonInteractive", "-EncodedCommand",
            Convert.ToBase64String(Encoding.Unicode.GetBytes(script)) })
        {
            process.StartInfo.ArgumentList.Add(argument);
        }
        process.Start();
        var output = process.StandardOutput.ReadToEndAsync();
        var error = process.StandardError.ReadToEndAsync();
        using var timeout = new CancellationTokenSource(TimeSpan.FromSeconds(15));
        try
        {
            await process.WaitForExitAsync(timeout.Token);
        }
        catch (OperationCanceledException)
        {
            process.Kill(entireProcessTree: true);
            await process.WaitForExitAsync();
            throw;
        }
        Assert.IsTrue(process.ExitCode == 0, await output + await error);
    }
}
