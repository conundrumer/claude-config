#!/bin/bash
# description: UserPromptSubmit hook. Prints the headline reminder.
# source: ["../global-claude.md#headline-continuation"]
#
# Set CLAUDE_NO_HEADLINE=1 in the session env to suppress it. A keyword line takes the headline's place,
# so the reminder is also skipped when prompt-keywords.sh has output for the
# prompt.

[ -z "${CLAUDE_NO_HEADLINE:-}" ] || exit 0

input=$(cat)
keyword_lines=$(printf '%s' "$input" | bash "$(dirname "$0")/prompt-keywords.sh")
[ -z "$keyword_lines" ] || exit 0

echo 'Headline-Continuation: Answer, then think.'
