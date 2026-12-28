# claude-config

Source of truth for `~/.claude/` and `~/.claude-console/`. Not symlinked. Edit here, then run `./sync.sh`.

Every file says what it is in its header.

- `instructions/` — instructions deployed to all projects, each concatenated into the global CLAUDE.md or printed to the top-level session by a session-start hook.
- `scripts/` — hooks.
- `heavy/` — the resource daemon that gates heavy commands, its client `run_heavy.py`, and its hook. Optional: `./sync.sh --heavy` installs it to `~/.claude/heavy/`.
- `skills/` — skills, one file each, deployed as `<name>/SKILL.md`. A folder named after a skill holds that skill's other files, deployed beside its `SKILL.md`.
- `mods/` — Claude Code plugins of function hooks, one folder each, loaded through `CLAUDE_CODE_PLUGIN_DIRS`.
- `conventions/` — conventions for writing files in this repo.
- `reports/` — raw material, left as written, to be integrated into the files above as evidence.
- `archive/` — retired skills, notes, and docs, kept for reference.
