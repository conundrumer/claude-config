---
description: Sends an agent to look at session transcripts.
disable-model-invocation: true
---

<!--
Added 2026-09-26. Opus 5.5, CC 2.1.283 (read).
Why: shorthand for asking an agent to look at session transcripts. Each use also leaves `/retrieve` in the transcript, so retrieval requests can be found by searching for it.
Evidence: 102 retrieval requests from 2026-04-17 to 2026-09-26, found by subagent judgment. See reports/2026-09-26-session-persistence-mining.md.
-->

Send an agent to look at session transcripts.

In the brief, describe which sessions to search, and quote the words in the request or the conversation that the description comes from. If no words say where to look, ask the user.
<!--
Added 2026-09-26. Opus 5.5, CC 2.1.283 (read).
Why: the conversation had limited a search to the sessions that produced reports, and the brief told the agent to search all transcripts.
Evidence: the user's correction "the agent is searching too thoroughly. there are only 2 reports", in ~/.claude/projects/-Users-davidlu-code-claude-config/cd9ce9d8-6bc5-49e2-bc77-a78000e991a0.jsonl.
-->
