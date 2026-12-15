---
name: chief
description: Help for Chief, the AgentKit agent that coordinates the work. Answers `/chief help`, `/chief details` and `/chief usage`; the work itself runs in the Chief agent.
---

# Chief

**Coordinates the work.**

This skill only explains Chief. Chief itself is an agent: select **chief** in the agent picker and give it a brief to run a job.
Never start, plan or coordinate a job from this skill, and never change files, sessions or worktrees.
For any request other than the three below, answer with `help` and suggest selecting the Chief agent.

## Help requests

- **help:** Say in a few sentences what Chief does: it takes a bounded brief, gives each job its own Ranger worktree,
  starts a worker session there, reviews the actual changes, records the handoff and checks with Clerk,
  and returns a review packet. It never commits, pushes or opens pull requests on its own, and the user decides what ships.
  Show the minimal brief from [usage.md](usage.md), and say how to start: select the Chief agent and paste the brief.
  End with: `/chief details` for the full brief and defaults, and `/chief usage` for examples.
- **details:** Read the installed Chief profile, `~/.copilot/agents/chief.agent.md` or `agents/chief.agent.md` in the AgentKit checkout,
  and summarize it accurately rather than from memory:
  the brief fields from "Establish the job envelope", the defaults table and the first-job setup questions from
  "Place each worker in a Ranger slot", what happens when the pool is full, the approval boundary, and the outcomes in the review packet
  (`candidate-ready`, `blocked`, `failed`, `stopped`). Mention that `/ranger details` and `/clerk details` show the tools' syntax.
  If the profile cannot be found, say so and point to [Run an experiment with Chief](../../docs/run-an-experiment.md).
- **usage:** Show the examples in [usage.md](usage.md).
