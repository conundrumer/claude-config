#!/bin/bash
# description: PreToolUse hook for Bash and Monitor. Denies timed waits and poll loops on harness-tracked work.
# source: ["../instructions/global-claude.md#session-interaction"]
#
# Denying the wait makes the agent end its turn, so the harness can re-invoke it.
#
# A wait on something the harness does not track is allowed when the call
# states that condition:
# - Bash: lead the command with the statement  : 'unattended-wait: <reason>';
# - Monitor: include  unattended-wait: <reason>  in the description.

input=$(cat)
tool=$(printf '%s' "$input" | jq -r '.tool_name // empty')

deny() {
  jq -n --arg reason "$1" '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $reason}}'
  exit 0
}

end_turn="Otherwise, end your turn now. When background work finishes, the harness re-invokes you, so ending the turn is the correct action, not stopping short. Do not substitute another wait: no backgrounded sleep, no Monitor for a single completion, no re-reading a task output file, no no-op commands."

if [ "$tool" = Bash ]; then
  cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // ""')
  bg=$(printf '%s' "$input" | jq -r '.tool_input.run_in_background // false')

  # The stated condition, as a leading no-op statement with a reason.
  if printf '%s' "$cmd" | grep -qE "^[[:space:]]*:[[:space:]]+['\"]?unattended-wait:[[:space:]]*[^;]{4,}"; then
    exit 0
  fi

  waits=0
  # A sleep of 10 seconds or more, as any statement.
  printf '%s' "$cmd" | grep -qE '(^|[;&|({])[[:space:]]*sleep[[:space:]]+([1-9][0-9]|[0-9]{3,}|[0-9]+(\.[0-9]+)?[mhd])' && waits=1
  # A loop that sleeps.
  printf '%s' "$cmd" | grep -qE '(^|[^[:alnum:]_])(while|until|for)([^[:alnum:]_]|$)' \
    && printf '%s' "$cmd" | grep -qE '(^|[^[:alnum:]_])sleep([^[:alnum:]_]|$)' && waits=1
  # A backgrounded sleep of any length.
  [ "$bg" = true ] && printf '%s' "$cmd" | grep -qE '(^|[^[:alnum:]_])sleep([^[:alnum:]_]|$)' && waits=1
  # A bare no-op.
  printf '%s' "$cmd" | grep -qE '^[[:space:]]*(true|:)[[:space:]]*$' && waits=1

  if [ "$waits" = 1 ]; then
    deny "Blocked: this command waits by timer or poll loop. Subagents, background Bash, and tasks are harness-tracked and never need a wait. If you wait on something the harness does not track (an external system, or an explicit user request to wait), state that condition and re-run the command with this leading statement: : 'unattended-wait: <what you wait on, and why the harness will not re-invoke you for it>'; <command>. $end_turn"
  fi
  exit 0
fi

if [ "$tool" = Monitor ]; then
  desc=$(printf '%s' "$input" | jq -r '.tool_input.description // ""')
  cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // ""')

  # A Monitor on a task output file duplicates the harness notification,
  # regardless of any stated condition.
  if printf '%s' "$cmd" | grep -qE 'tasks/[^[:space:]]*\.output'; then
    deny "Blocked: this Monitor reads a task output file. That task is harness-tracked; when it completes, you get one notification. $end_turn"
  fi

  if printf '%s' "$desc" | grep -qE 'unattended-wait:[[:space:]]*.{4,}'; then
    exit 0
  fi

  deny "Blocked: Monitor is for event streams the harness does not track. Subagent and background-task completion is harness-tracked, and the harness already delivers that notification; a Monitor for it duplicates it. If this Monitor watches something else, state that condition: call Monitor again with unattended-wait: <what it watches, and why the harness will not notify you on its own> in the description. $end_turn"
fi

exit 0
