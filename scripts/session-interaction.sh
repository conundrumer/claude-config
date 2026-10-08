#!/bin/bash
# description: SessionStart hook. Prints the Session Interaction instructions to each top-level session.
# source: ["../instructions/session-interaction.md"]
#
# Subagents do not run SessionStart hooks, so they do not receive these instructions.
# The hook prints on every source: startup, resume, clear, compact, and fork.
# With no section file to print, it exits 2, and Claude Code shows the user a hook error notice.
#
# A non-interactive session (`claude -p` or the Agent SDK, whose entrypoint starts with
# `sdk-`) receives the instructions only when its caller sets
# CLAUDE_CONFIG_SESSION_INTERACTION=1. notification-sound.sh makes the same check.

case "${CLAUDE_CODE_ENTRYPOINT:-}" in
  sdk-*) [ "${CLAUDE_CONFIG_SESSION_INTERACTION:-}" = 1 ] || exit 0 ;;
esac

for dir in "${CLAUDE_CONFIG_DIR:-$HOME/.claude}" "$HOME/.claude"; do
  file="$dir/session-interaction.md"
  if [ -s "$file" ]; then
    cat "$file"
    exit 0
  fi
done

echo "session-interaction.sh: no session-interaction.md in ${CLAUDE_CONFIG_DIR:-$HOME/.claude} or $HOME/.claude" >&2
exit 2
