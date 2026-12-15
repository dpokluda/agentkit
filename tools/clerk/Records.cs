using System.Security.Cryptography;
using System.Text;
using System.Text.Encodings.Web;
using System.Text.Json;
using System.Text.Json.Nodes;
using Json.Schema;

namespace AgentKit.Clerk;

/// <summary>An expected refusal or failure carrying its contract code, process exit code and optional result data.</summary>
internal sealed class ClerkException(string code, string message, int exitCode, JsonNode? data = null) : Exception(message)
{
    internal string Code { get; } = code;
    internal int ExitCode { get; } = exitCode;
    internal JsonNode? Result { get; } = data;
}

/// <summary>A record read from disk: a version 2 memento or a version 1 legacy checkpoint, with its file revision.</summary>
internal sealed record StoredRecord(bool Legacy, JsonObject Record, string Revision);

/// <summary>
/// Path, record, lock and write helpers shared by the commands.
/// They do not discover jobs, run project checks or authorize writes.
/// </summary>
internal static class Records
{
    internal static readonly StringComparison PathComparison =
        OperatingSystem.IsWindows() ? StringComparison.OrdinalIgnoreCase : StringComparison.Ordinal;

    // Escape only what JSON requires, as PowerShell's ConvertTo-Json does, so paths and text stay readable and fingerprints stay stable.
    internal static readonly JsonSerializerOptions Indented = new()
    {
        WriteIndented = true,
        Encoder = JavaScriptEncoder.UnsafeRelaxedJsonEscaping
    };

    private static readonly Lazy<JsonSchema> MementoSchema = new(LoadSchema);

    /// <summary>Runs one step and reports a plain failure under the given contract code; coded errors pass through.</summary>
    internal static T Step<T>(string code, int exitCode, Func<T> step)
    {
        try
        {
            return step();
        }
        catch (Exception exception) when (exception is not ClerkException)
        {
            throw new ClerkException(code, exception.Message, exitCode);
        }
    }

    internal static void Step(string code, int exitCode, Action step)
    {
        Step(code, exitCode, () =>
        {
            step();
            return true;
        });
    }

    internal static string ResolvePath(string? value, string name)
    {
        if (string.IsNullOrWhiteSpace(value))
        {
            throw new InvalidOperationException($"{name} is required; no default destination or worktree is selected.");
        }

        var full = Path.GetFullPath(value);
        if (full.Length > (Path.GetPathRoot(full)?.Length ?? 0))
        {
            full = full.TrimEnd('\\', '/');
        }

        return full;
    }

    internal static bool SamePath(string? left, string? right)
    {
        if (left is null || right is null)
        {
            return false;
        }

        return left.TrimEnd('\\', '/').Equals(right.TrimEnd('\\', '/'), PathComparison);
    }

    internal static bool Exists(string path)
    {
        return File.Exists(path) || Directory.Exists(path);
    }

    internal static string Revision(string path)
    {
        using var stream = File.OpenRead(path);
        return Convert.ToHexString(SHA256.HashData(stream));
    }

    internal static string TextHash(string text)
    {
        return Convert.ToHexString(SHA256.HashData(Encoding.UTF8.GetBytes(text)));
    }

    internal static JsonNode? ParseJson(string text)
    {
        return JsonNode.Parse(text, documentOptions: new JsonDocumentOptions { AllowTrailingCommas = false });
    }

    internal static string Serialize(JsonNode? node)
    {
        return node is null ? "null" : node.ToJsonString(Indented);
    }

    /// <summary>Validates a complete memento against the version 2 schema and returns the reasons it fails, or an empty list.</summary>
    internal static IReadOnlyList<string> MementoProblems(string json)
    {
        using var document = JsonDocument.Parse(json);
        var result = MementoSchema.Value.Evaluate(document.RootElement, new EvaluationOptions { OutputFormat = OutputFormat.List });
        if (result.IsValid)
        {
            return [];
        }

        var problems = new List<string>();
        foreach (var detail in result.Details ?? [])
        {
            foreach (var error in detail.Errors ?? new Dictionary<string, string>())
            {
                problems.Add($"{detail.InstanceLocation}: {error.Value}");
            }
        }

        return problems.Count > 0 ? problems : ["The record does not match the memento schema."];
    }

