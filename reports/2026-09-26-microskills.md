---
description: Designing user-invoked microskills. `/retrieve` and `/align` written; `/delegate` designed from past delegation failures. Also the `conventions/` dir and the report convention.
---

Goals worked toward: short skills that expand into a request the user types often, and that label each use in the transcript so the requests can be found later. `/retrieve` sends an agent to session transcripts. `/align` asks Claude to state its understanding of the user's goals and preferences. `/delegate` aims to keep the main session's context for substantial decisions, while minimizing the main session's tokens, total tokens, and wall-clock time.

Design worked out: skills as flat files deployed as `<name>/SKILL.md` with maintainer comments stripped; user-only invocation; the content of `/delegate`: the purpose, the objective, what to delegate, monitoring and adjusting with feedback from agents, and simple and complex delegation, with the orchestrator as a subagent or a separate session.

Tested in the session: a Claude Code session started in the Terminal panel exchanges messages with the main session. Subagents can start agents, but cannot launch workflows or list sessions.

Evidence read for `/delegate`: sessions in other projects where the user corrected Claude's delegation, named in the transcript. For `/align` and `/retrieve`: the tables in `../scratch/session-mining/`.

Not developed: whether the context size of a running agent can be read from its transcript; whether "ultrathink" in a skill body takes effect; whether a brief typed by the main session counts as the user's opt-in to workflows in a separate session.

Corrections the user made: skill bodies that prescribed more than the request; restating preferences already in the system prompt; generic efficiency rules ("fewest agents", "cheapest model") in place of what the evidence showed; boundaries the model invented; "judgment" as the test for what to delegate, in place of dependence on the conversation; overstating what Claude could diagnose unprompted; placing guidance by topic in place of by reader.

Transcripts, in order. Each continues the previous one after a session restart, and the subagent transcripts are under each file's session directory.

- `~/.claude/projects/-Users-davidlu-code-claude-config/a51e7c98-8fcc-465f-9194-f3ddb81c0e89.jsonl`
- `~/.claude/projects/-Users-davidlu-code-claude-config/bd6819a3-ff07-4cce-bcef-31771f48c146.jsonl`
- `~/.claude/projects/-Users-davidlu-code-claude-config/15878991-7963-47dc-8a6f-dbdfb33955a4.jsonl`
- `~/.claude/projects/-Users-davidlu-code-claude-config/cd9ce9d8-6bc5-49e2-bc77-a78000e991a0.jsonl`

also includes an instance of non-compliance to conventions