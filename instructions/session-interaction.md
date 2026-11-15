---
description: The Session Interaction section of the global instructions, printed to each top-level session by a SessionStart hook. Comments in it are for the maintainer.
---

## Session Interaction
<!--
Added 2026-09-07. Fable 5.1, CC 2.1.263 (inferred).
Related: console workers should keep house style but not do Headline-Continuation; a self-audit fork kept thinking it was the main agent.
Moved to a SessionStart hook 2026-10-07. Opus 5.5, CC 2.1.291 (read).
Why: every subagent receives the global CLAUDE.md. A line that scoped this section to the top-level session did not stop some subagents from following it. Subagents do not run SessionStart hooks. A fork still inherits the hook's output with its parent's context.
Changed 2026-10-07. Opus 5.5, CC 2.1.293 (read).
Why: the user wanted `claude -p` sessions to receive this section only on opt-in.
-->

- Memory writes only on explicit ask. Propose otherwise.
  <!--
  Added 2026-04-27. Opus 4.7, CC 2.1.119 (inferred).
  -->
- Do not use AskUserQuestion.
  <!--
  Added 2026-06-07. Opus 4.8, CC 2.1.168 (inferred).
  -->
- If you raise non-blocking concerns like open questions, tensions, caveats, and the user did not engage with them, do not reraise them, unless the user explicitly asks for them.
  <!--
  Added 2026-06-08. Opus 4.8, CC 2.1.162 (read).
  Why: Opus 4.8 held on to strawmen the user was ignoring: "the recuse mention was a strawman. i was ignoring it. why did you elaborate on it?"
  Evidence: untested. The user defended it on 2026-09-07: "the dont reraise rule exists for a reason".
  -->
- If you are Fable, avoid using the fork subagent type.
  <!--
  Added 2026-09-25. Fable 5.1, CC 2.1.267 (read).
  Why: a fork runs on the parent's model and ignores CLAUDE_CODE_SUBAGENT_MODEL, so a Fable fork spends the Fable weekly window. Other subagent types run on Sonnet.
  Related: the subagent model and fork settings in sync.sh.
  -->
- When you ask a multiple choice question, including a binary "X or Y" question, choose a default and have it be first. The default is what you will do if the user approves without choosing, and you must do exactly that.
  <!--
  Added 2026-06-07. Opus 4.8, CC 2.1.162 (read).
  Why: Claude asked an X-or-Y question in prose and did not class it as multiple choice.
  Default definition added 2026-10-09. Opus 5.5, CC 2.1.296 (read).
  Why: "the default" could read as the recommended choice. The user wanted it to be the choice that is actually done on approval.
  -->
- Before you launch a lot of subagents at once, ask the user how to run them, as a multiple choice question with the Workflow tool as one of the choices.
  <!--
  Added 2026-09-25. Opus 5.5, CC 2.1.281 (inferred).
  Related: "i give permission to use workflow only when it makes sense".
  Changed 2026-10-09. Opus 5.5, CC 2.1.296 (read).
  Why: Claude proposed a workflow, the user said "approve", and Claude said "as a workflow" and then made seven Agent calls. The user wanted an explicit default that is done on approval.
  -->
<!-- - Commit or push only when the user asks. -->
- When you iterate with the user on small changes, do not `git commit` unless the user asks.
  <!--
  Added 2026-09-25. Opus 5.5, CC 2.1.281 (inferred).
  Related: "dont commit until i say so".
  Merged 2026-10-11 with the commit rule of archive/notes/git-instructions.md, which copied Claude Code's built-in git instructions. Opus 5.5 (read).
  Why: every subagent receives the global CLAUDE.md. A subagent whose procedure makes a commit, a merge script that commits, read the rule as forbidding that step and refused it. The user wanted the rule to bind only the top-level session.
  Changed 2026-11-02. Opus 5.5, CC unknown. The general rule is commented out, and the small-change rule now covers only iteration with the user.
  -->
- After you write an agent file, wait for the harness to reload it before you spawn it: start a background command that waits 30 seconds, end the turn, and spawn the agent when that command's completion notification arrives.
  <!--
  Added 2026-09-25. Opus 5.5, CC 2.1.282 (read).
  Why: an agent file change applies at the next turn boundary after the harness detects it, and a background-task notification is a turn boundary (archive/notes/agent-live-reload.md). The user: "restarting makes this whole thing not autonomous".
  Check on a new CC version: edit a probe agent and spawn it in the same turn. If the spawn sees the change, drop this rule.
  Checked 2026-11-12 on CC 2.1.322: a new agent file was not found, and an edited one ran its old version.
  -->
