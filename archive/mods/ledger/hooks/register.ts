// description: Keeps what the session settled, how, and why, in force across compaction. At each compaction, writes it as a ledger of goals, preferences, and decisions for the model to consult afterward.
//
// When compaction is about to run, a fork of the session starts in the background with the full context from before
// compaction, and compaction proceeds at the same time. The fork writes the ledger beside the session's transcript and
// replies with its path. This module reads the ledger and builds a note from it: the goal and preference lines, and
// the names of the subject sections. The compaction waits for the fork, and the note goes in the compacted
// conversation, directly after the summary. If the fork does not finish within WAIT_MS, or the person interrupts the
// wait, the note goes with the next prompt after the fork finishes. That note also tells the model that the task
// finished: the engine does not notify the model of a plugin's agent, and the model's last task status for it reads
// "running".

const NAME = 'ledger'
const DONE = /ledger written: (\S+)/
// How long a compaction waits for the ledger.
const WAIT_MS = 10 * 60_000
// The wait runs as a series of short sleep processes, because a pending $ call does not count against the hook's
// time budget.
const SLICE_S = '2'

function ledger(id: string): string {
  return `Write this session's ledger. Compaction is running while you work, and after it the session reads the ledger to recover what compaction drops: what was settled, how, and why. Do only this task.

## File

The session ID is ${id}. The transcript is projects/*/${id}.jsonl in the Claude config directory, which is $CLAUDE_CONFIG_DIR, or ~/.claude when that is unset. The ledger's path is the transcript's path with ".jsonl" replaced by "/ledger.md". If the ledger exists, read it first, and update it.

Write the items from the conversation in your context. Use the transcript only for the check at the end.

## Items

The ledger holds three kinds of item:

- goal: what the user wants the work to achieve, at any level, from the task at hand up to why the user does the work.
- preference: a standing rule for how the user wants the work done, including what it must or must not do. It applies to choices that have not come up yet.
- decision: the answer to one choice about the work.

Leave out a goal or preference that your system prompt already states, including the CLAUDE.md files in it. Before you write a goal or preference, look for it in your system prompt.

A goal or preference has a scope, which is how long it holds:

- task: until the current task is done, such as "don't write code yet".
- project: for as long as this project goes on.
- general: across the user's work.

## Layout

    <transcript path>

    ## Goals

    - [<tag>, <scope>] <item>
      - Why: <reason>
      - <speaker>: <quote>

    ## Preferences

    ...

    ## <subject>

    - [<tag>] <item>
      - Why: <reason>
      - <speaker>: <quote>

Goals and Preferences are the first two sections. Every other section is a subject: what its items concern, named the way the user would name it. A decision goes under its subject. A decision has no scope.

## Tags

The tag is how the item was established. It is not how sure you are of the item. Its first word is the class, and its second word is the case.

- user-stated: the user stated it.
- agreed-elaborated: you proposed it, and the user built on it.
- agreed-item: you proposed it, and the user agreed to that item by reference.
- agreed-group: you proposed it within a group of items, and the user agreed to that group by reference.
- agreed-response: you proposed it within a response, and the user agreed without a reference.
- claude-decided: a decision you chose when acting, and the user did not respond to it.
- claude-inferred: a goal or preference you inferred, and the user did not respond to it.
- open-deferred: the user said to settle it later.
- open-unsettled: the work cannot proceed until it is settled, and it was not. Two items that conflict are one case.
- open-noted: the work can proceed without settling it, but in your judgment the user should still settle it. Drop what would not change the outcome.

## Rules

- Keep the Goals and Preferences sections, even when one has no items.
- For an open item, the item is the question. For a conflict, name the two items by their text in place of the quote.
- Every item was said in the session, and its quote shows where. Do not infer a goal or preference now, and do not add a concern now.
- One item per goal, preference, or decision, in its final state, with the tag of its final source. When a later item replaces an earlier one, delete the earlier one.
- Keep the item on one line.
- The quote is verbatim from the transcript, from whichever message best identifies the item, prefixed with its speaker as user or claude. Keep it on one line and short, but distinctive enough to find with grep.
- The reason is the reason given in the session, by either speaker, in a sentence. If none was given, omit the line. Do not supply a reason now.

## Check

After writing, check every item, and fix what fails:

- Its quote is found by grep in the transcript.
- Its tag matches how it was established, by the quote.
- A goal or preference is not already stated in your system prompt.
- Its reason was given in the session.

Then reply with exactly one line: ledger written: <full path of the ledger>`
}

// The ledger's sections by heading, each as its lines.
function sections(text: string): Map<string, string[]> {
  const out = new Map()
  let current
  for (const line of text.split('\n')) {
    const m = /^## (.+)$/.exec(line)
    if (m) {
      current = []
      out.set(m[1].trim(), current)
    } else if (current !== undefined) {
      current.push(line)
    }
  }
  return out
}

