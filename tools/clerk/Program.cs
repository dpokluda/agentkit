using System.CommandLine;
using System.Text.Json.Nodes;

namespace AgentKit.Clerk;

/// <summary>Defines Clerk's commands on the shared AgentKit tool interface and keeps results separate from diagnostics.</summary>
internal static class Program
{
    private static Task<int> Main(string[] args)
    {
        return RunAsync(args, Console.Out, Console.Error);
    }

    internal static async Task<int> RunAsync(string[] args, TextWriter output, TextWriter error)
    {
        var root = new RootCommand("Maintains the records: saves and reads a job's memento, reports what still applies and captures one approved local check.");
        var json = new Option<bool>("--json") { Description = "Write the version-1 JSON envelope to stdout.", Recursive = true };
        root.Options.Add(json);

        var path = Required("--path", "The memento file. Its parent must already exist outside source checkouts.");
        var draft = Required("--draft", "A JSON file with the authored fields. Clerk-owned fields are refused.");
        var worktree = Required("--worktree", "The job's worktree, which must be the Git top-level directory.");
        var expectedRevision = new Option<string?>("--expected-revision") { Description = "The revision you last read; required to update a memento." };
        var save = new Command("save", "Turn a draft into a validated memento with the save time, the observed code and each referenced check's result.");
        save.Options.Add(path);
        save.Options.Add(draft);
        save.Options.Add(worktree);
        save.Options.Add(expectedRevision);
        Bind(save, (commands, result) => commands.Save(result.GetValue(path)!, result.GetValue(draft)!, result.GetValue(worktree)!,
            result.GetValue(expectedRevision)));

        var show = new Command("show", "Read a memento, or a legacy version 1 checkpoint, without touching the worktree or evidence.");
        show.Options.Add(path);
        Bind(show, (commands, result) => commands.Show(result.GetValue(path)!));

        var job = Required("--job", "The job ID you expect the memento to belong to.");
        var status = new Command("status", "Compare a memento and each referenced check with the live worktree. It never runs anything.");
        status.Options.Add(path);
        status.Options.Add(job);
        Bind(status, (commands, result) => commands.Status(result.GetValue(path)!, result.GetValue(job)!));

        var evidence = Required("--evidence", "A new directory for the evidence. Its parent must already exist outside source checkouts.");
        var command = new Argument<string[]>("command")
        {
            Description = "After '--': the absolute path of an approved native executable and its exact arguments, run without a shell.",
            Arity = ArgumentArity.OneOrMore
        };
        var verify = new Command("verify", "Run one approved command once in the worktree and keep its evidence. It has no time limit.");
        verify.Options.Add(worktree);
        verify.Options.Add(evidence);
        verify.Arguments.Add(command);
        Bind(verify, (commands, result) => commands.Verify(result.GetValue(worktree)!, result.GetValue(evidence)!, result.GetValue(command)!));

        foreach (var subcommand in new[] { save, show, status, verify })
        {
            root.Subcommands.Add(subcommand);
        }

        // Arguments for a verified command must reach it exactly as given, so '@file' is never expanded.
        var parsed = root.Parse(args, new ParserConfiguration { ResponseFileTokenReplacer = null });
        if (parsed.Errors.Count > 0)
        {
            var message = string.Join(Environment.NewLine, parsed.Errors.Select(parseError => parseError.Message));
            var wantsJson = args.TakeWhile(argument => argument != "--").Contains("--json");
            var name = parsed.CommandResult.Command is RootCommand ? "" : parsed.CommandResult.Command.Name;
            return await WriteAsync(name, null, null, new ClerkException("invalid_arguments", message, 2), wantsJson, output, error);
        }

        return await parsed.InvokeAsync(new InvocationConfiguration { Output = output, Error = error, EnableDefaultExceptionHandler = false });

        // One error boundary per command, so refusals still produce the documented envelope and exit code.
        void Bind(Command target, Func<Commands, ParseResult, JsonObject> action)
        {
            target.SetAction(async (result, _) =>
            {
                var commands = new Commands();
                JsonObject? data = null;
                ClerkException? problem = null;
                try
                {
                    data = action(commands, result);
                }
                catch (ClerkException exception)
                {
                    problem = exception;
                }
                catch (Exception exception)
                {
                    problem = new ClerkException("operation_failed", exception.Message, 4);
                }

                return await WriteAsync(target.Name, data ?? problem?.Result, commands.Warnings, problem, result.GetValue(json), output, error);
            });
        }
    }

    private static string Prefix(string command)
    {
        return command.Length == 0 ? "clerk" : $"clerk {command}";
    }

    private static Option<string> Required(string name, string description)
    {
        return new Option<string>(name) { Description = description, Required = true };
    }

    private static async Task<int> WriteAsync(string command, JsonNode? data, List<JsonObject>? warnings, ClerkException? problem,
        bool json, TextWriter output, TextWriter error)
    {
        var warningList = warnings ?? [];
        if (json)
        {
            var envelope = new JsonObject
            {
                ["schemaVersion"] = 1,
                ["ok"] = problem is null,
                ["data"] = data?.DeepClone(),
                ["error"] = problem is null ? null : new JsonObject { ["code"] = problem.Code, ["message"] = problem.Message },
                ["warnings"] = new JsonArray(warningList.Select(warning => (JsonNode?)warning.DeepClone()).ToArray())
            };
            await output.WriteLineAsync(Records.Serialize(envelope));
        }
        else
        {
            if (data is JsonObject result)
            {
                foreach (var line in Text.Format(command, result))
                {
                    await output.WriteLineAsync(line);
                }
            }

            foreach (var warning in warningList)
            {
                await error.WriteLineAsync($"{Prefix(command)} warning: {warning["message"]}");
            }

            if (problem is not null)
            {
                await error.WriteLineAsync($"{Prefix(command)}: {problem.Message}");
            }
        }

        return problem?.ExitCode ?? 0;
    }
}
