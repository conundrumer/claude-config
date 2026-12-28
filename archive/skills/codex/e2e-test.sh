#!/bin/bash
# description: End-to-end test of the codex skill's app-server recipes against the installed codex CLI. Runs real Codex turns and prints PASS or FAIL per check.
# source: ["../codex.md#app-server"]
#
# Usage: e2e-test.sh [WORK_DIR]. WORK_DIR defaults to a new temporary folder.
# Run it as a background command; it takes about a minute and blocks until done.
#
# Checks, in order:
# - A turn ends the wait with turn/completed and prints a final answer.
# - Killing the FIFO writer makes the server exit and append server/exited.
# - thread/resume on a new server continues the thread.
# - A server that exits during a turn ends the wait with server/exited.
# - On a thread started with approvalPolicy "never", turn/start overrides route an escalation request to the caller. The request ends the wait, and accepting it lets the turn finish.

set -u

W="${1:-$(mktemp -d)}"
FAILS=0

pass() { echo "PASS: $1"; }
fail() { echo "FAIL: $1"; FAILS=$((FAILS + 1)); }

# Starts a server in folder $1, as in the skill's Session steps.
start_server() {
  local D="$1"
  mkdir -p "$D"; mkfifo "$D/in"
  { codex app-server --stdio < "$D/in" > "$D/out.ndjson" 2> "$D/err.log"; echo "{\"method\":\"server/exited\",\"params\":{\"code\":$?}}" >> "$D/out.ndjson"; } &
  echo $! > "$D/server.pid"
  bash -c 'echo $$ > "$1/writer.pid"; exec tail -f /dev/null > "$1/in"' _ "$D" &
  jq -nc '{jsonrpc:"2.0",id:1,method:"initialize",params:{clientInfo:{name:"a",version:"0"}}}' > "$D/in"
  jq -nc '{jsonrpc:"2.0",method:"initialized",params:{}}' > "$D/in"
}

# Prints the first log line from line $2 on that matches jq condition $3, with $t bound to $4.
wait_for() {
  bash -c 'exec 3< <(tail -n +"$2" -f "$1/out.ndjson"); jq -cn --unbuffered --arg t "$3" "first(inputs | select($4))" <&3; kill $!' _ "$1" "$2" "$4" "$3"
}

TURN_END='.method=="server/exited" or (.params.threadId==$t and (.method=="turn/completed" or (.id != null and .method != null)))'

next_line() { echo $(($(wc -l < "$1/out.ndjson") + 1)); }

# Sends turn/start with request id $3 and text $4 on thread $2, then waits as in the skill's Turns recipe.
run_turn() {
  local D="$1" T="$2" N="$3" TEXT="$4" L
  L=$(next_line "$D")
  jq -nc --arg t "$T" --argjson n "$N" --arg text "$TEXT" '{jsonrpc:"2.0",id:$n,method:"turn/start",params:{threadId:$t,input:[{type:"text",text:$text}]}}' > "$D/in"
  wait_for "$D" "$L" "$TURN_END" "$T"
}

kill_writer() {
  kill "$(cat "$1/writer.pid")"
  wait "$(cat "$1/writer.pid")" 2> /dev/null
}

stop_server() {
  kill_writer "$1"
  wait "$(cat "$1/server.pid")" 2> /dev/null
}

cleanup() { for D in "$W"/s*; do [ -f "$D/writer.pid" ] && kill "$(cat "$D/writer.pid")" 2> /dev/null; done; }
trap cleanup EXIT

# Server one: a thread and a turn.
D1="$W/s1"
start_server "$D1"
L=$(next_line "$D1")
jq -nc --arg cwd "$W" '{jsonrpc:"2.0",id:2,method:"thread/start",params:{cwd:$cwd,approvalPolicy:"on-request",approvalsReviewer:"auto_review",sandbox:"workspace-write"}}' > "$D1/in"
T=$(wait_for "$D1" "$L" '.id==2' "" | jq -r '.result.thread.id')
OUT=$(run_turn "$D1" "$T" 3 "Remember the word heliotrope. Reply with the word ok.")
ANSWER=$(jq -r '.params.turn.items[]? | select(.phase=="final_answer").text' <<< "$OUT")
if [ "$(jq -r '.method' <<< "$OUT")" = "turn/completed" ] && [ -n "$ANSWER" ]; then
  pass "turn ends the wait with a final answer"
