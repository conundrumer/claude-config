---
description: Instructions for using the `codex` CLI.
---

# codex

Dispatch on the app-server, which takes steering messages while a turn runs. Use `codex exec` for a short task that needs no steering.

## App-server

<!-- e2e-test.sh in the codex folder runs these recipes against the installed codex CLI. -->

### Session

The server must outlive a single tool call. So it reads from a FIFO and writes to a log, both in a scratchpad folder. Shell variables do not persist between tool calls, so write the folder's path out in full in each call.

A Bash hook refuses a command that leaves a process running after it ends. So start each long-lived process as a background command (`run_in_background`) with no `&`.

1. Make the folder and the FIFO, as an ordinary call.

   ```bash
   D=SCRATCHPAD/codex-NAME; mkdir -p "$D"; mkfifo "$D/in"
   ```

2. Start the server, as a background command. When the server exits, the command appends a `server/exited` line to the log.

   ```bash
   D=SCRATCHPAD/codex-NAME; codex app-server --stdio < "$D/in" > "$D/out.ndjson" 2> "$D/err.log"; echo "{\"method\":\"server/exited\",\"params\":{\"code\":$?}}" >> "$D/out.ndjson"
   ```

3. Start a process that keeps the FIFO's write end open, as a background command.

   ```bash
   D=SCRATCHPAD/codex-NAME; echo $$ > "$D/writer.pid"; exec tail -f /dev/null > "$D/in"
   ```

4. Initialize and start a thread, as an ordinary call.

   ```bash
   D=SCRATCHPAD/codex-NAME
   jq -nc '{jsonrpc:"2.0",id:1,method:"initialize",params:{clientInfo:{name:"a",version:"0"}}}' > "$D/in"
   jq -nc '{jsonrpc:"2.0",method:"initialized",params:{}}' > "$D/in"
   jq -nc --arg cwd "DIR" '{jsonrpc:"2.0",id:2,method:"thread/start",params:{cwd:$cwd,approvalPolicy:"on-request",approvalsReviewer:"auto_review",sandbox:"workspace-write"}}' > "$D/in"
   ```

Each request on a server needs its own `id`, and the response to it has the same `id`. A response is not in the log when the write returns, so read it on a later call. The thread id is at `select(.id==2).result.thread.id`.

The setup has failure modes that produce no error.

- A FIFO reaches end of input when its last writer closes. So without the process from step 3, the server exits after the first message.
- Shell quoting truncates a JSON line, and the server reports `Failed to deserialize JSONRPCMessage` on stderr while the caller sees nothing. Build every line with `jq -nc`.

### Turns

The harness does not track a turn inside the server. So send each `turn/start` from a background command that exits when that turn completes or sends the session a request. When it exits, the harness sends a task notification, and that notification wakes the session.

```bash
D=SCRATCHPAD/codex-NAME; T=THREAD_ID
L=$(($(wc -l < "$D/out.ndjson") + 1))
jq -nc --arg t "$T" --arg text "PROMPT" '{jsonrpc:"2.0",id:REQUEST_ID,method:"turn/start",params:{threadId:$t,input:[{type:"text",text:$text}]}}' > "$D/in"
bash -c 'exec 3< <(tail -n +"$2" -f "$1/out.ndjson"); jq -rn --unbuffered --arg t "$3" "$4" <&3; kill $!' _ "$D" "$L" "$T" \
  'first(inputs | select(.method=="server/exited" or (.params.threadId==$t and (.method=="turn/completed" or (.id != null and .method != null))))) | if .method=="turn/completed" then .method, .params.turn.status, (.params.turn.items[] | select(.phase=="final_answer").text) else . end'
```

The command prints the event that ended the wait. For `turn/completed`, it prints the turn's status and Codex's final answer.

- `L` is the first log line after the send. The wait reads from `L` and matches the thread id, so other turns and other threads on the same server do not end it.
- A line with both `id` and `method` is a request from the server, such as an approval request. To wait again after answering it, run the same wait with `L` taken just before the answer.
- Keep `tail -f` inside the process substitution, so that the command exits at the match.

While the turn runs, steer it from separate calls. Do not wait on the log with a sleep loop.

### Briefs

Nobody reads Codex's messages until its turn ends. So the brief lists the commands Codex may not run, and tells it to return those commands in its final answer and continue, without asking for permission.

### Commands outside the sandbox

The `workspace-write` sandbox denies `setpriority` and attaching to another process. So `nice` and profilers such as `sample` fail there, and the Codex config has no setting that allows them inside the sandbox.

Under `approvalPolicy: "on-request"`, Codex can ask to run one command outside the sandbox. `approvalsReviewer` picks who decides.

- `auto_review` — a Codex reviewer approves or denies the request. It counts the brief as the user's authorization. So the brief names each command that may run outside the sandbox, and tells Codex to request escalation for it.
- `user` — the request comes to the session as `item/commandExecution/requestApproval`, and the wait on the turn ends. Ask the user, then answer with the request's `id`: `jq -nc '{jsonrpc:"2.0",id:SERVER_REQUEST_ID,result:{decision:"accept"}}' > "$D/in"`. `params.availableDecisions` lists the choices, among them `accept`, `acceptWithExecpolicyAmendment`, and `cancel`.

When the auto reviewer denies a command the work needs, ask the user, and on approval run the command from the session. When the work will need many such commands, start its threads with `approvalsReviewer: "user"`.

### Ending

When no turn is running, kill the process from step 3. The server then reaches end of input and exits. Killing it during a turn stops that turn.

