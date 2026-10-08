#!/bin/bash
# description: PreToolUse hook for Bash and Monitor. Denies timed waits and poll loops on harness-tracked work.
# source: ["../instructions/session-interaction.md"]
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

# The command text with quoted strings and heredoc bodies removed, so that the
# rules match only shell code. Each quoted string becomes an empty pair of
# quotes, and each heredoc body is dropped up to its terminator line.
# The scan is approximate:
# - It reads one character at a time, so a quote or << inside a $(...) or a
#   ${...} is treated as it would be at top level.
# - In $'...', a backslash-escaped quote ends the string early, since the scan
#   does not know the $'...' form.
# - A quote without its closing quote is kept as shell code, since the shell
#   would reject that command anyway.
# - A comment is kept as shell code, since a # inside a word does not start one.
strip_quoted() {
  printf '%s' "$1" | perl -0777 -ne '
    my $out = ""; my @tags;
    while (length) {
      if (s/\A\\.//s) { $out .= "_"; }
      elsif (s/\A\x27[^\x27]*\x27//) { $out .= "\x27\x27"; }
      elsif (s/\A"(?:[^"\\]|\\.)*"//s) { $out .= "\"\""; }
      elsif (s/\A<<<//) { $out .= "<<<"; }
      elsif (s/\A<<(-?)[ \t]*([\x27"]?)([A-Za-z_][A-Za-z0-9_]*)\2//) { $out .= "<<$3"; push @tags, [$1, $3]; }
      elsif (s/\A\n//) {
        $out .= "\n";
        for my $t (@tags) {
          my $indent = $t->[0] ? "\t*" : "";
          s/\A.*?^$indent\Q$t->[1]\E[ \t]*(?:\n|\z)//ms or $_ = "";
        }
        @tags = ();
      }
      else { s/\A(.)//s; $out .= $1; }
    }
    print $out;
  '
}

end_turn="Otherwise, end your turn now. When background work finishes, the harness re-invokes you, so ending the turn is the correct action, not stopping short. Do not substitute another wait: no backgrounded sleep, no Monitor for a single completion, no re-reading a task output file, no no-op commands."

if [ "$tool" = Bash ]; then
  cmd=$(printf '%s' "$input" | jq -r '.tool_input.command // ""')
  bg=$(printf '%s' "$input" | jq -r '.tool_input.run_in_background // false')

  # The stated condition, as a leading no-op statement with a reason.
  stated=0
  printf '%s' "$cmd" | grep -qE "^[[:space:]]*:[[:space:]]+['\"]?unattended-wait:[[:space:]]*[^;]{4,}" && stated=1

  # Quoted text and heredoc bodies are data, not shell code.
  code=$(strip_quoted "$cmd")

  waits=0
  # A sleep of 10 seconds or more, as any statement.
  printf '%s' "$code" | grep -qE '(^|[;&|({])[[:space:]]*sleep[[:space:]]+([1-9][0-9]|[0-9]{3,}|[0-9]+(\.[0-9]+)?[mhd])' && waits=1
  # A loop that sleeps.
  printf '%s' "$code" | grep -qE '(^|[^[:alnum:]_])(while|until|for)([^[:alnum:]_]|$)' \
    && printf '%s' "$code" | grep -qE '(^|[^[:alnum:]_])sleep([^[:alnum:]_]|$)' && waits=1
  # A backgrounded sleep of any length.
  [ "$bg" = true ] && printf '%s' "$code" | grep -qE '(^|[^[:alnum:]_])sleep([^[:alnum:]_]|$)' && waits=1
  # A bare no-op.
  printf '%s' "$cmd" | grep -qE '^[[:space:]]*(true|:)[[:space:]]*$' && waits=1

  # A wait that reads a task output file duplicates the harness notification,
  # regardless of any stated condition, as in the Monitor branch.
  if { [ "$stated" = 1 ] || [ "$waits" = 1 ]; } && printf '%s' "$cmd" | grep -qE 'tasks/[^[:space:]]*\.output'; then
    deny "Blocked: this wait reads a task output file. That task is harness-tracked; when it completes, you get one notification. $end_turn"
  fi

  [ "$stated" = 1 ] && exit 0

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
