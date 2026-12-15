using System.Diagnostics;
using System.Text;
using System.Text.Json.Nodes;

namespace AgentKit.Clerk;

/// <summary>
/// The four Clerk commands. Each returns its result data or throws a <see cref="ClerkException"/> with the contract code.
/// Warnings collected during a command are reported alongside its result.
/// </summary>
internal sealed class Commands
{
    internal List<JsonObject> Warnings { get; } = [];

    /// <summary>Turns a draft into a validated memento, adding the save time, the observed code and each referenced check's result.</summary>
    internal JsonObject Save(string path, string draft, string worktree, string? expectedRevision)
    {
        var mementoPath = Records.Step("invalid_arguments", 2, () => Records.ResolvePath(path, "--path"));
        var draftPath = Records.Step("invalid_arguments", 2, () => Records.ResolvePath(draft, "--draft"));
        var worktreePath = ResolveWorktree(worktree);
        Records.Step("unsafe_destination", 3, () => Records.AssertDestination(mementoPath, worktreePath));

        JsonNode? parsed;
        try
        {
            parsed = Records.ParseJson(File.ReadAllText(draftPath, Encoding.UTF8));
        }
        catch (Exception exception)
        {
            throw new ClerkException("invalid_draft", $"The draft could not be read as JSON: {exception.Message}", 2);
        }

        if (parsed is not JsonObject authored)
        {
            throw new ClerkException("invalid_draft", "The draft must be a JSON object.", 2);
        }

        foreach (var owned in new[] { "schemaVersion", "savedAtUtc", "candidate" })
        {
            if (authored.Any(property => property.Key.Equals(owned, StringComparison.OrdinalIgnoreCase)))
            {
                throw new ClerkException("clerk_owned_field", $"Clerk sets '{owned}'; remove it from the draft.", 2);
            }
        }

        // Copy authored keys exactly as written, so a miscased or misspelled field fails the schema instead of being repaired.
        var record = new JsonObject { ["schemaVersion"] = 2 };
        foreach (var (key, value) in authored)
        {
            if (key != "checks")
            {
                record[key] = value?.DeepClone();
            }
        }

        var savedAtUtc = DateTimeOffset.UtcNow.ToString("o");
        record["savedAtUtc"] = savedAtUtc;
        var live = Candidate.Observe(worktreePath);
        var candidate = new JsonObject
        {
            ["worktree"] = worktreePath,
            ["repository"] = live["repository"]?.DeepClone(),
            ["state"] = live["state"]?.DeepClone(),
            ["fingerprint"] = live["fingerprint"]?.DeepClone()
        };
        if ((string?)live["state"] != "observed")
        {
            candidate["reasons"] = live["reasons"]?.DeepClone();
        }

        record["candidate"] = candidate;
        if (authored.TryGetPropertyValue("checks", out var draftChecks))
        {
            record["checks"] = draftChecks is JsonObject checks ? ConvertChecks(checks, worktreePath) : draftChecks?.DeepClone();
        }

        var content = Records.Serialize(record);
        var problems = Records.MementoProblems(content);
        if (problems.Count > 0)
        {
            throw new ClerkException("invalid_draft", $"The completed memento does not match the schema; nothing was written. {string.Join(" ", problems)}", 2);
        }

        using (Records.Step("write_failed", 4, () => Records.OpenLock(mementoPath)))
        {
            if (Directory.Exists(mementoPath))
            {
                throw new ClerkException("unsafe_destination", $"The memento path is a directory: '{mementoPath}'.", 3);
            }

            if (File.Exists(mementoPath))
            {
                AssertUpdatable(mementoPath, expectedRevision, record, worktreePath);
            }
            else if (expectedRevision is not null)
            {
                throw new ClerkException("stale_revision", "The memento no longer exists; nothing was recreated with an old revision.", 3);
            }

            Records.WriteAtomically(mementoPath, content, expectedRevision);
        }

        return new JsonObject
        {
            ["path"] = mementoPath,
            ["revision"] = Records.Revision(mementoPath),
            ["savedAtUtc"] = savedAtUtc,
            ["jobId"] = record["jobId"]?.DeepClone(),
            ["candidate"] = candidate.DeepClone()
        };
    }

