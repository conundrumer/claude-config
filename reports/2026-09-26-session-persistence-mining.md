---
description: What to persist from an agent session, worked out by mining the user's own transcripts. The demand side (what gets pulled back), Claude's default memory proposals, goal asks, misalignment complaints, prior art, and the mod mechanics.
---

Question: what information from a session is worth persisting, when, and by what mechanism. The session opened it as a general question and spent most of its time on one branch: what Claude needs in order to decide for the user from known goals and preferences instead of asking. The other branch, what to reload after compaction or at session start so work can continue, is tagged `prep` in the pull tables and was not developed.

Method: subagents mined every local transcript for user behavior and tabulated it. The tables and the scripts that built them are in `../scratch/session-mining/`.

Framing reached: goals, constraints, preferences, and decisions as distinct layers; decisions with reasons as precedents; Claude states its guess of the user's goals and preferences and the user corrects it, instead of Claude asking. The related specs are `../scratch/dlog-compact-spec.md` and `../scratch/settle-mod-spec.md`.

Also established: how Claude Code mods hook `session.compact`, `session.end`, `agent.spawn`, timers, and the classic hooks, from the type declarations in the anthropics/claude-code repo.

The session ran in the doc-modules project by accident. Its transcript is `~/.claude/projects/-Users-davidlu-code-doc-modules/ec979f5d-1250-5f33-bb6b-e4585b60dc34.jsonl`, and the six subagent transcripts are under `ec979f5d-1250-5f33-bb6b-e4585b60dc34/subagents/`.
