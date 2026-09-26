---
name: codex
description: Instructions for using the `codex` CLI.
---

# codex

`codex exec` runs one turn and blocks until it finishes, so the harness tracks it like any other command. The app-server holds a thread open and takes a steering message while a turn is in flight, at the cost of a FIFO and a parsed log.

Dispatch with `codex exec`. When the user asks to intervene, kill the codex process itself, since killing the shell that started it leaves codex running. A session lives on disk under its thread id, so everything before the kill is kept and only the command in flight is lost. Resume it on the app-server when the remaining work is long running, and with `codex exec` otherwise.

## One-shot

```bash
time codex exec [FLAGS] "PROMPT" < /dev/null
```

Exec reports tokens used and no elapsed time, so `time` supplies what a task notification would carry. Exec also reads stdin and appends it to the prompt as a `<stdin>` block, so it waits for end of input before starting the turn and hangs on a pipe that stays open, printing `Reading additional input from stdin...` and nothing else.

- `-s` — sandbox, one of `read-only`, `workspace-write`, `danger-full-access`. Left unset it falls to `~/.codex/config.toml`, which may not set it either.
- `-o FILE` — writes the last agent message on its own.
- `--json` — JSONL events on stdout. These are not the app-server events: the names are dotted, as in `item.completed`, and the fields are snake_case, as in `command_execution` and `aggregated_output`.
- `-C DIR` — working root.
- `--skip-git-repo-check` — required outside a trusted directory. Without it exec exits with `Not inside a trusted directory and --skip-git-repo-check was not specified.`
- `-m MODEL`
- `-c key=value` — config override. `codex exec` rejects `-a`, so the approval policy goes here.

### Resuming

```bash
time codex exec [FLAGS] resume SESSION_ID "correction" < /dev/null
```

Flags go before `resume`, which rejects them after it. `--last` stands in for the session id, and `--json` prints that id as `thread_id` on its first line. `codex exec fork` branches a session instead of continuing it.

## App-server

### Session

The server has to outlive a single tool call, so it reads from a FIFO and writes to a log.

```bash
D=$(mktemp -d); mkfifo "$D/in"
codex app-server --stdio < "$D/in" > "$D/out.ndjson" 2> "$D/err.log" &
tail -f /dev/null > "$D/in" &
```

Each later call writes one message and reads the log. Send the message, then end the turn; the user's next message is the wake-up.

```bash
jq -nc '{jsonrpc:"2.0",id:1,method:"initialize",params:{clientInfo:{name:"a",version:"0"}}}' > "$D/in"
jq -c 'select(.id==1)' "$D/out.ndjson"
```

The setup has failure modes that produce no error.

- A FIFO blocks a writer until a reader opens it, and reaches end of input once its last writer closes. So the server starts first, and that parked `tail` keeps the write end open. Without it the server exits after the first message.
- Shell quoting truncates a JSON line, and the server reports `Failed to deserialize JSONRPCMessage` on stderr while the caller sees nothing. Build every line with `jq -nc`.
- A response is not in the log when the write returns, and `turn/start` is the slowest. Read it on a later call.

Kill the background jobs at the end.

### Calls

| call | params | result |
| --- | --- | --- |
| `initialize` | `{clientInfo:{name,version}}` | — |
| `initialized` | `{}`, sent as a notification | none |
| `thread/start` | `{cwd, approvalPolicy, sandbox, model}` | `result.thread.id` |
| `thread/resume` | `{threadId}`, plus the same overrides | `result.thread.id` |
| `turn/start` | `{threadId, input:[{type:"text",text}]}` | `result.turn.id` |
| `turn/steer` | `{threadId, expectedTurnId, input}` | `result.turnId` |
| `turn/interrupt` | `{threadId, turnId}` | `{}` |

`approvalPolicy` takes `untrusted`, `on-request`, or `never`. `sandbox` takes `read-only`, `workspace-write`, or `danger-full-access`.

A parameter mistake here fails silently.

- The server ignores parameters it does not recognize, and reports no error. The tagged `sandboxPolicy` object belongs to `turn/start`; sent to `thread/start` it does nothing, and the thread keeps the sandbox from the user's config.
- An `approvalPolicy` other than `never` makes the server send approval requests back to the caller. A caller that does not answer them leaves the turn stalled with no error.

### Steering

- **Soft steer** — `turn/steer`. The message merges into the running turn. The model reads it at its next step, so a tool call already in flight still runs to completion.
- **Hard interrupt** — `turn/interrupt`. The turn ends with `status: "interrupted"`. The thread survives, and the next `turn/start` continues it.

`codex queue --thread ID --message TEXT` delivers only once the current turn completes, so it does not reach a running turn. It prints a queued message id either way. Under `codex exec` the process exits at that completion, so the queued message opens a turn that is aborted at once.

### Events

Ignore `item/agentMessage/delta` and `item/commandExecution/outputDelta`. They dominate the log, and the same text arrives whole on `item/completed`.

`item/completed` carries `params.item`, keyed by `type`:

- `agentMessage` — `text`, and `phase` of either `commentary` or `final_answer`. The reply to the caller is the `final_answer` one.
- `commandExecution` — `command`, `exitCode`, `aggregatedOutput`, `status`, `cwd`, `durationMs`
- `fileChange` — `changes`, `status`

Other types appear, among them `reasoning`, which can be large. `ThreadItem` in the schema has the full set.

Notifications that carry state the caller acts on:

- `turn/completed` — `params.turn.status` is `completed` on a normal end and `interrupted` after `turn/interrupt`
- `thread/status/changed` — `params.status.type` is `active` or `idle`, which is how the caller knows a steer is still possible
- `thread/tokenUsage/updated` — `params.tokenUsage.total` holds `totalTokens`, `inputTokens`, `cachedInputTokens`, `outputTokens`

Pulling the reply out of the log:

```bash
jq -c 'select(.method=="item/completed").params.item | select(.type=="agentMessage" and .phase=="final_answer")' "$D/out.ndjson"
```

## Reference

`codex exec --help` carries the rest of the flags, including the isolation ones.

`codex app-server generate-json-schema -o DIR --experimental` writes the whole protocol. Look there for the rest of `thread/*`, for `fs/*`, `process/*`, and `plugin/*`, for the `ServerRequest.json` approval payloads, for the image, audio, skill, and mention `UserInput` variants, and for the granular approval object.
