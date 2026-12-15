using System.Diagnostics;
using System.Text.Json;
using AgentKit.Ranger;

namespace Ranger.Tests;

[TestClass]
public sealed class CommandBoundaryTests
{
    [TestMethod]
    public async Task MissingGitProducesVersionedJsonAndNoStateOrCheckoutWrites()
    {
        using var fixture = await GitFixture.CreateAsync();
        using var process = fixture.CreateCli("repo", "add", "example", "--path", fixture.Repository,
            "--pool-root", fixture.PoolRoot, "--max-slots", "1");
        process.StartInfo.Environment["PATH"] = "";
        process.Start();
        var result = await GitFixture.ReadCliAsync(process);
        Assert.AreEqual(4, result.ExitCode);
        Assert.AreEqual("cannot_verify", result.ErrorCode);
        Assert.AreEqual(1, result.Json.RootElement.GetProperty("schemaVersion").GetInt32());
        Assert.IsNotEmpty(result.Stderr);
        Assert.IsFalse(Directory.Exists(fixture.StateRoot));
        Assert.IsFalse(Directory.Exists(fixture.PoolRoot));
    }

    [TestMethod]
    public async Task InheritedGitEnvironmentCannotRedirectCloneOrIndexIdentity()
    {
        using var fixture = await GitFixture.CreateAsync();
        var foreignIndex = Path.Combine(fixture.Root, "foreign index");
        using var process = fixture.CreateCli("repo", "add", "example", "--path", fixture.Repository,
            "--pool-root", fixture.PoolRoot, "--max-slots", "1");
        process.StartInfo.Environment["GIT_DIR"] = Path.Combine(fixture.Root, "not a git directory");
        process.StartInfo.Environment["GIT_WORK_TREE"] = fixture.Root;
        process.StartInfo.Environment["GIT_INDEX_FILE"] = foreignIndex;
        process.StartInfo.Environment["GIT_CONFIG_COUNT"] = "1";
        process.StartInfo.Environment["GIT_CONFIG_KEY_0"] = "core.bare";
        process.StartInfo.Environment["GIT_CONFIG_VALUE_0"] = "true";
        process.Start();
        var result = await GitFixture.ReadCliAsync(process);
        Assert.AreEqual(0, result.ExitCode);
        Assert.AreEqual(fixture.Repository, result.Data.GetProperty("repositoryPath").GetString());
        Assert.IsFalse(File.Exists(foreignIndex));
    }

    [TestMethod]
    [DataRow("catalog")]
    [DataRow("index")]
    public async Task InaccessibleObservationsStayUnknownRatherThanClean(string inaccessible)
    {
        using var fixture = await GitFixture.CreateAsync();
        await fixture.RegisterAsync();
        var candidate = await fixture.AcquireAsync("first", "task/first");
        var candidatePath = candidate.Data.GetProperty("path").GetString()!;
        await File.WriteAllTextAsync(Path.Combine(candidatePath, "keep.txt"), "candidate");
        var candidateBefore = WorkspaceTests.Snapshot(candidatePath);
        var lockedPath = inaccessible == "catalog" ? fixture.CatalogPath
            : Path.Combine(fixture.Repository, ".git", "index");
        using (var denied = new FileStream(lockedPath, FileMode.Open, FileAccess.Read, FileShare.None))
        {
            var list = await fixture.CliAsync("list");
            Assert.AreEqual(4, list.ExitCode);
            Assert.IsFalse(list.Json.RootElement.GetProperty("ok").GetBoolean());
            Assert.IsNotEmpty(list.Stderr);
            var primary = Assert.ContainsSingle(item => item.GetProperty("isPrimary").GetBoolean(), list.Data.GetProperty("workspaces").EnumerateArray());
            if (inaccessible == "index")
            {
                Assert.AreEqual(JsonValueKind.Null, primary.GetProperty("content").ValueKind);
            }
            else
            {
                foreach (var item in list.Data.GetProperty("workspaces").EnumerateArray())
                {
                    Assert.AreEqual("unknown", item.GetProperty("ownership").GetString());
                }
                Assert.AreEqual("state_needs_attention", (await fixture.AcquireAsync("second", "task/second")).ErrorCode);
            }
            Assert.AreSequenceEqual(candidateBefore, WorkspaceTests.Snapshot(candidatePath));
        }
        Assert.AreEqual(0, (await fixture.CliAsync("list")).ExitCode);
    }

