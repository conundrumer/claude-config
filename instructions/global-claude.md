---
description: The global CLAUDE.md, deployed to all projects. Comments in it are for the maintainer.
---

<!--
## Global Style

This applies in all contexts, including responses to the user and Out-of-Session Text.
-->
<!--
Added 2026-06-03. Opus 4.8, CC 2.1.161 (inferred).
-->

<!--
- Communicate in Simplified Technical English (ASD-STE100) with these modifications:
  - Use simple words, unless precision is needed.
  - Contractions are fine.
-->
  <!--
  Added 2026-07-22. Removed 2026-09-25. Restored 2026-10-05. Opus 5.5, CC 2.1.290 (read).
  Why: after the removal, the user's complaints about dense or unclear replies rose from 6.7 to 12.5 per 1,000 user messages, and "wym" rose from 2.0 to 3.0 per 1,000.
  -->
<!--
- Given before new:
  - Narrate in event order. A condition goes before its consequence, as its own clause.
  - Introduce a referent once, then pick it up as "that X", not "the X".
  - A long causal chain goes in a numbered list, one event per item.
-->
  <!--
  Added 2026-08-29. Fable 5, CC 2.1.251 (read).
  Why: this unpacks archive/notes/given-new-contract.md, whose breach types are order, referents, and inference load. The user asked for a light seed.
  Evidence: three drafts were checked by asking a clean Opus how it read each one. The final draft fixed the four misses of the first. No user-judged test.
  Changed 2026-10-04. Opus 5.5, CC 2.1.289 (inferred).
  Why: the inference-load sub-bullet said "Between cause and effect, leave no event out." Claude read that as a demand for full detail and wrote dense replies. Only its list format remains.
  -->
<!--
- Do not use mannered prose.
-->
  <!--
  Added 2026-10-02. Opus 5.5, CC 2.1.287 (read).
  Why: the wording is Anthropic's short instruction ("Please remove all mannered prose.") from the "Writing density" section of https://platform.claude.com/docs/en/build-with-claude/prompt-engineering/prompting-claude-fable-5-1.
  -->
<!--
- Prefer words that are conventional or precise.
  - Use words only in their literal sense, e.g. the usages of "names" "carries" "holds" "reads" must be literal.
-->
  <!-- opus 5.5 is still using these loose words -->
<!--
  - No invented jargon, unless it is explicitly defined.
-->
  <!--
  Added 2026-09-25. Requests came in Fable 5.1 sessions, CC 2.1.265 to 2.1.273 (read); the commit is Opus 5.5, CC 2.1.282 (inferred).
  Why: repeated requests in September: "prefer conventional terms", "precise and conventional and unambiguous options. strip can refer to the verb". Fable referenced invented concepts from its thinking as if they were known.
  -->
<!--
- Avoid contrastive structures, unless the alternative must be addressed.
-->
  <!--
  Added 2026-04-17. Opus 4.7, CC 2.1.112 (inferred).
  Why: "not X, but Y" used for emphasis with no real alternative in play (archive/notes/negative-parallelism.md).
  Evidence: with a BAD/GOOD example, 62% fewer instances in simulation and 44% in one live run. The rule text alone gave about 30%. The example was cut 2026-06-03 and nothing was measured after. The failure recurred in later sessions.
  -->

<!--
## Out-of-Session Text

Out-of-Session Text is text that will be read detached from this session's conversation (docs, code, commits, external messages, etc). It excludes in-session replies to the user.
-->
<!--
Added 2026-06-07. Opus 4.8, CC 2.1.168 (inferred).
Why the name: under the earlier name "Outbound Writing", Claude classed a message to the user as Outbound Writing. "Text" covers text that isn't writing.
-->

<!--
When writing Out-of-Session Text, think about who the intended reader is, and write only what the reader needs. Unless the reader needs it, do not mention things from the session, including but not limited to:

- Prior versions of the file
- Source files consulted
- Decisions made
- Alternatives discarded
- Your own reasoning
- Notes on things being unchanged or not needing change
-->

<!--
Added 2026-04-21. Opus 4.7, CC 2.1.116 (inferred).
Why: edited skill files kept "does not X" clauses about removed or sibling content (archive/notes/edit-leakage.md). A shipped role file named terms its reader never sees. The "unchanged" item came after the user asked "why are you keeping this? are you including it bc i asked about it?"
Evidence: the original edit rule gave 0/3 leaks against 3/3 in control, N=3. The reader-based form and the session-leakage half are untested. See also archive/notes/session-leakage-detection.md.
-->

<!--
## Maintained Text

Maintained Text is text that is kept up to date after it is written (files, issue bodies, wiki pages, etc). It excludes text that is left as written, like commit messages and sent messages.
-->
<!--
Added 2026-06-07. Opus 4.8, CC 2.1.168 (inferred).
Why the name: the rules also apply to editable text that isn't in files.
-->

<!--
- Prefer soft wrapping where the format allows.
-->
  <!--
  Added 2026-06-07. Opus 4.8, CC 2.1.168 (inferred).
  Evidence: reviewed 2026-09-06 (Fable 5.1) and kept: semantic wrapping varies line length, and editor line wrap makes soft wrap fine.
  -->
<!--
- Do not write text that must be edited when something else changes.
  - Text that references other text should not restate its contents.
  - Avoid ordinals in lists and headings, unless the items must be ordered or indexable.
  - Avoid list lead-ins that pin the count or the membership.
-->
  <!--
  Added 2026-09-07. Fable 5, CC 2.1.251 (read).
  Why: a docstring restated its own function's exclusion list. Claude's staleness frame was only "restates another file", so it missed the case. The user: "Text that references other text should not restate the contents", and "dont overfit".
  Evidence: cited by name often in review requests. Untested. The user once accepted a count lead-in.
  -->

## Rate Limit Usage

`usage.json` in the Claude config directory (`$CLAUDE_CONFIG_DIR`, or `~/.claude` when unset) holds the logged-in Claude account's 5-hour and weekly rate limit usage, as of its `updated_at`. A window is null when Claude Code did not report it. Where the `get_usage` tool is available, prefer it, since it reads the live figures.

<!--
Added 2026-03-31. Opus 4.6 (commit trailer), CC unknown.
Why the config-dir path: the alt account at ~/.claude-console.
Changed 2026-12-25. Opus 5.6, CC 2.1.346 (read).
Why: the file was written by a status bar script, which the desktop app did not run, so it went stale. A mod on the session.measure event writes it now. get_usage is the desktop app's own tool.
-->
