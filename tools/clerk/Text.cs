using System.Text.Json.Nodes;

namespace AgentKit.Clerk;

/// <summary>Readable output for each command; the JSON envelope carries the same data for automation.</summary>
internal static class Text
{
    internal static IEnumerable<string> Format(string command, JsonObject data)
    {
        switch (command)
        {
            case "save":
                yield return $"Saved memento: {data["path"]}";
                yield return $"Revision: {data["revision"]}";
                yield return $"Job: {data["jobId"]}; code: {data["candidate"]?["state"]}";
                break;

            case "show":
                var record = data["record"]!;
                if ((bool?)data["legacy"] == true)
                {
                    yield return $"Legacy version 1 checkpoint: {data["path"]}";
                    yield return $"Owner: {record["owner"]}; worktree: {record["worktree"]}; saved: {record["savedAtUtc"]}";
                }
                else
                {
                    yield return $"Memento: {data["path"]}";
                    yield return $"Job: {record["jobId"]}; owner: {record["owner"]}; status: {record["status"]}; worker: {record["worker"]?["state"]}";
                    foreach (var blocker in record["blockers"]?.AsArray() ?? [])
                    {
                        yield return $"Blocker: {blocker}";
                    }

                    yield return $"Next action: {record["nextAction"]}";
                    foreach (var (name, check) in record["checks"]?.AsObject() ?? [])
                    {
                        yield return $"Check {name}: {check?["source"]} {check?["outcome"]}".TrimEnd();
                    }
                }

                yield return $"Revision: {data["revision"]}";
                yield return "";
                yield return record["note"]?.ToString() ?? "";
                break;

            case "status":
                yield return $"Record: {data["record"]} ({data["path"]})";
                var handoff = data["handoff"];
                if (handoff is not null)
                {
                    yield return $"Handoff: {handoff["state"]}";
                    foreach (var check in data["checks"]!.AsArray())
                    {
                        var parts = new[] { check?["source"]?.ToString(), check?["outcome"]?.ToString() };
                        var result = string.Join(" ", parts.Where(part => !string.IsNullOrEmpty(part)));
                        yield return $"Check {check?["name"]}: {result}, coverage {check?["coverage"]}";
                    }

                    yield return $"Current passes: {data["currentPasses"]}";
                }

                var reasons = (data["reasons"]?.AsArray() ?? []).Concat(handoff?["reasons"]?.AsArray() ?? []);
                foreach (var reason in reasons)
                {
                    yield return $"Note: {reason}";
                }

                break;

            case "verify":
                yield return $"Outcome: {data["outcome"]}; exit code: {data["exitCode"]}; code coverage: {data["freshness"]}";
                yield return $"Evidence: {data["evidencePath"]}";
                break;
        }
    }
}
