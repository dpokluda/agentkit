using System.Diagnostics;
using System.Text.Json;

namespace Clerk.Tests;

/// <summary>Runs the built clerk command as a process: the happy path and the major refusals of each command.</summary>
[TestClass]
public sealed class ClerkTests
{
    [TestMethod]
    public void VersionHelpAndUnknownOptionsFollowTheSharedInterface()
    {
        Assert.AreEqual(0, Run("--version").ExitCode);
        Assert.Contains("--expected-revision", Run("save", "--help").Stdout, StringComparison.Ordinal);

        var old = Run("show", "-Path", "missing.json", "--json");

        Assert.AreEqual(2, old.ExitCode);
        Assert.AreEqual("invalid_arguments", old.ErrorCode);
    }

    [TestMethod]
    public void SaveShowAndStatusRoundTripAndAnEditMakesTheHandoffStale()
    {
        using var job = Job.Create();

        var saved = Run("save", "--path", job.Memento, "--draft", job.Draft(), "--worktree", job.Worktree, "--json");
        var shown = Run("show", "--path", job.Memento, "--json");
        var current = Run("status", "--path", job.Memento, "--job", "job-1", "--json");
        File.AppendAllText(Path.Combine(job.Worktree, "tracked.txt"), "edit");
        var stale = Run("status", "--path", job.Memento, "--job", "job-1", "--json");

        Assert.AreEqual(0, saved.ExitCode);
        Assert.AreEqual(saved.Data.GetProperty("revision").GetString(), shown.Data.GetProperty("revision").GetString());
        Assert.AreEqual("current", current.Data.GetProperty("handoff").GetProperty("state").GetString());
        Assert.AreEqual("stale", stale.Data.GetProperty("handoff").GetProperty("state").GetString());
    }

    [TestMethod]
    public void SaveRefusesStaleRevisionsClerkOwnedFieldsAndInCheckoutDestinations()
    {
        using var job = Job.Create();
        Assert.AreEqual(0, Run("save", "--path", job.Memento, "--draft", job.Draft(), "--worktree", job.Worktree).ExitCode);
        var before = File.ReadAllText(job.Memento);
        var inCheckout = Path.Combine(job.Worktree, "m.json");

        var stale = Run("save", "--path", job.Memento, "--draft", job.Draft(), "--worktree", job.Worktree,
            "--expected-revision", new string('0', 64), "--json");
        var owned = Run("save", "--path", job.Memento, "--draft", job.Draft("\"savedAtUtc\": \"x\","), "--worktree", job.Worktree, "--json");
        var inside = Run("save", "--path", inCheckout, "--draft", job.Draft(), "--worktree", job.Worktree, "--json");

        Assert.AreEqual(("stale_revision", 3), (stale.ErrorCode, stale.ExitCode));
        Assert.AreEqual(("clerk_owned_field", 2), (owned.ErrorCode, owned.ExitCode));
        Assert.AreEqual(("unsafe_destination", 3), (inside.ErrorCode, inside.ExitCode));
        Assert.AreEqual(before, File.ReadAllText(job.Memento));
        Assert.IsFalse(File.Exists(inCheckout));
    }

    [TestMethod]
    public void VerifyKeepsEvidenceForPassingAndFailingCommandsWithArgumentsUnchanged()
    {
        using var job = Job.Create();
        var git = Job.GitPath();

        var passed = Run("verify", "--worktree", job.Worktree, "--evidence", Path.Combine(job.Private, "pass"), "--json", "--", git, "--version");
        var failed = Run("verify", "--worktree", job.Worktree, "--evidence", Path.Combine(job.Private, "fail"), "--json", "--", git, "log", "--bogus");

        Assert.AreEqual(0, passed.ExitCode);
        Assert.AreEqual("current", passed.Data.GetProperty("freshness").GetString());
        Assert.AreEqual(("verification_unsuccessful", 4), (failed.ErrorCode, failed.ExitCode));
        Assert.AreSequenceEqual(["log", "--bogus"], failed.Data.GetProperty("argumentList").EnumerateArray().Select(item => item.GetString()));
        Assert.IsTrue(File.Exists(Path.Combine(job.Private, "fail", "verification.json")));
    }

