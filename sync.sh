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

# An instructions file without its front matter and maintainer comments.
build_instructions() {
  perl -0pe 's/\A---\n.*?\n---\n//s' "$1" | strip_comments /dev/stdin
}

# Remove the built-in git instructions and git status snapshot from Claude's
# context, and append instructions/git.md to the deployed CLAUDE.md in their
# place. Set empty to keep the built-in ones; the next sync restores them.
NO_GIT_SNAPSHOT=1

# Claude Code caps a hook's output at this many characters.
HOOK_OUTPUT_CAP=10000

# The Session Interaction section, which a SessionStart hook prints to each
# top-level session. A target whose hook is not in place gets the section in
# its CLAUDE.md instead.
BUILT_SECTION="$(mktemp)"
build_instructions "$REPO_DIR/instructions/session-interaction.md" > "$BUILT_SECTION"

# Two forms of the deployed CLAUDE.md: without the section, and with it.
BUILT_CLAUDE="$(mktemp)"
build_instructions "$REPO_DIR/instructions/global-claude.md" > "$BUILT_CLAUDE"
if [ -n "$NO_GIT_SNAPSHOT" ]; then
  printf '\n' >> "$BUILT_CLAUDE"
  build_instructions "$REPO_DIR/instructions/git.md" >> "$BUILT_CLAUDE"
fi
BUILT_CLAUDE_WITH_SECTION="$(mktemp)"
{ cat "$BUILT_CLAUDE"; printf '\n'; cat "$BUILT_SECTION"; } > "$BUILT_CLAUDE_WITH_SECTION"
trap 'rm -f "$BUILT_SECTION" "$BUILT_CLAUDE" "$BUILT_CLAUDE_WITH_SECTION"' EXIT