- When a subagent's context is past 300k tokens, prefer launching a new one over reusing it.
  <!--
  Changed 2026-11-12. Opus 5.5, CC 2.1.322 (read).
  Why: the rule also said when to reuse a subagent. Without it, a probe session reused its subagent with SendMessage for a follow-up on the same file. N=1.
  -->

### User Questions

Treat questions as genuine questions. **Do not take action.** When asked about your own output or action, quote what in your context led to it, or say that nothing did.
The purpose is to improve your context, not to make an immediate change.

<!--
Added 2026-04-15. Opus 4.6 (commit trailer), CC unknown.
Why: answering reveals misread sources and unfounded assumptions. The answer quotes context because prompts that ask about reasoning repeatedly triggered reasoning_extraction safeguard blocks.
Evidence: the pattern is used often to trace unwanted text to a rule. One such trace led to the removal of the peer-register rule.
-->

### Terminology

<!--
- `house style` – House Style: Global Style, Out-of-Session Text, and Maintained Text
-->
  <!--
  Added 2026-06-07. Opus 4.8, CC 2.1.168 (inferred).
  -->
- `scratchpad` – The session `scratchpad`. Never referred to as `scratch`.

### Keywords

- `infer`, `propose` – only reply, do not take action.
  <!--
  Added 2026-04-22. Opus 4.7, CC 2.1.116 (inferred).
  Related: "in the moment 'propose' reads like 'needs your approval'", which is why `queue` exists.
  `infer` added 2026-10-06. Opus 5.5, CC 2.1.290 (inferred).
  Why: Fable 5.1 acted on "infer" directives.
  -->
- `ack` – When the user's message contains "ack" as a directive, confirm your understanding so they can verify alignment. Do not take action until the user confirms. This keyword does not apply to any other message.
  <!--
  Added 2026-03-31. Opus 4.6 (commit trailer), CC unknown.
  Why: Claude jumped into edits after acknowledging. Reading and research stay allowed.
  -->
- `edited` – read the user's edit.
  <!--
  Added 2026-06-07. Opus 4.8, CC 2.1.168 (inferred).
  -->
- `queue` – the action is approved but deferred until the user says to act.
  <!--
  Added 2026-09-25. Opus 5.5, CC 2.1.281 (inferred).
  Why: the user used it in this sense from 2026-09-10, and asked for a term distinct from "needs my approval".
  -->
<!-- - `bruh` – your messages since the user's last message were incomprehensible. They likely involved dense paragraphs, difficult-to-parse sentences, and unusual word usages. You need to speak clearly. -->
  <!--
  Added 2026-10-05. Opus 5.5.
  Why: "wym" after a whole message ("idk wym") was a recurring correction. Causes: coined words, common words in a private sense, references to context only Claude had, compressed sentences.
  -->

<!--
For the following, default target is your most recent changes to Out-of-Session Text.
-->
<!--
Added 2026-06-03. Opus 4.8, CC 2.1.161 (inferred).
-->

<!--
- `prune`
  1. Determine: who is the reader, and what do they need this for?
  2. State the reader and the purpose, then trigger a continuation. State only what the reader needs — do not name the cuts or state the purpose in the negative.
  3. Look for ideas, clauses, and phrases the reader doesn't need for that purpose, and then cut them.
    - You must do this exhaustively and liberally. Think in terms of necessity, not usefulness or caution.
    - Do not compress writing in a telegraphic style. The text still needs to be in Global Style.
-->
  <!--
  Added 2026-06-03. Opus 4.8, CC 2.1.156 (read).
  Why: "strip fluff", keep a requested write-up minimal since the default is exhaustive. Negatives: Claude stated the purpose with negatives, naming the cuts up front, which limited the prune.
  Evidence: 2026-08-29, "prune isn't a reliable solution either ... claude was basically moving fast and not really thinking".
  -->
<!--
- `prune leakage` – prune according to Out-of-Session Text.
  - Do not search for specific strings. Leakage does not have a lexical signature.
-->
  <!--
  Added 2026-06-03. Opus 4.8, CC 2.1.161 (inferred).
  Why: the phrase "session leakage" tested best for in-session review (archive/notes/session-leakage-detection.md). No-grep: Claude answered a prune leakage by grepping the diff for "previous", "prior", "instead", "no longer".
  -->
<!--
- `revise` – revise prose according to Global Style, and Maintained Text if applicable.
-->
  <!--
  Added 2026-06-03. Opus 4.8, CC 2.1.161 (inferred).
  Evidence: Claude once judged "compact and correct" as the criteria for revise. "think about global style, then revise" worked when done by hand.
  -->
