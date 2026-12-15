using System.ComponentModel;
using System.Diagnostics;
using System.Security.Cryptography;
using System.Text;
using System.Text.Encodings.Web;
using System.Text.Json;
using System.Text.Json.Nodes;
using System.Text.RegularExpressions;

namespace AgentKit.Clerk;

/// <summary>
/// Fingerprints the exact local Git candidate: HEAD, branch, index entries, tracked file bytes and non-ignored untracked file bytes.
/// Unknown or unsupported observations return reasons, not a clean claim. This is not an atomic snapshot or a writer lock.
/// </summary>
internal static class Candidate
{
    private static readonly JsonWriterOptions CompactWriter = new() { Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping };

    internal static string? Fingerprint(JsonNode? observation)
    {
        return observation is JsonObject candidate && (string?)candidate["state"] == "observed" ? (string?)candidate["fingerprint"] : null;
    }

    internal static JsonObject Observe(string worktree)
    {
        var candidate = new JsonObject
        {
            ["state"] = "unknown",
            ["observedAtUtc"] = DateTimeOffset.UtcNow.ToString("o"),
            ["worktree"] = worktree,
            ["repository"] = null,
            ["head"] = null,
            ["branch"] = null,
            ["fingerprint"] = null,
            ["indexSha256"] = null,
            ["trackedFileCount"] = null,
            ["untrackedFileCount"] = null,
            ["coverage"] = "Git HEAD, branch, index entries, tracked file bytes and non-ignored untracked file bytes",
            ["limitations"] = new JsonArray(
                "Ignored files, timestamps, permissions, external dependencies and environment are not fingerprinted.",
                "Snapshots are observations, not a filesystem lock; stop concurrent writers before capture or verification."),
            ["reasons"] = new JsonArray()
        };

        try
        {
            var linkChecked = new HashSet<string>(StringComparer.Ordinal);
            AssertUnlinked(worktree, linkChecked);
            if (!Directory.Exists(worktree))
            {
                throw new InvalidOperationException($"Worktree directory is unavailable: '{worktree}'.");
            }

            // Bind coverage to this top-level checkout and physical clone, not just a branch or remote name.
            var root = Path.GetFullPath(LocalPath(Git(worktree, "rev-parse", "--show-toplevel").Trim()));
            if (!Records.SamePath(root, worktree))
            {
                throw new InvalidOperationException($"Worktree must be the Git top-level directory for candidate coverage; observed '{root}'.");
            }

            var common = LocalPath(Git(worktree, "rev-parse", "--git-common-dir").Trim());
            if (!Path.IsPathRooted(common))
            {
                common = Path.Combine(worktree, common);
            }

            var repository = Path.GetFullPath(common);
            candidate["repository"] = repository;
            AssertUnlinked(repository, linkChecked);

            var head = Git(worktree, "rev-parse", "--verify", "HEAD").Trim();
            candidate["head"] = head;
            var branch = Git(worktree, [0, 1], "symbolic-ref", "--quiet", "--short", "HEAD").Trim();
            string? branchValue = branch.Length > 0 ? branch : null;
            candidate["branch"] = branchValue;

            if (Git(worktree, [0, 1], "config", "--bool", "core.sparseCheckout").Trim() == "true")
            {
                throw new InvalidOperationException("Sparse checkouts are not covered by this candidate helper.");
            }

            // Hash index entries, not short-status text: staged content can change while the worktree bytes stay identical.
            var index = Git(worktree, "ls-files", "--stage", "-z");
            var untracked = Git(worktree, "ls-files", "--others", "--exclude-standard", "-z");
            var tracked = new List<string>();
            foreach (var entry in index.Split('\0', StringSplitOptions.RemoveEmptyEntries))
            {
                var match = Regex.Match(entry, @"(?s)^(?<mode>[0-9]{6}) [0-9a-f]+ (?<stage>[0-3])\t(?<path>.*)$");
                if (!match.Success)
                {
                    throw new InvalidOperationException("Git returned an unsupported index entry.");
                }

                if (match.Groups["mode"].Value is "160000" or "040000" || match.Groups["stage"].Value != "0")
                {
                    throw new InvalidOperationException("Submodule, sparse-index and unmerged index entries are not covered by this candidate helper.");
                }

                tracked.Add(match.Groups["path"].Value);
            }

            var untrackedPaths = untracked.Split('\0', StringSplitOptions.RemoveEmptyEntries);
            var indexSha256 = Records.TextHash(index);
            candidate["indexSha256"] = indexSha256;
            var basis = FingerprintBasis(worktree, root, repository, head, branchValue, indexSha256, tracked.Concat(untrackedPaths), linkChecked);

            candidate["fingerprint"] = Records.TextHash(basis);
            candidate["trackedFileCount"] = tracked.Count;
            candidate["untrackedFileCount"] = untrackedPaths.Length;
            candidate["state"] = "observed";
        }
        catch (Exception exception)
        {
            candidate["state"] = "unknown";
            candidate["fingerprint"] = null;
            candidate["reasons"] = new JsonArray(exception.Message);
        }

        return candidate;
    }