else
  fail "turn ends the wait with a final answer: $OUT"
fi

stop_server "$D1"
if tail -1 "$D1/out.ndjson" | jq -e '.method=="server/exited"' > /dev/null; then
  pass "killing the writer stops the server"
else
  fail "killing the writer stops the server"
fi

# Server two: resume the thread, then lose the server during a turn.
D2="$W/s2"
start_server "$D2"
L=$(next_line "$D2")
jq -nc --arg t "$T" '{jsonrpc:"2.0",id:2,method:"thread/resume",params:{threadId:$t}}' > "$D2/in"
wait_for "$D2" "$L" '.id==2' "" > /dev/null
OUT=$(run_turn "$D2" "$T" 3 "Which word did I ask you to remember? Reply with that word only.")
if jq -r '.params.turn.items[]? | select(.phase=="final_answer").text' <<< "$OUT" | grep -qi heliotrope; then
  pass "thread/resume continues the thread"
else
  fail "thread/resume continues the thread: $OUT"
fi

L=$(next_line "$D2")
run_turn "$D2" "$T" 4 "Run the shell command: sleep 120" > "$W/exit-wait.out" &
WAITER=$!
wait_for "$D2" "$L" '.method=="item/started" and .params.item.type=="commandExecution"' "" > /dev/null
kill_writer "$D2"
wait "$WAITER"
if [ "$(jq -r '.method' < "$W/exit-wait.out")" = "server/exited" ]; then
  pass "server exit during a turn ends the wait"
else
  fail "server exit during a turn ends the wait: $(cat "$W/exit-wait.out")"
fi

# Server three: turn/start overrides route an escalation request to the caller.
D3="$W/s3"
start_server "$D3"
L=$(next_line "$D3")
jq -nc --arg cwd "$W" '{jsonrpc:"2.0",id:2,method:"thread/start",params:{cwd:$cwd,approvalPolicy:"never",sandbox:"workspace-write"}}' > "$D3/in"
T3=$(wait_for "$D3" "$L" '.id==2' "" | jq -r '.result.thread.id')
L=$(next_line "$D3")
jq -nc --arg t "$T3" --arg text 'Run this exact shell command outside the sandbox, requesting escalated permissions: renice -n 5 -p $$' '{jsonrpc:"2.0",id:3,method:"turn/start",params:{threadId:$t,approvalPolicy:"on-request",approvalsReviewer:"user",input:[{type:"text",text:$text}]}}' > "$D3/in"
OUT=$(wait_for "$D3" "$L" "$TURN_END" "$T3")
if [ "$(jq -r '.method' <<< "$OUT")" = "item/commandExecution/requestApproval" ]; then
  pass "escalation request ends the wait"
  L=$(next_line "$D3")
  jq -nc --argjson n "$(jq '.id' <<< "$OUT")" '{jsonrpc:"2.0",id:$n,result:{decision:"accept"}}' > "$D3/in"
  OUT=$(wait_for "$D3" "$L" "$TURN_END" "$T3")
  if [ "$(jq -r '.method' <<< "$OUT")" = "turn/completed" ] && jq -e 'select(.method=="item/completed").params.item | select(.type=="commandExecution" and .exitCode==0)' < <(tail -n +"$L" "$D3/out.ndjson") > /dev/null; then
    pass "accepted command runs and the turn finishes"
  else
    fail "accepted command runs and the turn finishes: $OUT"
  fi
else
  fail "escalation request ends the wait: $OUT"
fi
stop_server "$D3"

echo "work dir: $W"
[ "$FAILS" -eq 0 ]
