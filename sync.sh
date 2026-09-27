#!/usr/bin/env bash
# description: Deploys this repo into the Claude config dirs and patches their settings.json.

set -euo pipefail

REPO_DIR="$(cd "$(dirname "$0")" && pwd)"
# Config dirs to deploy to. Alt dirs are used via CLAUDE_CONFIG_DIR; the
# deployed commands still run the scripts under ~/.claude/scripts.
TARGETS=("$HOME/.claude" "$HOME/.claude-console")

# Drop the maintainer comments (HTML comments) and collapse the blank lines
# they leave behind.
strip_comments() {
  perl -0pe 's/[ \t]*<!--.*?-->\n?//gs; s/\n{3,}/\n\n/g; s/\A\n+//; s/\n+\z/\n/' "$1"
}

BUILT_CLAUDE="$(mktemp)"
strip_comments "$REPO_DIR/global-claude.md" > "$BUILT_CLAUDE"
trap 'rm -f "$BUILT_CLAUDE"' EXIT

deploy() {
  local TARGET="$1"

  rsync -av "$BUILT_CLAUDE" "$TARGET/CLAUDE.md"

  mkdir -p "$TARGET/scripts"
  rsync -av "$REPO_DIR/scripts/" "$TARGET/scripts/"
  chmod +x "$TARGET/scripts"/*.sh

  # Each skills/<name>.md deploys as skills/<name>/SKILL.md, the form Claude Code loads,
  # without its maintainer comments.
  for skill in "$REPO_DIR"/skills/*.md; do
    [ -e "$skill" ] || continue
    name="$(basename "$skill" .md)"
    mkdir -p "$TARGET/skills/$name"
    strip_comments "$skill" > "$TARGET/skills/$name/SKILL.md"
  done

  # Idempotent settings.json patches so behavior lands wired, not just deployed:
  # - Register the notification-sound Stop hook if absent.
  # - Register the permission/idle Notification hook (Ping sound) if absent.
  # - Reconcile the UserPromptSubmit hooks to HEADLINE_HOOK and KEYWORD_HOOK.
  # - Reconcile the no-poll-wait PreToolUse gate to POLL_HOOK.
  # - Point statusLine.command at the deployed status bar script.
  # - Suppress the Claude-Session trailer on commits and PRs.
  # - Default CLAUDE_CODE_FORK_SUBAGENT=1, the gate for the `fork` subagent type.
  # - Default CLAUDE_CODE_SUBAGENT_MODEL=opus, the model subagents run on.
  SETTINGS="$TARGET/settings.json"
  STOP_CMD="bash ~/.claude/scripts/notification-sound.sh"
  NOTIF_CMD="bash ~/.claude/scripts/notification-sound-permission.sh"
  OLD_NOTIF_CMD="afplay /System/Library/Sounds/Ping.aiff"
  STATUSLINE_CMD="bash ~/.claude/scripts/statusline-command.sh"
  # UserPromptSubmit hooks, each reconciled by its marker. Set a switch empty to
  # disable that hook; the next sync removes it.
  # Headline reminder on every prompt. See scripts/headline-reminder.sh.
  HEADLINE_HOOK=1
  HEADLINE_MARKER="claude-config:prompt-reminder"
  HEADLINE_CMD="bash ~/.claude/scripts/headline-reminder.sh # $HEADLINE_MARKER"
  # Keyword lines when the prompt contains a keyword. See scripts/prompt-keywords.sh.
  KEYWORD_HOOK=1
  KEYWORD_MARKER="claude-config:prompt-keywords"
  KEYWORD_CMD="bash ~/.claude/scripts/prompt-keywords.sh # $KEYWORD_MARKER"
  # PreToolUse gate on timed waits and poll loops. See scripts/no-poll-wait.sh.
  POLL_HOOK=1
  POLL_MARKER="claude-config:no-poll-wait"
  POLL_CMD="bash ~/.claude/scripts/no-poll-wait.sh # $POLL_MARKER"
  if [ -f "$SETTINGS" ]; then
    patched=$(jq --arg stop_cmd "$STOP_CMD" --arg notif_cmd "$NOTIF_CMD" --arg old_notif_cmd "$OLD_NOTIF_CMD" --arg statusline_cmd "$STATUSLINE_CMD" --arg headline_cmd "$HEADLINE_CMD" --arg headline_marker "$HEADLINE_MARKER" --arg headline_on "$HEADLINE_HOOK" --arg keyword_cmd "$KEYWORD_CMD" --arg keyword_marker "$KEYWORD_MARKER" --arg keyword_on "$KEYWORD_HOOK" --arg poll_cmd "$POLL_CMD" --arg poll_marker "$POLL_MARKER" --arg poll_on "$POLL_HOOK" '
      def has_stop:
        [.hooks.Stop[]?.hooks[]?.command] | any(. == $stop_cmd);
      def has_notif:
        [.hooks.Notification[]?.hooks[]?.command] | any(. == $notif_cmd);
      # Drop any prior inline Notification hook so we do not double-fire.
      (if .hooks.Notification then
         .hooks.Notification |= map(
           .hooks |= map(select(.command != $old_notif_cmd))
         ) | .hooks.Notification |= map(select((.hooks // []) | length > 0))
       else . end)
      | (if has_stop then .
         else
           .hooks //= {}
           | .hooks.Stop //= []
           | .hooks.Stop += [{hooks: [{type: "command", command: $stop_cmd}]}]
         end)
      | (if has_notif then .
         else
           .hooks //= {}
           | .hooks.Notification //= []
           | .hooks.Notification += [{hooks: [{type: "command", command: $notif_cmd}]}]
         end)
      # Reconcile each marked UserPromptSubmit hook: strip the prior one, re-add if enabled.
      | .hooks //= {}
      | .hooks.UserPromptSubmit //= []
      | .hooks.UserPromptSubmit |= map(.hooks |= map(select((.command // "") | (contains($headline_marker) or contains($keyword_marker)) | not)))
      | .hooks.UserPromptSubmit |= map(select((.hooks // []) | length > 0))
      | (if ($headline_on | length) > 0 then
           .hooks.UserPromptSubmit += [{hooks: [{type: "command", command: $headline_cmd}]}]
         else . end)
      | (if ($keyword_on | length) > 0 then
           .hooks.UserPromptSubmit += [{hooks: [{type: "command", command: $keyword_cmd}]}]
         else . end)
      | (if (.hooks.UserPromptSubmit | length) == 0 then del(.hooks.UserPromptSubmit) else . end)
      # Reconcile the marked PreToolUse gate the same way.
      | .hooks.PreToolUse //= []
      | .hooks.PreToolUse |= map(.hooks |= map(select((.command // "") | contains($poll_marker) | not)))
      | .hooks.PreToolUse |= map(select((.hooks // []) | length > 0))
      | (if ($poll_on | length) > 0 then
           .hooks.PreToolUse += [{matcher: "Bash|Monitor", hooks: [{type: "command", command: $poll_cmd}]}]
         else . end)
      | (if (.hooks.PreToolUse | length) == 0 then del(.hooks.PreToolUse) else . end)
      | .statusLine = ((.statusLine // {}) + {type: "command", command: $statusline_cmd})
      | .attribution = ((.attribution // {}) + {sessionUrl: false})
      | .env //= {}
      | .env.CLAUDE_CODE_FORK_SUBAGENT //= "1"
      | .env.CLAUDE_CODE_SUBAGENT_MODEL //= "opus"
    ' "$SETTINGS")
    if [ "$patched" != "$(cat "$SETTINGS")" ]; then
      printf '%s\n' "$patched" > "$SETTINGS"
      echo "Updated $SETTINGS"
    fi
  fi

  echo "Synced to $TARGET"
}

for target in "${TARGETS[@]}"; do
  deploy "$target"
done
