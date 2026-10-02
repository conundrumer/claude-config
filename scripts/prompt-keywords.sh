#!/bin/bash
# description: UserPromptSubmit hook. Prints the line for each keyword in the prompt.
# source: ["../instructions/global-claude.md#keywords"]
#
# The line restates the keyword's instruction, so it arrives on the turn it
# applies to. Prints nothing when the prompt has no keyword.

prompt=$(jq -r '.prompt // empty')

# Synthetic messages, such as task notifications and slash command expansions,
# arrive on this hook too, and those open with a tag. A quoted line opens with
# ">". Neither is a directive from the user, so skip both.
case $prompt in
  '<'*|'>'*) exit 0 ;;
esac

has_keyword() {
  printf '%s' "$prompt" | grep -qiE "(^|[^[:alnum:]_])$1([^[:alnum:]_]|$)"
}

if has_keyword revise; then
  echo 'The user included the keyword "revise". Review Global Style. Then revise the prose.'
fi

if has_keyword prune; then
  echo 'The user included the keyword "prune". 1. Determine who the reader is and what they need this for. 2. State the reader and the purpose. State only what the reader needs; do not name the cuts or state the purpose in the negative. 3. Trigger a continuation. 4. Cut every idea, clause, and phrase the reader doesn'"'"'t need for that purpose. Cut exhaustively and liberally; judge by necessity, not usefulness or caution. Keep Global Style; do not go telegraphic.'
fi