    /// <summary>Reads a memento, or a legacy version 1 checkpoint, without touching the worktree or evidence.</summary>
    internal JsonObject Show(string path)
    {
        var mementoPath = Records.Step("invalid_arguments", 2, () => Records.ResolvePath(path, "--path"));
        if (!File.Exists(mementoPath))
        {
            throw new ClerkException("record_missing", $"No memento exists at '{mementoPath}'.", 2);
        }

        var read = Records.ReadRecord(mementoPath);
        return new JsonObject { ["path"] = mementoPath, ["revision"] = read.Revision, ["legacy"] = read.Legacy, ["record"] = read.Record };
    }

    /// <summary>Compares a memento and each referenced check with the live worktree. It never runs anything.</summary>
    internal JsonObject Status(string path, string job)
    {
        var mementoPath = Records.Step("invalid_arguments", 2, () => Records.ResolvePath(path, "--path"));
        if (string.IsNullOrWhiteSpace(job))
        {
            throw new ClerkException("invalid_arguments", "--job is required; status compares only the memento of the job you expect.", 2);
        }

        var data = new JsonObject
        {
            ["path"] = mementoPath,
            ["record"] = "missing",
            ["revision"] = null,
            ["jobId"] = job,
            ["handoff"] = null,
            ["checks"] = new JsonArray(),
            ["currentPasses"] = 0,
            ["reasons"] = new JsonArray()
        };

        if (!Records.Exists(mementoPath))
        {
            data["reasons"] = new JsonArray("No memento exists at this path.");
            return data;
        }

        StoredRecord read;
        try
        {
            read = Records.ReadRecord(mementoPath);
        }
        catch (ClerkException exception)
        {
            data["record"] = "unknown";
            data["reasons"] = new JsonArray(exception.Message);
            return data;
        }

        data["revision"] = read.Revision;
        var record = read.Record;
        if (read.Legacy)
        {
            data["record"] = "unknown";
            data["reasons"] = new JsonArray("This is a version 1 checkpoint; status needs a memento.");
            return data;
        }

        if ((string?)record["jobId"] != job)
        {
            data["record"] = "unknown";
            data["reasons"] = new JsonArray($"The memento belongs to job '{record["jobId"]}', not '{job}'; nothing was compared.");
            return data;
        }

        data["record"] = "present";
        var saved = record["candidate"]!.AsObject();
        var live = Candidate.Observe((string)saved["worktree"]!);
        var handoff = new JsonObject
        {
            ["state"] = "unknown",
            ["worktree"] = saved["worktree"]?.DeepClone(),
            ["savedFingerprint"] = saved["fingerprint"]?.DeepClone(),
            ["currentFingerprint"] = live["fingerprint"]?.DeepClone(),
            ["reasons"] = new JsonArray(),
            ["limitations"] = live["limitations"]?.DeepClone()
        };

        if ((string?)saved["state"] == "observed" && (string?)live["state"] == "observed")
        {
            var current = (string?)saved["fingerprint"] == (string?)live["fingerprint"];
            handoff["state"] = current ? "current" : "stale";
            if (!current)
            {
                handoff["reasons"] = new JsonArray("The code changed since the memento was saved.");
            }
        }
        else
        {
            var reasons = Strings(saved["reasons"]).Concat(Strings(live["reasons"])).Where(reason => reason.Length > 0).ToList();
            handoff["reasons"] = reasons.Count > 0 ? Array(reasons) : new JsonArray("The saved or live code was not observed.");
        }

        data["handoff"] = handoff;
        var liveFingerprint = (string?)live["fingerprint"];
        var checks = new JsonArray();
        var currentPasses = 0;
        foreach (var (name, entry) in record["checks"]!.AsObject())
        {
            var coverage = CheckCoverage(name, entry!.AsObject(), liveFingerprint);
            if ((string?)coverage["outcome"] == "passed" && (string?)coverage["coverage"] == "current")
            {
                currentPasses++;
            }

            checks.Add(coverage);
        }

        data["checks"] = checks;
        data["currentPasses"] = currentPasses;
        return data;
    }