deploy() {
  local TARGET="$1"

  rsync -av "$BUILT_SECTION" "$TARGET/session-interaction.md"

  mkdir -p "$TARGET/scripts"
  rsync -av "$REPO_DIR/scripts/" "$TARGET/scripts/"
  chmod +x "$TARGET/scripts"/*.sh

  # Each mods/<name>/ deploys as mods/<name>/ and loads through CLAUDE_CODE_PLUGIN_DIRS below.
  # Claude Code writes tsconfig.json and .claude-plugin/types/ into each mod it loads; those are left alone.
  # macOS rsync rewrites the metadata of unchanged files, which makes Claude Code reload every mod,
  # so the copy runs only when the contents differ.
  mkdir -p "$TARGET/mods"
  if ! diff -rq -x tsconfig.json -x types "$REPO_DIR/mods" "$TARGET/mods" > /dev/null; then
    rsync -av --delete --exclude tsconfig.json --exclude .claude-plugin/types "$REPO_DIR/mods/" "$TARGET/mods/"
  fi

  # Each skills/<name>.md deploys as skills/<name>/SKILL.md, the form Claude Code loads,
  # without its maintainer comments.
  for skill in "$REPO_DIR"/skills/*.md; do
    [ -e "$skill" ] || continue
    name="$(basename "$skill" .md)"
    mkdir -p "$TARGET/skills/$name"
    strip_comments "$skill" > "$TARGET/skills/$name/SKILL.md"
    # A folder of the same name holds the skill's files, deployed beside SKILL.md.
    if [ -d "$REPO_DIR/skills/$name" ]; then
      rsync -av --exclude __pycache__ "$REPO_DIR/skills/$name/" "$TARGET/skills/$name/"
    fi
  done

  # Idempotent settings.json patches so behavior lands wired, not just deployed:
  # - Register the notification-sound Stop hook if absent.
  # - Register the permission/idle Notification hook (Ping sound) if absent.
  # - Reconcile the UserPromptSubmit hooks to KEYWORD_HOOK.
  # - Reconcile the no-poll-wait PreToolUse gate to POLL_HOOK.
  # - Reconcile the no-broad-search PreToolUse gate to BROAD_HOOK.
  # - Reconcile the compact-instructions PreCompact hook to COMPACT_HOOK.
  # - Reconcile the session-interaction SessionStart hook to SESSION_HOOK.
  # - Point statusLine.command at the deployed status bar script.
  # - Suppress the Claude-Session trailer on commits and PRs.
  # - Default CLAUDE_CODE_FORK_SUBAGENT=1, the gate for the `fork` subagent type.
  # - Default CLAUDE_CODE_SUBAGENT_MODEL=opus, the model subagents run on.
  # - Set CLAUDE_CODE_ENABLE_FUNCTION_HOOKS=1, the gate for mods.
  # - Add each deployed mod's folder to CLAUDE_CODE_PLUGIN_DIRS.
  # - Reconcile CLAUDE_CODE_DISABLE_GIT_INSTRUCTIONS to NO_GIT_SNAPSHOT.
  SETTINGS="$TARGET/settings.json"
  STOP_CMD="bash ~/.claude/scripts/notification-sound.sh"
  NOTIF_CMD="bash ~/.claude/scripts/notification-sound-permission.sh"
  OLD_NOTIF_CMD="afplay /System/Library/Sounds/Ping.aiff"
  STATUSLINE_CMD="bash ~/.claude/scripts/statusline-command.sh"
  # UserPromptSubmit hooks, each reconciled by its marker. Set a switch empty to
  # disable that hook; the next sync removes it.
  # Earlier deploys registered a headline reminder hook under this marker. It is removed.
  HEADLINE_MARKER="claude-config:prompt-reminder"
  # Keyword lines when the prompt contains a keyword. See scripts/prompt-keywords.sh.
  KEYWORD_HOOK=1
  KEYWORD_MARKER="claude-config:prompt-keywords"
  KEYWORD_CMD="bash ~/.claude/scripts/prompt-keywords.sh # $KEYWORD_MARKER"
  # PreToolUse gate on timed waits and poll loops. See scripts/no-poll-wait.sh.
  POLL_HOOK=1
  POLL_MARKER="claude-config:no-poll-wait"
  POLL_CMD="bash ~/.claude/scripts/no-poll-wait.sh # $POLL_MARKER"
  # PreToolUse gate on searches over the whole disk or home directory. See scripts/no-broad-search.sh.
  BROAD_HOOK=1
  BROAD_MARKER="claude-config:no-broad-search"
  BROAD_CMD="bash ~/.claude/scripts/no-broad-search.sh # $BROAD_MARKER"
  # PreCompact instructions for the compaction summarizer. See scripts/compact-instructions.sh.
  COMPACT_HOOK=1
  COMPACT_MARKER="claude-config:compact-instructions"
  COMPACT_CMD="bash ~/.claude/scripts/compact-instructions.sh # $COMPACT_MARKER"
  # SessionStart hook that prints the Session Interaction section. See scripts/session-interaction.sh.
  SESSION_HOOK=1
  SESSION_MARKER="claude-config:session-interaction"
  SESSION_CMD="bash ~/.claude/scripts/session-interaction.sh # $SESSION_MARKER"
  MOD_DIRS=()
  for mod in "$REPO_DIR"/mods/*/; do
    [ -e "$mod" ] || continue
    MOD_DIRS+=("$TARGET/mods/$(basename "$mod")")
  done
  MOD_DIRS_JSON=$(printf '%s\n' "${MOD_DIRS[@]}" | jq -R . | jq -s 'map(select(length > 0))')
  if [ -f "$SETTINGS" ]; then
    patched=$(jq --argjson mod_dirs "$MOD_DIRS_JSON" --arg stop_cmd "$STOP_CMD" --arg notif_cmd "$NOTIF_CMD" --arg old_notif_cmd "$OLD_NOTIF_CMD" --arg statusline_cmd "$STATUSLINE_CMD" --arg headline_marker "$HEADLINE_MARKER" --arg keyword_cmd "$KEYWORD_CMD" --arg keyword_marker "$KEYWORD_MARKER" --arg keyword_on "$KEYWORD_HOOK" --arg poll_cmd "$POLL_CMD" --arg poll_marker "$POLL_MARKER" --arg poll_on "$POLL_HOOK" --arg broad_cmd "$BROAD_CMD" --arg broad_marker "$BROAD_MARKER" --arg broad_on "$BROAD_HOOK" --arg compact_cmd "$COMPACT_CMD" --arg compact_marker "$COMPACT_MARKER" --arg compact_on "$COMPACT_HOOK" --arg session_cmd "$SESSION_CMD" --arg session_marker "$SESSION_MARKER" --arg session_on "$SESSION_HOOK" --arg no_git_snapshot "$NO_GIT_SNAPSHOT" '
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
      | (if ($keyword_on | length) > 0 then
           .hooks.UserPromptSubmit += [{hooks: [{type: "command", command: $keyword_cmd}]}]
         else . end)
      | (if (.hooks.UserPromptSubmit | length) == 0 then del(.hooks.UserPromptSubmit) else . end)
      # Reconcile the marked PreToolUse gates the same way.
      | .hooks.PreToolUse //= []
      | .hooks.PreToolUse |= map(.hooks |= map(select((.command // "") | (contains($poll_marker) or contains($broad_marker)) | not)))
      | .hooks.PreToolUse |= map(select((.hooks // []) | length > 0))
      | (if ($poll_on | length) > 0 then
           .hooks.PreToolUse += [{matcher: "Bash|Monitor", hooks: [{type: "command", command: $poll_cmd}]}]
         else . end)
      | (if ($broad_on | length) > 0 then
           .hooks.PreToolUse += [{matcher: "Bash", hooks: [{type: "command", command: $broad_cmd}]}]
         else . end)
      | (if (.hooks.PreToolUse | length) == 0 then del(.hooks.PreToolUse) else . end)
      # Reconcile the marked PreCompact hook the same way.
      | .hooks.PreCompact //= []
      | .hooks.PreCompact |= map(.hooks |= map(select((.command // "") | contains($compact_marker) | not)))
      | .hooks.PreCompact |= map(select((.hooks // []) | length > 0))
      | (if ($compact_on | length) > 0 then
           .hooks.PreCompact += [{hooks: [{type: "command", command: $compact_cmd}]}]
         else . end)
      | (if (.hooks.PreCompact | length) == 0 then del(.hooks.PreCompact) else . end)
      # Reconcile the marked SessionStart hook the same way.
      | .hooks.SessionStart //= []
      | .hooks.SessionStart |= map(.hooks |= map(select((.command // "") | contains($session_marker) | not)))
      | .hooks.SessionStart |= map(select((.hooks // []) | length > 0))
      | (if ($session_on | length) > 0 then
           .hooks.SessionStart += [{hooks: [{type: "command", command: $session_cmd}]}]
         else . end)
      | (if (.hooks.SessionStart | length) == 0 then del(.hooks.SessionStart) else . end)
      | .statusLine = ((.statusLine // {}) + {type: "command", command: $statusline_cmd})
      | .attribution = ((.attribution // {}) + {sessionUrl: false})
      | .env //= {}
      | .env.CLAUDE_CODE_FORK_SUBAGENT //= "1"
      | .env.CLAUDE_CODE_SUBAGENT_MODEL //= "opus"
      | .env.CLAUDE_CODE_ENABLE_FUNCTION_HOOKS = "1"
      | (if ($no_git_snapshot | length) > 0 then .env.CLAUDE_CODE_DISABLE_GIT_INSTRUCTIONS = "1"
         else del(.env.CLAUDE_CODE_DISABLE_GIT_INSTRUCTIONS) end)
      | (((.env.CLAUDE_CODE_PLUGIN_DIRS // "") | split(":") | map(select(length > 0))) as $dirs
         | ($dirs + ($mod_dirs - $dirs)) as $all
         | if ($all | length) > 0 then .env.CLAUDE_CODE_PLUGIN_DIRS = ($all | join(":")) else . end)
    ' "$SETTINGS")
    if [ "$patched" != "$(cat "$SETTINGS")" ]; then
      printf '%s\n' "$patched" > "$SETTINGS"
      echo "Updated $SETTINGS"
    fi
  fi

  # CLAUDE.md goes last, so it drops the section only when the hook can print it.
  local size
  size=$(wc -m < "$TARGET/session-interaction.md" | tr -d ' ')
  if [ "$size" -gt 0 ] && [ "$size" -le "$HOOK_OUTPUT_CAP" ] && [ -f "$SETTINGS" ] \
    && jq -e --arg cmd "$SESSION_CMD" '[.hooks.SessionStart[]?.hooks[]?.command] | any(. == $cmd)' "$SETTINGS" > /dev/null; then
    rsync -av "$BUILT_CLAUDE" "$TARGET/CLAUDE.md"
  else
    echo "Warning: the session-interaction hook is not in place for $TARGET, so its CLAUDE.md keeps the Session Interaction section." >&2
    rsync -av "$BUILT_CLAUDE_WITH_SECTION" "$TARGET/CLAUDE.md"
  fi

  echo "Synced to $TARGET"
}

for target in "${TARGETS[@]}"; do
  deploy "$target"
done
