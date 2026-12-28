// description: Writes the account's 5-hour and weekly rate limit usage to usage.json in the Claude config directory.
// source: ["../../../instructions/global-claude.md#rate-limit-usage"]
//
// Claude Code raises session.measure after each main-thread turn and when a window moves by a whole point, in the
// terminal, the desktop app and `claude -p`. A window that Claude Code did not report is null.

import type { Register, SessionRateLimit } from 'claude-code'

function entry(limits: SessionRateLimit[], kind: string) {
  const limit = limits.find((l) => l.kind === kind)
  return limit === undefined ? null : { used_pct: limit.percentUsed, resets_at: limit.resetsAt ?? null }
}

export const register: Register = (on) => {
  on('session.measure', async ($, e, next) => {
    const five_hour = entry(e.rateLimits, 'five_hour')
    const seven_day = entry(e.rateLimits, 'seven_day')
    if (five_hour !== null || seven_day !== null) {
      const dir = (await $.env.get('CLAUDE_CONFIG_DIR')) || `${await $.env.get('HOME')}/.claude`
      const usage = { updated_at: new Date(await $.clock.now()).toISOString(), five_hour, seven_day }
      await $.fs.write(`${dir}/usage.json`, `${JSON.stringify(usage, null, 2)}\n`)
    }
    return next(e)
  })
}
