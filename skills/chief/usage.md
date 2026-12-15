# Chief usage examples

Select the **chief** agent in the Copilot app, open a session on the repository's main checkout, and paste a brief.
Chief confirms the job envelope first, asks only what is missing, and stops for your decision at the end.

## Minimal brief

```text
Mode: implementation
Eligible work: specs/017-import/tasks.md, tasks T004-T006
Checks: dotnet.exe test .\tests\App.Tests\App.Tests.csproj
```

Chief fills in the rest from its defaults: the current branch as the base, a new `chief/<job-id>` branch,
and the job folder `%LOCALAPPDATA%\AgentKit\jobs\<job-id>`.
On a repository's first job it also asks for the repository name, the root folder for worktrees and the maximum number of worktrees.

## Implement approved tasks

```text
Mode: implementation
Eligible work: specs/017-import/tasks.md, tasks T004-T006
Acceptance and non-goals: empty imports are rejected with a clear message; no change to the file format
Checks: dotnet.exe test .\tests\App.Tests\App.Tests.csproj
Limits: stop at the first failed check; at most two correction rounds; no new dependencies
```

## Compare two approaches

```text
Mode: experiment
Question: should the cache live in memory or on disk?
Candidates: A: in-memory LRU cache, B: on-disk cache in the job's temp folder
Acceptance and non-goals: the import benchmark runs at least twice as fast; no change to the public API
Checks: dotnet.exe test .\tests\App.Tests\App.Tests.csproj
Limits: stop at the first failed check; no new dependencies
Deliverable: one review-ready worktree per candidate and a comparison
```

## Resume after a break

```text
Resume agentkit-17 from %LOCALAPPDATA%\AgentKit\jobs\agentkit-17\memento.json
```

## When every worktree is in use

Chief stops and shows what each worktree holds. After reviewing it, close jobs you have settled or raise the limit:

```text
Close agentkit-12-a and agentkit-12-b; both are merged.
All five are still needed. Raise the agentkit limit to 10 and continue.
```

## After the review

Chief never publishes on its own. It ends the review with one form, asking for a decision on each job:
accept (merge, pull request or commit only), keep, or discard. Keep is the default.
For each job not kept, Chief lands the work as chosen, saves the final memento, archives the worker session and recycles the worktree.
You can also give the decision in your own words:

```text
Merge agentkit-17-a into main and discard agentkit-17-b.
```