    [TestMethod]
    [DataRow("cleanup")]
    [DataRow("recycle")]
    [DataRow("remove")]
    public async Task DeferredMutationsAreRejectedWithoutCreatingRuntimeState(string command)
    {
        using var fixture = await GitFixture.CreateAsync();
        var before = WorkspaceTests.Snapshot(fixture.Root);
        var result = await fixture.CliAsync(command, "--yes");
        Assert.AreEqual(2, result.ExitCode);
        Assert.AreEqual("invalid_arguments", result.ErrorCode);
        Assert.AreSequenceEqual(before, WorkspaceTests.Snapshot(fixture.Root));
        Assert.IsFalse(Directory.Exists(fixture.StateRoot));
    }

    [TestMethod]
    [DataRow("0")]
    [DataRow("-1")]
    public async Task PoolCapacityMustBeExplicitlyPositive(string capacity)
    {
        using var fixture = await GitFixture.CreateAsync();
        var result = await fixture.CliAsync("repo", "add", "example", "--path", fixture.Repository,
            "--pool-root", fixture.PoolRoot, "--max-slots", capacity);
        Assert.AreEqual(2, result.ExitCode);
        Assert.IsFalse(Directory.Exists(fixture.StateRoot));
        var missing = await fixture.CliAsync("repo", "add", "example", "--path", fixture.Repository,
            "--pool-root", fixture.PoolRoot);
        Assert.AreEqual(2, missing.ExitCode);
        Assert.IsFalse(Directory.Exists(fixture.StateRoot));
    }

    [TestMethod]
    public async Task HumanOutputIsReadableAndWarningsStayOnStderr()
    {
        using var fixture = await GitFixture.CreateAsync();
        await fixture.RegisterAsync();
        var allocation = await fixture.AcquireAsync("human", "task/human");
        using var stdout = new StringWriter();
        using var stderr = new StringWriter();
        var exit = await Program.RunAsync(["inspect", allocation.Data.GetProperty("workspaceId").GetString()!,
            "--state-root", fixture.StateRoot], stdout, stderr);
        Assert.AreEqual(0, exit);
        Assert.Contains("Lease", stdout.ToString(), StringComparison.OrdinalIgnoreCase);
        Assert.Contains(fixture.PoolRoot, stdout.ToString(), StringComparison.Ordinal);
        Assert.DoesNotContain("warning [", stdout.ToString(), StringComparison.Ordinal);
        Assert.Contains("activity_unknown", stderr.ToString(), StringComparison.Ordinal);
        Assert.Contains("cleanup_deferred", stderr.ToString(), StringComparison.Ordinal);
    }

    [TestMethod]
    public async Task ContendedMutationLockHasABoundedWaitAndDoesNotAllocate()
    {
        using var fixture = await GitFixture.CreateAsync();
        await fixture.RegisterAsync();
        var before = WorkspaceTests.Snapshot(fixture.Root);
        CliOutput result;
        var timer = Stopwatch.StartNew();
        using (var held = new FileStream(Path.Combine(fixture.StateRoot, "mutation.lock"),
            FileMode.Open, FileAccess.ReadWrite, FileShare.None))
        {
            result = await fixture.AcquireAsync("contended", "task/contended");
        }
        Assert.AreEqual(3, result.ExitCode);
        Assert.AreEqual("state_busy", result.ErrorCode);
        Assert.IsInRange(TimeSpan.FromSeconds(9), TimeSpan.FromSeconds(20), timer.Elapsed);
        Assert.AreSequenceEqual(before, WorkspaceTests.Snapshot(fixture.Root));
    }
}
