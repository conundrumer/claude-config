#!/bin/bash
# description: Stop hook. Plays the macOS system sound named on the last line of the response.
# source: ["../instructions/session-interaction.md"]
#
# The last non-empty line of the assistant's last message names the sound. Surrounding
# punctuation, whitespace, and letter case are ignored, so `*glass*`, `glass`,
# `*&glass*`, and `*Glass*` all reach Glass.aiff. Anything else → Morse.

# A non-interactive session gets the instructions only on opt-in (see session-interaction.sh).
# Without them it names no sound, so it plays none.
case "${CLAUDE_CODE_ENTRYPOINT:-}" in
  sdk-*) [ "${CLAUDE_CONFIG_SESSION_INTERACTION:-}" = 1 ] || exit 0 ;;
esac

SOUNDS_DIR="/System/Library/Sounds"
ABSENT="Morse"

name=$(jq -r '.last_assistant_message // empty' | awk 'NF{l=$0} END{print l}' \
  | sed -E 's/^[^a-zA-Z]+//; s/[^a-zA-Z]+$//' | tr '[:upper:]' '[:lower:]')

sound="$ABSENT"
if printf '%s' "$name" | grep -qE '^[a-z]+$'; then
  cap=$(printf '%s' "$name" | awk '{print toupper(substr($0,1,1)) substr($0,2)}')
  [ -f "$SOUNDS_DIR/${cap}.aiff" ] && sound="$cap"
fi

# Background afplay so the hook returns immediately and doesn't gate end-of-turn.
afplay "$SOUNDS_DIR/${sound}.aiff" </dev/null >/dev/null 2>&1 &
