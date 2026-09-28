// description: Keeps what the session settled, how, and why, in force across compaction. At each compaction, writes it as a ledger of goals, preferences, and decisions for the model to consult afterward.
//
// When compaction is about to run, a fork of the session starts in the background with the full context from before
// compaction, and compaction proceeds at once. The fork writes the ledger beside the session's transcript and replies
// with its path. When the fork completes, this module reads the ledger and builds the note from it: the goal and
// preference lines, and the names of the subject sections. The next prompt the model receives carries that note. The
// note also tells the model that the task finished: the engine does not notify the model of a plugin's agent, and
// the model's last task status for it reads "running".

const NAME = 'ledger'
const DONE = /ledger written: (\S+)/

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

function note(path: string, text: string | undefined): string {
  const count = text === undefined ? '' : ` (${text.split('\n').length - (text.endsWith('\n') ? 1 : 0)} lines)`
  const head = `The background task "${NAME}" has finished. Before compaction, it wrote this session's ledger to ${path}${count}: what was settled, tagged by how it was established, and why. Where the compaction summary and the ledger differ on what was settled, follow the ledger. What the user says after compaction overrides both.`
  const s = text === undefined ? undefined : sections(text)
  if (s === undefined || !s.has('Goals')) return head
  const subjects = [...s.keys()].filter((n) => n !== 'Goals' && n !== 'Preferences')
  const parts = [head, `Goals:${items(s.get('Goals') ?? [])}`, `Preferences:${items(s.get('Preferences') ?? [])}`]
  if (subjects.length > 0) {
    parts.push(`Subjects in the ledger:\n${subjects.map((n) => `- ${n}`).join('\n')}`)
    parts.push('When what you are about to do or say touches one of those subjects, read that section of the ledger first.')
  }
  return parts.join('\n\n')
}

export function register(on) {
  const agents = new Set()
  // The note for the next prompt, set when a ledger fork completes.
  let pending

  on('session.compact', { trigger: ['manual', 'auto'] }, async ($, e, next) => {
    try {
      const r = await $.agent.spawn({
        subagentType: 'fork',
        name: NAME,
        description: 'Write session ledger',
        prompt: ledger(await $.session.id()),
      })
      agents.add(r.agentId)
    } catch (err) {
      $.ui.log(`${NAME}: spawn failed: ${err?.stack ?? err}`, { to: 'debug' })
    }
    return next(e)
  })

  on('turn.complete', async ($, e, next) => {
    if (e.agentId !== undefined && agents.delete(e.agentId)) {
      const path = DONE.exec(e.answer ?? '')?.[1]
      if (path === undefined) {
        $.ui.log(`${NAME}: fork ${e.agentId} ended without a path: ${String(e.answer).slice(0, 500)}`, { to: 'debug' })
      } else {
        let text
        try {
          text = await $.fs.read(path)
        } catch (err) {
          $.ui.log(`${NAME}: cannot read ${path}: ${err?.stack ?? err}`, { to: 'debug' })
        }
        pending = note(path, text)
      }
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