    /// <summary>Runs one approved native executable once and keeps its evidence, including failed and blocked attempts.</summary>
    internal JsonObject Verify(string worktree, string evidence, string[] command)
    {
        var evidenceDirectory = Records.Step("invalid_arguments", 2, () => Records.ResolvePath(evidence, "--evidence"));
        var worktreePath = ResolveWorktree(worktree);
        var executable = command.Length > 0 ? command[0] : null;
        if (string.IsNullOrWhiteSpace(executable) || !Path.IsPathFullyQualified(executable))
        {
            throw new ClerkException("invalid_arguments", "Give the absolute path of an approved native executable after '--'.", 2);
        }

        var executablePath = Records.Step("invalid_arguments", 2, () => Records.ResolvePath(executable, "Executable"));
        if (!File.Exists(executablePath))
        {
            throw new ClerkException("invalid_arguments", $"Executable does not exist as a file: '{executablePath}'.", 2);
        }

        if (OperatingSystem.IsWindows() && Path.GetExtension(executablePath).ToLowerInvariant() is not (".exe" or ".com"))
        {
            throw new ClerkException("invalid_arguments", "Executable must be a native .exe or .com; supply an approved interpreter for scripts.", 2);
        }

        Records.Step("unsafe_destination", 3, () => Records.AssertDestination(evidenceDirectory, worktreePath));
        if (Records.Exists(evidenceDirectory))
        {
            throw new ClerkException("evidence_exists", $"The evidence directory already exists; choose a new one: '{evidenceDirectory}'.", 3);
        }

        // Preflight is complete; only now allocate evidence and start the approved command.
        Directory.CreateDirectory(evidenceDirectory);
        var arguments = command.Skip(1).ToArray();
        var stdoutPath = Path.Combine(evidenceDirectory, "stdout.log");
        var stderrPath = Path.Combine(evidenceDirectory, "stderr.log");
        var evidencePath = Path.Combine(evidenceDirectory, "verification.json");
        var before = Candidate.Observe(worktreePath);
        var record = new JsonObject
        {
            ["schemaVersion"] = 1,
            ["worktree"] = worktreePath,
            ["executable"] = executablePath,
            ["argumentList"] = Array(arguments),
            ["attemptedAtUtc"] = DateTimeOffset.UtcNow.ToString("o"),
            ["startedAtUtc"] = null,
            ["completedAtUtc"] = null,
            ["exitCode"] = null,
            ["outcome"] = "blocked",
            ["candidateBefore"] = before,
            ["candidateAfter"] = null,
            ["freshness"] = "unknown",
            ["stdoutPath"] = stdoutPath,
            ["stderrPath"] = stderrPath,
            ["stdoutSha256"] = null,
            ["stderrSha256"] = null,
            ["evidencePath"] = evidencePath,
            ["error"] = null,
            ["reasons"] = new JsonArray()
        };

        Run(executablePath, arguments, worktreePath, stdoutPath, stderrPath, record);

        // Command success and code coverage are independent: a passing command can change the code it was checking.
        var after = Candidate.Observe(worktreePath);
        record["candidateAfter"] = after;
        if ((string?)before["state"] == "observed" && (string?)after["state"] == "observed")
        {
            var current = (string?)before["fingerprint"] == (string?)after["fingerprint"];
            record["freshness"] = current ? "current" : "stale";
            if (!current)
            {
                record["reasons"] = new JsonArray("The code changed while the command ran; this evidence does not verify the resulting code.");
            }
        }
        else
        {
            record["reasons"] = Array(Strings(before["reasons"]).Concat(Strings(after["reasons"])));
        }

        if (File.Exists(stdoutPath))
        {
            record["stdoutSha256"] = Records.Revision(stdoutPath);
        }

        if (File.Exists(stderrPath))
        {
            record["stderrSha256"] = Records.Revision(stderrPath);
        }

        // Keep failed, blocked and stale evidence too, before reporting the result.
        var content = Records.Serialize(record);
        using (var stream = new FileStream(evidencePath, FileMode.CreateNew, FileAccess.Write, FileShare.None))
        {
            stream.Write(Encoding.UTF8.GetBytes(content));
            stream.Flush(flushToDisk: true);
        }

        if (File.ReadAllText(evidencePath, Encoding.UTF8) != content)
        {
            throw new ClerkException("persistence_unverified", $"The evidence was written but could not be confirmed: '{evidencePath}'.", 4, record);
        }

        var unsuccessful = ((string?)record["outcome"], (string?)record["freshness"]) switch
        {
            ("blocked", _) => $"The command could not run: {record["error"]}",
            ("failed", _) => $"The command failed with exit code {record["exitCode"]}.",
            (_, "stale") => "The command passed, but it changed the code it ran on.",
            (_, not "current") => "The command passed, but the code was not observed, so it does not verify the current work.",
            _ => null
        };
        if (unsuccessful is not null)
        {
            throw new ClerkException("verification_unsuccessful", $"{unsuccessful} Evidence: '{evidencePath}'.", 4, record);
        }

        return record;
    }

