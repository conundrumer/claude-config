#!/bin/bash
# description: Stop hook. Plays the macOS system sound named on the last line of the response.
# source: ["../instructions/global-claude.md#session-interaction"]
#
# The last non-empty line of the assistant's last message names the sound. Surrounding
# punctuation and whitespace are ignored, so `*glass*`, `glass`, and `*&glass*`
# all reach Glass.aiff. Anything else → Morse.

SOUNDS_DIR="/System/Library/Sounds"
ABSENT="Morse"

name=$(jq -r '.last_assistant_message // empty' | awk 'NF{l=$0} END{print l}' \
  | sed -E 's/^[^a-zA-Z]+//; s/[^a-zA-Z]+$//')

sound="$ABSENT"
if printf '%s' "$name" | grep -qE '^[a-z]+$'; then
  cap=$(printf '%s' "$name" | awk '{print toupper(substr($0,1,1)) substr($0,2)}')
  [ -f "$SOUNDS_DIR/${cap}.aiff" ] && sound="$cap"
fi

# Background afplay so the hook returns immediately and doesn't gate end-of-turn.
afplay "$SOUNDS_DIR/${sound}.aiff" </dev/null >/dev/null 2>&1 &