    private static Result Run(params string[] arguments)
    {
        var start = new ProcessStartInfo("dotnet")
        {
            UseShellExecute = false,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            CreateNoWindow = true
        };
        start.ArgumentList.Add(Path.Combine(AppContext.BaseDirectory, "Clerk.dll"));
        foreach (var argument in arguments)
        {
            start.ArgumentList.Add(argument);
        }

        using var process = Process.Start(start)!;
        var stdout = process.StandardOutput.ReadToEndAsync();
        var stderr = process.StandardError.ReadToEndAsync();
        process.WaitForExit();
        return new Result(process.ExitCode, stdout.Result, stderr.Result);
    }

    private sealed record Result(int ExitCode, string Stdout, string Stderr)
    {
        private JsonElement Envelope => JsonDocument.Parse(Stdout).RootElement;

        internal JsonElement Data => Envelope.GetProperty("data");

        internal string? ErrorCode => Envelope.GetProperty("error").ValueKind == JsonValueKind.Null
            ? null
            : Envelope.GetProperty("error").GetProperty("code").GetString();
    }

    /// <summary>A disposable Git worktree with one commit and a private folder outside it for mementos and evidence.</summary>
    private sealed class Job : IDisposable
    {
        private Job(string root)
        {
            Root = root;
            Worktree = Path.Combine(root, "work tree");
            Private = Path.Combine(root, "private");
            Memento = Path.Combine(Private, "memento.json");
        }

        internal string Root { get; }
        internal string Worktree { get; }
        internal string Private { get; }
        internal string Memento { get; }

        internal static Job Create()
        {
            var job = new Job(Path.Combine(Path.GetTempPath(), $"clerk-tests-{Guid.NewGuid():N}"));
            Directory.CreateDirectory(job.Worktree);
            Directory.CreateDirectory(job.Private);
            Git(job.Worktree, "init", "--quiet", "--initial-branch=main");
            Git(job.Worktree, "config", "core.hooksPath", Path.Combine(job.Root, "no hooks"));
            File.WriteAllText(Path.Combine(job.Worktree, "tracked.txt"), "baseline\n");
            Git(job.Worktree, "add", ".");
            Git(job.Worktree, "-c", "user.name=Test", "-c", "user.email=test@example.invalid", "-c", "commit.gpgsign=false",
                "commit", "--quiet", "-m", "Baseline");
            return job;
        }

        internal static string GitPath()
        {
            var name = OperatingSystem.IsWindows() ? "git.exe" : "git";
            return (Environment.GetEnvironmentVariable("PATH") ?? "").Split(Path.PathSeparator)
                .Select(directory => Path.Combine(directory, name))
                .First(File.Exists);
        }

        /// <summary>Writes a valid draft, optionally with extra JSON members, and returns its path.</summary>
        internal string Draft(string extra = "")
        {
            var path = Path.Combine(Private, $"draft-{Guid.NewGuid():N}.json");
            File.WriteAllText(path, $$"""
                {
                  {{extra}}
                  "jobId": "job-1",
                  "owner": "chief",
                  "assignment": { "kind": "task", "reference": "T1", "scope": "s", "authority": "a", "limits": "l" },
                  "worker": { "state": "stopped" },
                  "status": "in-progress",
                  "blockers": [],
                  "nextAction": "Continue.",
                  "note": "Test note.",
                  "checks": {}
                }
                """);
            return path;
        }

        public void Dispose()
        {
            foreach (var file in Directory.EnumerateFiles(Root, "*", SearchOption.AllDirectories))
            {
                File.SetAttributes(file, FileAttributes.Normal);
            }

            Directory.Delete(Root, recursive: true);
        }

        private static void Git(string directory, params string[] arguments)
        {
            var start = new ProcessStartInfo("git") { WorkingDirectory = directory, UseShellExecute = false, CreateNoWindow = true };
            foreach (var argument in arguments)
            {
                start.ArgumentList.Add(argument);
            }

            using var process = Process.Start(start)!;
            process.WaitForExit();
            Assert.AreEqual(0, process.ExitCode);
        }
    }
}
