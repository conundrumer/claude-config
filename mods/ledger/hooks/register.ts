// description: Hooks module of the ledger mod. At each compaction, writes the session's ledger of goals, preferences, and
// decisions, then gives the model its path.
//
// When compaction is about to run, a fork of the session starts in the background with the full context from before
// compaction, and compaction proceeds at once. The fork writes the ledger beside the session's transcript and replies
// with its path. When the fork completes, the next prompt the model receives carries a note with that path. The note
// also tells the model that the task finished: the engine does not notify the model of a plugin's agent, and the
// model's last task status for it reads "running".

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

    ## 1. User stated

    1. [<kind>, <scope>] <item>
       - Why: <reason>
       - <speaker>: <quote>

    ## 2. User elaborated

    ...

A decision has no scope: write [decision].

## Sections

The section is how the item was established. It is not how sure you are of the item.

1. User stated.
2. User elaborated: you proposed it, and the user built on it.
3. User agreed by item: you proposed it, and the user agreed to that item by reference.
4. User agreed by group: you proposed it within a group of items, and the user agreed to that group by reference.
5. User agreed by response: you proposed it within a response, and the user agreed without a reference.
6. Claude decided or inferred, user silent: for a decision, you chose it when acting. For a goal or preference, you inferred it. In both cases the user did not respond to it.
7. User deferred: the user said to settle it later.
8. Unsettled: the work cannot proceed until it is settled, and it was not. Two items that conflict are one case.
9. Claude noted: the work can proceed without settling it, but in your judgment the user should still settle it. Drop what would not change the outcome.

## Rules

- Keep every section, even when it has no items.
- In sections 7 to 9, the item is the question. For a conflict, reference the two items by number in place of the quote.
- Every item was said in the session, and its quote shows where. Do not infer a goal or preference now, and do not add a concern now.
- One item per goal, preference, or decision, in its final state, under the section of its final source. When a later item replaces an earlier one, only the later one stays.
- Keep existing items and their numbers. When an item moves to another section, leave "moved to <section>.<item>" in its old slot. When an item is replaced, leave "replaced by <section>.<item>".
- The quote is verbatim from the transcript, from whichever message best identifies the item, prefixed with its speaker as user or claude. Keep it on one line and short, but distinctive enough to find with grep.
- The reason is the reason given in the session, by either speaker, in a sentence. If none was given, omit the line. Do not supply a reason now.

## Check

After writing, check every item, and fix what fails:

- Its quote is found by grep in the transcript.
- Its section matches how it was established, by the quote.
- A goal or preference is not already stated in your system prompt.
- Its reason was given in the session.

Then reply with exactly one line: ledger written: <full path of the ledger>`
}

function note(path: string): string {
  return `The background task "${NAME}" has finished. Before compaction, it wrote this session's ledger to ${path}. The ledger lists the session's goals, preferences, and decisions, each with how it was established and a quote. Read it before you ask the user about something that may be settled, and before you go against a goal, preference, or decision in it.`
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

  on('turn.complete', ($, e, next) => {
    if (e.agentId !== undefined && agents.delete(e.agentId)) {
      const path = DONE.exec(e.answer ?? '')?.[1]
      if (path === undefined) {
        $.ui.log(`${NAME}: fork ${e.agentId} ended without a path: ${String(e.answer).slice(0, 500)}`, { to: 'debug' })
      } else {
        pending = note(path)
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
