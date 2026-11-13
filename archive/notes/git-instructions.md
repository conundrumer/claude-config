---
description: A copy of Claude Code's built-in git instructions, all commented out, once appended to the deployed global CLAUDE.md.
---

<!-- - Interactive flags (`-i`, e.g. `git rebase -i`, `git add -i`) are not supported in this environment. -->
<!-- - Use the `gh` CLI for GitHub operations (PRs, issues, API). -->
<!-- - End git commit messages and PR bodies with the attribution lines given in the conversation's system-reminder, when one is present. -->
<!--
Added 2026-09-30. Opus 5.5, CC 2.1.286 (read).
Why: CLAUDE_CODE_DISABLE_GIT_INSTRUCTIONS is the only way to remove the git status snapshot from Claude's context, and it also removes the built-in git instructions. These rules are the built-in ones, copied word for word from the Bash tool description.
The attribution rule is commented out because no system-reminder gives attribution lines.
Evidence: the snapshot misled sessions in https://github.com/anthropics/claude-code/issues/89940 and https://github.com/anthropics/claude-code/issues/96990, went stale in https://github.com/anthropics/claude-code/issues/62947, and invalidated the prompt cache in https://github.com/anthropics/claude-code/issues/78720.
Commit rule moved to session-interaction.md 2026-10-11. Opus 5.5 (read).
Why: every subagent receives the global CLAUDE.md. A subagent whose procedure makes a commit, a merge script that commits, read the rule as forbidding that step and refused it. The user wanted the rule to bind only the top-level session.
-->
