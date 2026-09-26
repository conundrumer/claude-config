# Live reload of project agent files

An experiment on when a running Claude Code session starts to use changes to `.claude/agents/*.md`, for the Agent tool and for workflow `agent()` calls with `agentType`. Claude Code version: 2.1.282.

## Tip

After you write an agent file, run `sleep 30` as a background command, end the turn, and spawn the agent when that command's completion notification arrives.

## Documented behavior

The [subagents docs](https://code.claude.com/docs/en/sub-agents) say:

> Claude Code watches `~/.claude/agents/` and `.claude/agents/`. When you add or edit a subagent file on disk, or ask Claude to write one for you, Claude Code detects the change within a few seconds and the next delegation uses the updated definition, with no restart needed.

The docs also say that a restart is necessary in these cases:

- The `agents` directory did not exist when the session started.
- The agent file is in a directory added with `--add-dir` or `/add-dir`.
- The session started with `--disable-slash-commands`.

The docs don't say when "the next delegation" starts to use a change.

## Question

After an agent file is added, edited, or deleted, which spawns use the change?

## Setup

Each probe agent has `tools: Read` and a body that tells it to reply with one token, for example `Reply with exactly the text PROBE-A and nothing else.` To change the body, change the token. The returned token shows which version of the file the spawn used. A "not found" error shows that the agent type is not registered.

The tests ran in interactive sessions, from the main loop. A "turn boundary" is the start of a new main-loop turn. A user message, a background-task notification, and a subagent hand-back message each start one when they arrive while the main loop is idle. A notification that arrives with a tool result, during a turn, does not start one.

Two methods recorded times:

- Spawn time. A shell `date` call recorded the time of each write and each spawn. The spawn comes some seconds after the turn boundary, so this time is later than the boundary.
- Boundary time. One background command made the change, printed the time, slept for N seconds, and printed the time again. Its notification is the turn boundary, so the last time it printed is the boundary time. The first tool call of the next turn was the spawn.

For workflows, one workflow ran its agents in sequence:

1. Spawn `probe` with `agentType` to get a baseline.
2. A helper agent edits `probe.md`, creates `probe3.md`, and sleeps in the foreground. The sleep was 6 seconds in one session and 40 seconds in the others.
3. Spawn `probe` and `probe3` with `agentType`.

After that workflow ended, a second workflow spawned `probe` and `probe3`.

## Results

Agent tool, same turn as the change:

| Case | Wait after the change | Result |
|---|---|---|
| Add a file, `agents/` existed at session start | 6 s (n=3) | not found |
| Edit the body | 6 s (n=5) | old token |
| Edit the body | 40 s (n=1) | old token |
| Delete a file | 6 s (n=3) | spawns, returns the old token |

Agent tool, first spawn after a turn boundary, by time from the change to the spawn:

| Case | Time | Result |
|---|---|---|
| Add a file, `agents/` existed at session start | ~15 s | not found |
| Add a file, `agents/` existed at session start | ~45 s (n=2) | found, returns the new token |
| Add a file, `agents/` existed at session start | not recorded (n=2) | found, returns the new token |
| Add a file, `agents/` created during the session | not recorded | not found, also after a user message |
| Edit the body | 16 s | old token |
| Edit the body | 18 s | new token |
| Edit the body | 27 s, >40 s | new token |
| Edit the body | not recorded | old token |
| Edit the body | not recorded (n=2) | new token |
| Delete a file | 18 s | not found |
| Delete a file | not recorded (n=2) | not found |
| Edit the `description` | not recorded | not observed |

In the 18 s rows, the edit and the delete were one change, and the boundary came about 12–15 s after that change.

Agent tool, edit the body, by boundary time:

| Change to boundary | Change to spawn | Result |
|---|---|---|
| 12.05 s | 16.9 s | old token |
| 18.06 s | 22.7 s | old token |
| 24.05 s | 29.0 s | new token |
| 60.06 s | 64.9 s | new token |
| 12.03 s | 39 s, after a 22 s foreground sleep in the same turn | old token |

The 18.06 s spawn returned the token from the edit before, which was made 44 s before that boundary. The 60.06 s run had no turn boundary between the change and the boundary.

Workflow `agent()` with `agentType`:

| Case | Same workflow run, after the change | Next workflow run, after a turn boundary |
|---|---|---|
| Edit the body | old token, after 6 s and after 40 s (n=2) | new token |
| Add a file | not found, after 6 s and after 40 s (n=2) | found, returns the new token |

A system reminder told the main loop which agent types were added or removed. It came with the result of the first Agent or Workflow call after the registry changed. No reminder reported the `description` edit.

## Takeaways

**A spawn uses the registry as it was at the start of the turn.** A change that is detected during a turn does not reach a spawn later in that turn.

**A change takes effect at the first turn boundary that comes after the change is detected.** Detection does not need a turn boundary. In the runs with boundary times, detection took between 18 and 24 seconds. In one other run, detection took 18 seconds or less.

**A background-task notification or a subagent hand-back is sufficient as a turn boundary.** A user message is not necessary. Time spent inside a turn does not count toward the wait.

**If the `agents` directory didn't exist at session start, a restart is necessary.** This matches the docs.

**A workflow can't use an agent file that it writes itself.** Workflow `agent()` calls resolve `agentType` from the same registry as the Agent tool. A workflow that writes an agent file must end, and a later workflow must use that file.

## Caveats

- n=1 or n=2 for most cells.
- The detection delay varies, and the cause is not known. A polling interval or the type of change are possible causes. The run with detection in 18 seconds or less also deleted a file.
- The workflow result has two possible causes. The workflow could take a snapshot of the registry when it starts. Or the registry could change only at main-loop turn boundaries, and no turn boundary came during that run. The 40-second run rules out the detection delay, but it doesn't separate these two causes. A long workflow that spans a user message would separate them.
- The `description` case has no check that can fail. No test read the agent description before and after the edit.
- Only project agents (`.claude/agents/`) were tested. User agents (`~/.claude/agents/`) were not tested.