    private static string ResolveWorktree(string value)
    {
        var resolved = Records.Step("invalid_arguments", 2, () => Records.ResolvePath(value, "--worktree"));
        if (!Directory.Exists(resolved))
        {
            throw new ClerkException("invalid_arguments", $"Worktree must be an existing directory: '{resolved}'.", 2);
        }

        return resolved;
    }

    private static void AssertUpdatable(string mementoPath, string? expectedRevision, JsonObject record, string worktreePath)
    {
        StoredRecord previous;
        try
        {
            previous = Records.ReadRecord(mementoPath);
        }
        catch (ClerkException exception)
        {
            throw new ClerkException("unsupported_record", $"An unrelated file is at the memento path; it was not replaced. {exception.Message}", 3);
        }

        if (previous.Legacy)
        {
            throw new ClerkException("legacy_checkpoint",
                $"A version 1 checkpoint is at '{mementoPath}'. It is not updated; save the memento to a new location.", 3);
        }

        if (expectedRevision is null)
        {
            throw new ClerkException("stale_revision", "A memento already exists. Read it with show and pass its revision as --expected-revision.", 3);
        }

        if (previous.Revision != expectedRevision)
        {
            throw new ClerkException("stale_revision", "The memento changed since that revision was read; nothing was overwritten.", 3);
        }

        var old = previous.Record;
        if ((string?)old["jobId"] != (string?)record["jobId"] || (string?)old["owner"] != (string?)record["owner"]
            || !Records.SamePath((string?)old["candidate"]?["worktree"], worktreePath))
        {
            throw new ClerkException("identity_mismatch", "The memento belongs to a different job, owner or worktree; use a new location.", 3);
        }
    }

    private JsonObject ConvertChecks(JsonObject draftChecks, string worktreePath)
    {
        var checks = new JsonObject();
        foreach (var (name, entry) in draftChecks)
        {
            if (entry is JsonObject reference && reference.ContainsKey("evidence"))
            {
                if (reference.Count > 1)
                {
                    throw new ClerkException("clerk_owned_field",
                        $"Check '{name}' references evidence, so it holds only 'evidence'; Clerk reads the result.", 2);
                }

                checks[name] = ObservedCheck(name, reference["evidence"], worktreePath);
            }
            else if (entry is JsonObject claimed && (string?)claimed["source"] == "observed")
            {
                throw new ClerkException("clerk_owned_field", $"Check '{name}' is observed; reference its evidence file instead of writing the result.", 2);
            }
            else
            {
                checks[name] = entry?.DeepClone();
            }
        }

        return checks;
    }

    /// <summary>Turns one evidence reference into an observed check, reading the result from the evidence file rather than the caller.</summary>
    private JsonObject ObservedCheck(string name, JsonNode? reference, string worktreePath)
    {
        var text = reference is JsonValue value && value.TryGetValue<string>(out var stringValue) ? stringValue : reference?.ToJsonString();
        var evidencePath = Records.Step("invalid_draft", 2, () => Records.ResolvePath(text, $"Evidence for check '{name}'"));
        JsonObject attempt;
        string hash;
        try
        {
            attempt = Records.ParseJson(File.ReadAllText(evidencePath, Encoding.UTF8)) as JsonObject
                ?? throw new InvalidOperationException("The file is not a JSON object.");
            hash = Records.Revision(evidencePath);
        }
        catch (Exception exception)
        {
            var reason = $"Evidence for check '{name}' could not be read: {exception.Message}";
            Warnings.Add(new JsonObject { ["code"] = "evidence_missing", ["message"] = reason });
            return new JsonObject { ["source"] = "missing", ["reason"] = reason };
        }

        var attemptWorktree = (string?)attempt["worktree"];
        if (string.IsNullOrEmpty(attemptWorktree) || !Records.SamePath(attemptWorktree, worktreePath))
        {
            throw new ClerkException("foreign_evidence", $"Evidence for check '{name}' was captured in '{attemptWorktree}', not in this job's worktree.", 3);
        }

        // The tested code is the code before the attempt; a check can change the code it runs on.
        var tested = Candidate.Fingerprint(attempt["candidateBefore"]);
        var entry = new JsonObject
        {
            ["source"] = "observed",
            ["path"] = evidencePath,
            ["sha256"] = hash,
            ["outcome"] = attempt["outcome"]?.DeepClone(),
            ["attemptedAtUtc"] = attempt["attemptedAtUtc"]?.DeepClone(),
            ["testedFingerprint"] = tested
        };
        if (tested is null)
        {
            entry["reason"] = "The code was not observed before this attempt.";
        }

        return entry;
    }