```bash
kill $(cat SCRATCHPAD/codex-NAME/writer.pid)
```

The thread stays on disk under its id, so `thread/resume` on a new server continues it.

### Calls

| call | params | result |
| --- | --- | --- |
| `initialize` | `{clientInfo:{name,version}}` | — |
| `initialized` | `{}`, sent as a notification | none |
| `thread/start` | `{cwd, approvalPolicy, approvalsReviewer, sandbox, model}` | `result.thread.id` |
| `thread/resume` | `{threadId}`, plus the same overrides | `result.thread.id` |
| `turn/start` | `{threadId, input:[{type:"text",text}]}`, plus `approvalPolicy`, `approvalsReviewer`, `sandboxPolicy` | `result.turn.id` |
| `turn/steer` | `{threadId, expectedTurnId, input}` | `result.turnId` |
| `turn/interrupt` | `{threadId, turnId}` | `{}` |

`approvalPolicy` takes `untrusted`, `on-request`, or `never`. `approvalsReviewer` takes `user` or `auto_review`. `sandbox` takes `read-only`, `workspace-write`, or `danger-full-access`. Under auto mode the classifier denies `danger-full-access` with `never`, and allows `workspace-write` with `never` or `on-request`.

Under `workspace-write`, Codex can write in the thread's `cwd` and in `/tmp`, which holds the scratchpad. To let a turn write in other folders, pass `sandboxPolicy: {type:"workspaceWrite", writableRoots:[ABSOLUTE_PATHS]}` on `turn/start`.

A parameter mistake here fails silently.

- The server ignores parameters it does not recognize, and reports no error. For example, `sandboxPolicy` sent to `thread/start` does nothing, and the thread keeps the sandbox from the user's config.
- `thread/resume` on the server that already has the thread loaded ignores its overrides, and reports no error. To change `approvalPolicy`, `approvalsReviewer`, or the sandbox of a loaded thread, pass them on `turn/start`.
- Under `approvalsReviewer: "user"`, a request the caller does not answer leaves the turn stalled with no error.

### Steering

Both calls take the turn id from the `turn/start` response.

- **Soft steer** — `turn/steer`. The message merges into the running turn. The model reads it at its next step, so a tool call already in flight still runs to completion.
- **Hard interrupt** — `turn/interrupt`. The turn ends with `status: "interrupted"`, and the wait on it ends. The thread survives, and the next `turn/start` continues it.

`codex queue --thread ID --message TEXT` delivers only once the current turn completes, so it cannot steer a running turn. It prints a queued message id either way.

### Events

Ignore `item/agentMessage/delta` and `item/commandExecution/outputDelta`. They fill most of the log, and the same text arrives whole on `item/completed`.

Every `item/completed` has `params.threadId` and `params.turnId`, and the item itself in `params.item`, keyed by `type`:

- `agentMessage` — `text`, and `phase` of either `commentary` or `final_answer`
- `commandExecution` — `command`, `exitCode`, `aggregatedOutput`, `status`, `cwd`, `durationMs`
- `fileChange` — `changes`, `status`

Other types appear, among them `reasoning`, which can be large. `ThreadItem` in the schema has the full set.

Notifications that report state the caller acts on:

- `turn/completed` — `params.threadId`, and `params.turn` with `status` and `items`. `status` is `completed` on a normal end and `interrupted` after `turn/interrupt`. `items` holds the final answer.
- `thread/status/changed` — `params.status.type` is `active` or `idle`, which tells the caller whether a steer is still possible
- `thread/tokenUsage/updated` — `params.tokenUsage.total` holds `totalTokens`, `inputTokens`, `cachedInputTokens`, `outputTokens`

## Exec

```bash
time codex exec [FLAGS] "PROMPT" < /dev/null
```

Exec blocks until the turn finishes, so the harness tracks it like any other command. Exec reports tokens used and no elapsed time, so `time` supplies the elapsed time. Exec also reads stdin and appends it to the prompt as a `<stdin>` block. So it waits for end of input before starting the turn, and on a pipe that stays open it prints `Reading additional input from stdin...` and hangs.

- `-s` — sandbox, one of `read-only`, `workspace-write`, `danger-full-access`. Left unset it falls to `~/.codex/config.toml`, which may not set it either.
- `-o FILE` — writes the last agent message on its own.
- `--json` — JSONL events on stdout. Their names are dotted, as in `item.completed`, and their fields are snake_case, as in `command_execution` and `aggregated_output`.
- `-C DIR` — working root.
- `--skip-git-repo-check` — required outside a trusted directory. Without it exec exits with `Not inside a trusted directory and --skip-git-repo-check was not specified.`
- `-m MODEL`
- `-c key=value` — config override. `codex exec` rejects `-a`, so the approval policy goes here.

To intervene, kill the codex process itself, since killing the shell that started it leaves codex running. Everything before the kill is kept under the session's thread id, and only the command in flight is lost.

### Resuming

```bash
time codex exec [FLAGS] resume SESSION_ID "correction" < /dev/null
```

Flags go before `resume`, which rejects them after it. `--last` stands in for the session id, and `--json` prints that id as `thread_id` on its first line. `codex exec fork` branches a session instead of continuing it.

## Reference

`codex exec --help` lists the rest of the flags, including the isolation ones.

`codex app-server generate-json-schema -o DIR --experimental` writes the whole protocol. Look there for the rest of `thread/*`, for `fs/*`, `process/*`, and `plugin/*`, for the `ServerRequest.json` approval payloads, for the image, audio, skill, and mention `UserInput` variants, and for the granular approval object.