// The item lines of a section, without their sub-bullets.
function items(lines: string[]): string {
  const out = lines.filter((l) => l.startsWith('- ['))
  return out.length === 0 ? ' none' : '\n' + out.join('\n')
}

// The note for the model. `late` is true when the note goes with a prompt after compaction.
function note(path: string, text: string | undefined, late: boolean): string {
  const count = text === undefined ? '' : ` (${text.split('\n').length - (text.endsWith('\n') ? 1 : 0)} lines)`
  const rest = 'Do not edit it: it is updated at each compaction. Where the compaction summary and the ledger differ, follow the ledger.'
  const head = late
    ? `The background task "${NAME}" has finished. This session's ledger is at ${path}${count}. ${rest}`
    : `This session's ledger is at ${path}${count}. It was written from the session before compaction. ${rest}`
  const read = 'When what you are about to do or say depends on the session before compaction, first read the sections of the ledger that concern it.'
  const s = text === undefined ? undefined : sections(text)
  if (s === undefined || !s.has('Goals')) return [head, read].join('\n\n')
  const subjects = [...s.keys()].filter((n) => n !== 'Goals' && n !== 'Preferences')
  const parts = [head, `Goals:${items(s.get('Goals') ?? [])}`, `Preferences:${items(s.get('Preferences') ?? [])}`]
  if (subjects.length > 0) {
    parts.push(`Subjects in the ledger, each containing the decisions and open questions on that subject:\n${subjects.map((n) => `- ${n}`).join('\n')}`)
  }
  parts.push(read)
  return parts.join('\n\n')
}

// The ledger's path and text from a fork's answer; undefined when the answer has no path.
async function readLedger($, agentId: string, answer: string | undefined) {
  const path = DONE.exec(answer ?? '')?.[1]
  if (path === undefined) {
    $.ui.log(`${NAME}: fork ${agentId} ended without a path: ${String(answer).slice(0, 500)}`, { to: 'debug' })
    return undefined
  }
  let text
  try {
    text = await $.fs.read(path)
  } catch (err) {
    $.ui.log(`${NAME}: cannot read ${path}: ${err?.stack ?? err}`, { to: 'debug' })
  }
  return { path, text }
}

export function register(on) {
  // For each running ledger fork: whether a compaction is still waiting for it, and the function that ends that wait.
  const agents = new Map()
  // The note for the next prompt, set when a ledger fork completes after its compaction stopped waiting.
  let pending

  on('session.compact', { trigger: ['manual', 'auto'] }, async ($, e, next) => {
    // A subagent compacting its own transcript.
    if (e.agentId !== undefined) return next(e)
    let fork
    try {
      const r = await $.agent.spawn({
        subagentType: 'fork',
        name: NAME,
        description: 'Write session ledger',
        prompt: ledger(await $.session.id()),
      })
      if (r.agentId !== undefined) {
        const entry = { waiting: true, resolve: undefined }
        fork = { id: r.agentId, entry, done: new Promise((resolve) => (entry.resolve = resolve)) }
        agents.set(r.agentId, entry)
      }
    } catch (err) {
      $.ui.log(`${NAME}: spawn failed: ${err?.stack ?? err}`, { to: 'debug' })
    }
    const result = await next(e)
    if (fork === undefined) return result
    let got
    fork.done.then((value) => (got = { value }))
    const deadline = (await $.clock.now()) + WAIT_MS
    while (got === undefined && !next.signal.aborted && (await $.clock.now()) < deadline) {
      await Promise.race([fork.done, $.process.run(['sleep', SLICE_S])])
    }
    fork.entry.waiting = false
    if (got === undefined) {
      $.ui.log(`${NAME}: compaction stopped waiting for fork ${fork.id}`, { to: 'debug' })
      return result
    }
    if (got.value === undefined || result.skip !== undefined) return result
    // The summary is the first message, and the note goes directly after it.
    const [summary, ...kept] = result.messages
    const added = { role: 'user', text: note(got.value.path, got.value.text, false), toolUses: [] }
    return { ...result, messages: [summary, added, ...kept] }
  })

  on('turn.complete', async ($, e, next) => {
    const entry = e.agentId === undefined ? undefined : agents.get(e.agentId)
    if (entry !== undefined) {
      agents.delete(e.agentId)
      const got = await readLedger($, e.agentId, e.answer)
      if (entry.waiting) entry.resolve(got)
      else if (got !== undefined) pending = note(got.path, got.text, true)
    }
    return next(e)
  })

  on('prompt.submit', ($, e, next) => {
    if (pending === undefined) return next(e)
    const line = pending
    pending = undefined
    return next({ ...e, context: [...(e.context ?? []), line] })
  })
}