    /// <summary>Assesses one check against the live code. Only intact evidence whose before, after and live code all match is current.</summary>
    private static JsonObject CheckCoverage(string name, JsonObject entry, string? liveFingerprint)
    {
        var result = new JsonObject
        {
            ["name"] = name,
            ["source"] = entry["source"]?.DeepClone(),
            ["outcome"] = entry["outcome"]?.DeepClone(),
            ["testedFingerprint"] = entry["testedFingerprint"]?.DeepClone(),
            ["coverage"] = "none",
            ["reasons"] = new JsonArray()
        };
        if ((string?)entry["source"] != "observed")
        {
            return result;
        }

        JsonObject attempt;
        try
        {
            var path = (string?)entry["path"] ?? "";
            if (!File.Exists(path))
            {
                throw new InvalidOperationException("The evidence file is missing.");
            }

            if (Records.Revision(path) != (string?)entry["sha256"])
            {
                throw new InvalidOperationException("The evidence file changed after the memento was saved.");
            }

            attempt = Records.ParseJson(File.ReadAllText(path, Encoding.UTF8)) as JsonObject
                ?? throw new InvalidOperationException("The evidence file is not a JSON object.");
        }
        catch (Exception exception)
        {
            result["coverage"] = "unverified";
            result["reasons"] = new JsonArray($"{exception.Message} The saved summary is history only.");
            return result;
        }

        var before = Candidate.Fingerprint(attempt["candidateBefore"]);
        var after = Candidate.Fingerprint(attempt["candidateAfter"]);
        (result["coverage"], result["reasons"]) = (before, after, liveFingerprint) switch
        {
            (null, _, _) or (_, null, _) or (_, _, null) =>
                ((JsonNode)"unknown", new JsonArray("The code before or after the attempt, or the live code, was not observed.")),
            _ when before != after => ("stale", new JsonArray("The check changed the code it ran on, so it does not verify any code.")),
            _ when before != liveFingerprint => ("stale", new JsonArray("The tested code differs from the live code.")),
            _ => ("current", new JsonArray())
        };

        return result;
    }

    private static void Run(string executable, string[] arguments, string worktree, string stdoutPath, string stderrPath, JsonObject record)
    {
        var start = new ProcessStartInfo(executable)
        {
            WorkingDirectory = worktree,
            UseShellExecute = false,
            CreateNoWindow = true,
            RedirectStandardOutput = true,
            RedirectStandardError = true
        };
        foreach (var argument in arguments)
        {
            start.ArgumentList.Add(argument);
        }

        FileStream? stdout = null;
        FileStream? stderr = null;
        try
        {
            stdout = new FileStream(stdoutPath, FileMode.CreateNew, FileAccess.Write, FileShare.Read);
            stderr = new FileStream(stderrPath, FileMode.CreateNew, FileAccess.Write, FileShare.Read);
            using var process = Process.Start(start) ?? throw new InvalidOperationException("Approved executable did not start.");
            record["startedAtUtc"] = process.StartTime.ToUniversalTime().ToString("o");

            // Drain both raw streams concurrently so a full stderr pipe cannot block stdout.
            var stdoutCopy = process.StandardOutput.BaseStream.CopyToAsync(stdout);
            var stderrCopy = process.StandardError.BaseStream.CopyToAsync(stderr);
            process.WaitForExit();
            record["exitCode"] = process.ExitCode;
            stdoutCopy.GetAwaiter().GetResult();
            stderrCopy.GetAwaiter().GetResult();

            stdout.Flush(flushToDisk: true);
            stderr.Flush(flushToDisk: true);
            record["outcome"] = process.ExitCode == 0 ? "passed" : "failed";
        }
        catch (Exception exception)
        {
            record["error"] = exception.Message;
            record["outcome"] = "blocked";
        }
        finally
        {
            record["completedAtUtc"] = DateTimeOffset.UtcNow.ToString("o");
            stdout?.Dispose();
            stderr?.Dispose();
        }
    }

    private static IEnumerable<string> Strings(JsonNode? node)
    {
        return node is JsonArray array ? array.Select(item => item?.ToString() ?? "") : [];
    }

    private static JsonArray Array(IEnumerable<string> values)
    {
        return new JsonArray(values.Select(value => (JsonNode?)value).ToArray());
    }
}