    /// <summary>
    /// Reads a version 2 memento or a version 1 legacy checkpoint. Anything else is unsupported_record.
    /// The revision is the SHA-256 of the file's bytes.
    /// </summary>
    internal static StoredRecord ReadRecord(string path)
    {
        string text;
        string revision;
        JsonNode? node;
        try
        {
            text = File.ReadAllText(path, Encoding.UTF8);
            revision = Revision(path);
            node = ParseJson(text);
        }
        catch (Exception exception)
        {
            throw new ClerkException("unsupported_record", $"Record could not be read as JSON: '{path}'. {exception.Message}", 4);
        }

        if (node is not JsonObject record)
        {
            throw new ClerkException("unsupported_record", $"Record is not a JSON object: '{path}'.", 4);
        }

        if (record["schemaVersion"] is JsonValue version && version.TryGetValue<int>(out var number) && number == 1)
        {
            return new StoredRecord(true, record, revision);
        }

        var problems = MementoProblems(text);
        if (problems.Count > 0)
        {
            throw new ClerkException("unsupported_record", $"Record is not a valid version 2 memento: '{path}'. {string.Join(" ", problems)}", 4);
        }

        return new StoredRecord(false, record, revision);
    }

    /// <summary>Takes the cooperating-writer lock beside a memento. The empty lock file stays in place.</summary>
    internal static FileStream OpenLock(string path)
    {
        var lockPath = path + ".lock";
        AssertUnlinked(lockPath);
        return new FileStream(lockPath, FileMode.OpenOrCreate, FileAccess.ReadWrite, FileShare.None);
    }

    /// <summary>
    /// Replaces a file through a flushed temporary sibling, then confirms the content by reading it back.
    /// Call while holding the lock; an existing file must still have the expected revision.
    /// </summary>
    internal static void WriteAtomically(string path, string content, string? expectedRevision)
    {
        string? temporary = $"{path}.{Guid.NewGuid():N}.tmp";
        try
        {
            using (var stream = new FileStream(temporary, FileMode.CreateNew, FileAccess.Write, FileShare.None))
            {
                stream.Write(Encoding.UTF8.GetBytes(content));
                stream.Flush(flushToDisk: true);
            }

            var exists = File.Exists(path);
            if (exists && Revision(path) != expectedRevision)
            {
                throw new ClerkException("stale_revision", $"The memento changed during the save; nothing was overwritten: '{path}'.", 3);
            }

            try
            {
                File.Move(temporary, path, overwrite: exists);
                temporary = null;
            }
            catch (Exception exception) when (exception is IOException or UnauthorizedAccessException)
            {
                throw new ClerkException("write_failed", $"The memento could not be replaced; the previous file is intact: {exception.Message}", 4);
            }

            string? readback;
            try
            {
                readback = File.ReadAllText(path, Encoding.UTF8);
            }
            catch (Exception exception) when (exception is IOException or UnauthorizedAccessException)
            {
                readback = null;
            }

            if (readback != content)
            {
                throw new ClerkException("persistence_unverified", $"The memento was written but its content could not be confirmed: '{path}'.", 4);
            }
        }
        finally
        {
            if (temporary is not null && File.Exists(temporary))
            {
                File.Delete(temporary);
            }
        }
    }

    internal static void AssertUnlinked(string path)
    {
        for (var current = path; !string.IsNullOrEmpty(current); current = Path.GetDirectoryName(current))
        {
            if (Exists(current) && File.GetAttributes(current).HasFlag(FileAttributes.ReparsePoint))
            {
                throw new InvalidOperationException($"Linked paths are not supported here: '{current}'. Use the direct filesystem path.");
            }
        }
    }

    /// <summary>Requires an existing private parent; Git checkouts and linked ancestry cannot receive mementos or evidence.</summary>
    internal static void AssertDestination(string path, string worktree)
    {
        AssertUnlinked(path);
        var parent = Path.GetDirectoryName(path);
        if (parent is null || !Directory.Exists(parent))
        {
            throw new InvalidOperationException($"Destination parent must already be an existing directory: '{parent}'.");
        }

        var prefix = worktree.TrimEnd(Path.DirectorySeparatorChar) + Path.DirectorySeparatorChar;
        if (path.Equals(worktree, PathComparison) || path.StartsWith(prefix, PathComparison))
        {
            throw new InvalidOperationException($"Mementos and evidence must stay outside source checkouts: '{path}'.");
        }

        // The destination could be in another checkout, such as the AgentKit source, not just the job's worktree.
        for (var current = parent; !string.IsNullOrEmpty(current); current = Path.GetDirectoryName(current))
        {
            if (Exists(Path.Combine(current, ".git")))
            {
                throw new InvalidOperationException($"Mementos and evidence must stay outside Git checkouts: '{path}'.");
            }
        }
    }

    private static JsonSchema LoadSchema()
    {
        using var stream = typeof(Records).Assembly.GetManifestResourceStream("memento.schema.json")
            ?? throw new InvalidOperationException("The embedded memento schema is missing.");
        using var reader = new StreamReader(stream, Encoding.UTF8);
        return JsonSchema.FromText(reader.ReadToEnd());
    }
}
