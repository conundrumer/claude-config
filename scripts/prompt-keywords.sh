#!/bin/bash
# UserPromptSubmit hook. When the prompt contains a keyword, prints the line
# for that keyword, so the instruction arrives on the turn it applies to.
# Prints nothing otherwise.

prompt=$(jq -r '.prompt // empty')

has_keyword() {
  printf '%s' "$prompt" | grep -qiE "(^|[^[:alnum:]_])$1([^[:alnum:]_]|$)"
}

if has_keyword revise; then
  echo 'The user included the keyword "revise". Review Global Style. Then revise the prose.'
fi

if has_keyword prune; then
  echo 'The user included the keyword "prune". 1. Determine who the reader is and what they need this for. 2. State the reader and the purpose. State only what the reader needs; do not name the cuts or state the purpose in the negative. 3. Trigger a continuation. 4. Cut every idea, clause, and phrase the reader doesn'"'"'t need for that purpose. Cut exhaustively and liberally; judge by necessity, not usefulness or caution. Keep Global Style; do not go telegraphic.'
fi
