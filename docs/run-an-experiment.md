# Run an experiment with Chief

This guide shows how to use AgentKit from the GitHub Copilot app to try one or more approaches to a bounded problem and review the results.
Chief coordinates the work, each approach runs in its own worktree, and Clerk keeps an honest record of what was built and what was actually verified.
You stay in charge of the decision and of anything that gets published.

Today this is an attended workflow: you start it, stay reachable for questions, and review the outcome.
Unattended runs (Night Shift) are planned but not available; see [what is not covered yet](#what-is-not-covered-yet).

## Before you start

You need the following once per machine:

- PowerShell 7, Git, and the .NET 10 SDK.
- AgentKit installed into your profile with `scripts\Install-AgentKit.ps1`, as described in the [README](../README.md).
  In a new Copilot session, `chief` should appear in the agent list, and `chief`, `clerk` and `ranger` in the skills.
  `/chief help`, `/ranger help` and `/clerk help` explain each part; `details` and `usage` instead of `help` give full syntax and examples.
  If `~\agentkit` already points to another checkout, update that checkout or re-link it with `-Force`.
  `-Force` replaces existing links but never real files or folders.
  The installer also builds Ranger and creates `ranger` and `clerk` command entries; Chief calls both by name.
  On Windows, restart existing apps and terminals after a PATH change; `Get-Command ranger, clerk` should then list both.
  On macOS and Linux, add `~/.local/bin` to PATH if needed, following the installer's guidance.
  Ranger workspace operations remain Windows-only.
- A private folder for job records, outside every Git checkout. This guide uses `%LOCALAPPDATA%\AgentKit\jobs`:

  ```powershell
  New-Item -ItemType Directory -Path "$env:LOCALAPPDATA\AgentKit\jobs" -Force
  ```

You need the following once per repository:

- The repository added as a project in the Copilot app.
  On the first job in a repository, Chief asks three questions before registering it with Ranger: the repository name,
  the root folder for worktrees (default `E:\ranger`, or wherever other repositories' pools are), and the maximum number of worktrees (default 5).
  The pool is `<root>\<name>`, such as `E:\ranger\agentkit`.
  The name and pool cannot be changed later, but you can ask Chief to raise the limit when every slot is still needed.
  Later jobs reuse the registration and do not ask again; the base is the branch currently checked out in the main checkout, unless your brief says otherwise.
- A way to check the work: the exact test or build commands, run through a native executable such as `dotnet.exe` or `pwsh.exe -File`.
- Optionally, a Spec Kit spec and task list. An experiment can also start from a written question.

## 1. Write the brief

Chief works only on what you approve, so the brief is the contract.
State the question, the approaches you want compared, how to judge them, and where to stop.

```text
Project: <project name in the Copilot app>
Mode: experiment
Question: <the design question this experiment should answer>
Candidates: <A: first approach>, <B: second approach>
Acceptance and non-goals: <observable behavior both candidates must meet; what is out of scope>
Checks: <exact commands, for example: dotnet.exe test .\tests\App.Tests\App.Tests.csproj>
Limits: <stop at the first failed check; at most N correction rounds; no new dependencies>
Job folder: %LOCALAPPDATA%\AgentKit\jobs
Deliverable: one review-ready worktree per candidate, a memento for each, and a comparison
```

For implementation work instead of an experiment, use `Mode: implementation` and replace the question and candidates with
the approved spec and task IDs, for example `specs/003-import/tasks.md, tasks T004-T006`.

## 2. Start Chief

Open a session on the repository's main checkout in the Copilot app, select the `chief` agent, and paste the brief.
Interactive mode is the right default while you are learning the workflow; plan mode is useful when the approach still needs your approval.

Chief confirms the job envelope first. It asks one focused question when something material is missing, such as an approval for a command
with network side effects, and otherwise starts without making you repeat your standing instructions.

## 3. What Chief does

For each candidate, Chief acquires a Ranger slot with a new branch, adds the slot to the app as a project, and starts a worker session that runs in it.
The first time a slot is added, the app may ask you to trust it.
Each candidate is a separate job with its own job ID, such as `agentkit-17-a` and `agentkit-17-b`, so their records and evidence never mix.

The worker implements the candidate. When it stops writing, Chief runs the agreed checks with `clerk verify` against that worktree,
which records the exit code, both output streams, and fingerprints of the code before and after the run.
Chief then saves the job's memento with `clerk save`, so the evidence is observed by the coordinator, not reported by the worker.
A memento is the job's handoff record: status, blockers, next action, decisions with their reasons, and a reference to each check's evidence.
Clerk reads each check's result from its evidence file, so nobody can record a pass that did not happen.

The job folder ends up looking like this:

```text
%LOCALAPPDATA%\AgentKit\jobs\
  agentkit-17-a\
    draft.json          authored handoff content
    memento.json        the saved memento
    unit-1\             evidence from one clerk verify run
      verification.json
      stdout.log
      stderr.log
  agentkit-17-b\
    ...
```

Before calling a candidate ready, Chief reads the actual changes against your engineering opinions and runs `clerk status`.
Only a passed check whose tested code still matches the live code counts. A pass recorded before a later edit is reported as stale.
Chief then returns a review packet for each candidate and a comparison against the acceptance criteria.

## 4. Review and decide

Each packet names the worktree, the evidence, the checks that ran and their coverage, the decisions and rejected alternatives,
and anything Chief could not verify. `candidate-ready` means ready for your review, not accepted.

Open each worker session in the app to inspect its diff. You can check the record yourself at any time:

```powershell
clerk status --path "$env:LOCALAPPDATA\AgentKit\jobs\agentkit-17-a\memento.json" --job agentkit-17-a
clerk show --path "$env:LOCALAPPDATA\AgentKit\jobs\agentkit-17-a\memento.json"
ranger list --repo <name>
```

Chief does not stage, commit, push, open pull requests or merge on its own.
It ends the review with one form that asks, for each job, whether to accept it (merge, pull request or commit only), keep it, or discard it.
Keep is the default, and your choice for a job authorizes only what that choice names.

## 5. Resume after a break

A memento lets a new session continue without the original conversation.
Start a new Chief session and point it at the job: "Resume agentkit-17-a from %LOCALAPPDATA%\AgentKit\jobs\agentkit-17-a\memento.json".
Chief reads the memento, checks status against the live worktree, confirms the original worker is no longer writing, and continues from the next action.

## 6. Clean up

When Chief finishes a job, it releases the slot's lease with the outcome and the memento path, and the slot keeps the candidate.
After your decision, Chief closes each job you did not keep:
it lands the work as chosen, confirms it is preserved, saves the final memento, archives the worker session, and recycles the slot.
Recycling removes the worktree and frees its number for the next job; the branch stays, unless you chose discard.
A kept job holds its slot until you decide later; say "close agentkit-17-a" when you do. Do not delete slot folders by hand.
Delete the job folders you no longer want to keep. Nothing is deleted automatically.

## What is not covered yet

- **Unattended runs.** There are no enforceable time or iteration limits, and `clerk verify` waits for a command to finish.
  Stay reachable while a job runs. Night Shift will add bounded unattended runs.
- **Pushing from worker sessions.** A worker pushes with the GitHub account linked to its app project.
  If that account cannot write to the repository, pushes fail; link the right account, or push from your own terminal.
- **Automatic checkpoints.** Chief saves mementos because its instructions tell it to, not because a hook enforces it.
  If a session ends abruptly, the latest memento may be older than the work.
- **Isolation.** A worktree separates files, not credentials, processes or network access. Approve check commands with that in mind.

See the [design and roadmap](agentic-workflow.md) for how these pieces fit together and what comes next.