    // The basis must stay byte-for-byte identical to the format earlier Clerk versions hashed, or saved fingerprints would look stale.
    // It covers file bytes and absence markers, so edits, additions and deletions all change the fingerprint.
    private static string FingerprintBasis(string worktree, string root, string repository, string head, string? branch,
        string indexSha256, IEnumerable<string> paths, HashSet<string> linkChecked)
    {
        using var buffer = new MemoryStream();
        using (var writer = new Utf8JsonWriter(buffer, CompactWriter))
        {
            writer.WriteStartObject();
            writer.WriteString("worktree", OperatingSystem.IsWindows() ? root.ToUpperInvariant() : root);
            writer.WriteString("repository", OperatingSystem.IsWindows() ? repository.ToUpperInvariant() : repository);
            writer.WriteString("head", head);
            writer.WriteString("branch", branch);
            writer.WriteString("indexSha256", indexSha256);
            writer.WriteStartArray("files");
            foreach (var relative in paths)
            {
                var filePath = Path.Combine(worktree, LocalPath(relative));
                AssertUnlinked(filePath, linkChecked);
                if (Directory.Exists(filePath))
                {
                    throw new InvalidOperationException($"Nested repositories or directory entries are not covered: '{relative}'.");
                }

                var present = File.Exists(filePath);
                writer.WriteStartObject();
                writer.WriteString("path", relative);
                writer.WriteBoolean("present", present);
                if (present)
                {
                    using var stream = File.OpenRead(filePath);
                    writer.WriteString("sha256", Convert.ToHexString(SHA256.HashData(stream)));
                }
                else
                {
                    writer.WriteNull("sha256");
                }

                writer.WriteEndObject();
            }

            writer.WriteEndArray();
            writer.WriteEndObject();
        }

        return Encoding.UTF8.GetString(buffer.ToArray());
    }

    private static string LocalPath(string path)
    {
        return OperatingSystem.IsWindows() ? path.Replace('/', '\\') : path;
    }

    // Every ancestor is checked once per observation, so a link anywhere above a file cannot redirect the fingerprint.
    private static void AssertUnlinked(string path, HashSet<string> checkedPaths)
    {
        for (var current = path; !string.IsNullOrEmpty(current); current = Path.GetDirectoryName(current))
        {
            if (!checkedPaths.Add(current))
            {
                return;
            }

            if (Records.Exists(current) && File.GetAttributes(current).HasFlag(FileAttributes.ReparsePoint))
            {
                throw new InvalidOperationException($"Linked paths are not supported here: '{current}'. Use the direct filesystem path.");
            }
        }
    }

    private static string Git(string worktree, params string[] arguments)
    {
        return Git(worktree, [0], arguments);
    }

    /// <summary>Runs read-only Git with literal arguments and isolated Git settings.</summary>
    private static string Git(string worktree, int[] allowedExitCodes, params string[] arguments)
    {
        var start = new ProcessStartInfo("git")
        {
            WorkingDirectory = worktree,
            UseShellExecute = false,
            CreateNoWindow = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true,
            StandardOutputEncoding = Encoding.UTF8
        };

        // An inherited alternate index or repository must not hide the actual job's candidate.
        foreach (var key in start.Environment.Keys.Where(key => key.StartsWith("GIT_", StringComparison.OrdinalIgnoreCase)).ToArray())
        {
            start.Environment.Remove(key);
        }

        start.Environment["GIT_TERMINAL_PROMPT"] = "0";
        start.Environment["GCM_INTERACTIVE"] = "Never";
        start.Environment["GIT_NO_LAZY_FETCH"] = "1";
        foreach (var argument in new[] { "--no-optional-locks", "--no-pager", "-c", "core.fsmonitor=false",
            "-c", "core.untrackedCache=false", "-C", worktree }.Concat(arguments))
        {
            start.ArgumentList.Add(argument);
        }

        using var process = new Process { StartInfo = start };
        try
        {
            process.Start();
        }
        catch (Win32Exception)
        {
            throw new InvalidOperationException("Git executable is unavailable; candidate freshness is unknown.");
        }

        var output = process.StandardOutput.ReadToEndAsync();
        var error = process.StandardError.ReadToEndAsync();
        process.WaitForExit();
        if (!allowedExitCodes.Contains(process.ExitCode))
        {
            throw new InvalidOperationException(
                $"Git {string.Join(" ", arguments)} failed with exit code {process.ExitCode}: {error.GetAwaiter().GetResult().Trim()}");
        }

        return output.GetAwaiter().GetResult();
    }
}
