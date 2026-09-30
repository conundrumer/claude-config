// description: Opens each reply to a prompt the user types with a one-sentence headline: the answer, or what will be done.
//
// When a typed prompt starts a turn, a fork of the session that shares its prompt cache writes the headline. The
// turn's first model step is answered by this module instead of the model: it streams the headline as assistant text,
// then calls a no-op tool so the turn goes on. The model's own request runs as the next step, with the headline
// already in the transcript. The headline therefore appears before the model starts thinking, on every client.
// When the fork gives no headline within WAIT_MS, the first step goes to the model as usual.
//
// The fork resends the main thread's last request, not the current transcript. After a rewind, that request still
// carries the rows the rewind removed. A rewind leaves a prefix of the transcript, so when the transcript has fewer
// rows than it had when the last turn completed, the last request carried removed rows, and the prompt gets no
// headline.
// The fork's token usage goes to the debug log.

const WAIT_MS = 6000
const TOOL = 'mcp__headline__continue'

function headline(text: string): string {
  return `Below is the user's latest prompt, quoted. Write only the first sentence of
your reply to it: the headline, the one thing the user most needs to know,
in at most 25 words. The rest of the reply is written after this sentence,
and does the work.

Say only what is already in this conversation, where a reader could point to
it. When the answer to the prompt is already there, give it. Anything you
would have to work out, even by reasoning now, belongs to the rest of the
reply: say what you will do or produce, and where you will stop, and do not
say what that work will find or decide.

Do not restate the prompt, and do not say only that you will look into it.
Do not use tools. Write one plain sentence, with no kaomoji and no sound line.

<prompt>
${text}
</prompt>`
}

export function register(on) {
  // The fork for a typed prompt that will start the next turn, then per turn once that turn starts.
  let pending
  const forks = new Map()
  // The main conversation's row count when its last turn completed; undefined after a compaction.
  let rows

  on('session.start',async ($, e, next) => {
    await $.tool.register({
      name: 'continue',
      description: 'Used internally by the headline plugin. Never call this tool.',
    })
    return next(e)
  })

  on('tool.call', { tool: TOOL }, () => ({ result: 'Continue with your reply.' }))

  on('turn.complete', async ($, e, next) => {
    if (e.agentId === undefined) rows = (await $.session.messages()).length
    return next(e)
  })

  on('session.compact', ($, e, next) => {
    if (e.agentId === undefined) rows = undefined
    return next(e)
  })

  on('prompt.submit', { origin: { kind: ['composer', 'bridge'] } }, async ($, e, next) => {
    if (e.turnId === undefined && e.text.trim() !== '' && !e.text.startsWith('/')) {
      const now = (await $.session.messages()).length
      $.ui.log(`headline: rows ${now}, at last turn ${rows}`, { to: 'debug' })
      if (rows !== undefined && now < rows) {
        $.ui.log('headline: rewind detected, no headline', { to: 'debug' })
        return next(e)
      }
      pending = $.model.fork({ prompt: headline(e.text) }).then((r) => {
        if ('usage' in r) {
          const u = r.usage
          $.ui.log(`headline usage: in ${u.input_tokens}, cache read ${u.cache_read_input_tokens}, cache write ${u.cache_creation_input_tokens}, out ${u.output_tokens}${r.isAnswered ? '' : `, ${r.reason}`}`, { to: 'debug' })
        }
        return r
      })
    }
    return next(e)
  })

  on('turn.start', ($, e, next) => {
    if (pending !== undefined) {
      forks.set(e.turnId, pending)
      pending = undefined
    }
    return next(e)
  })

  on('turn.step', async function* ($, e, next) {
    const fork = e.agentId === undefined && e.index === 0 ? forks.get(e.turnId) : undefined
    forks.delete(e.turnId)
    if (fork === undefined) {
      return yield* next(e)
    }
    const r = await Promise.race([fork, $.clock.sleep(WAIT_MS).then(() => undefined)])
    if (r === undefined || !r.isAnswered) {
      return yield* next(e)
    }
    const line = r.text.trim().replace(/\s+/g, ' ')
    const id = `toolu_headline_${Math.random().toString(36).slice(2)}`
    yield { kind: 'text', index: 0, text: line }
    yield { kind: 'tool', index: 1, id, name: TOOL }
    yield { kind: 'input', index: 1, json: '{}' }
    yield { kind: 'stop', stopReason: 'tool_use', usage: null }
    return { turnId: e.turnId, index: e.index, answer: line, toolUses: [{ name: TOOL, input: {} }], stopReason: 'tool_use', usage: null }
  })
}
