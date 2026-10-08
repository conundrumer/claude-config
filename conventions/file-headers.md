---
description: How to write the front matter in this repo's files.
target: ["../scripts/*.sh", "../sync.sh", "../instructions/*.md", "../reports/*.md", "../skills/*.md", "../skills/*/*.py", "../mods/*/hooks/*.ts"]
---

Fields, in this order. Paths are JSON arrays, relative to the file. A path can end in `#heading-slug`.

- `description`
- `requires` — read first
- `source` — what this file implements
- `target` — where this file's output goes

## Description

The reader has not read the body and is deciding whether to open the file, use it, or pass over it. Give what tells the file apart and what it yields: what kind of thing it is, then what it does or holds. Leave out how it works, which is what the body is for. Use words the reader already has, not names coined while the file was written. State what stays true while the body changes.

## Script

```bash
#!/bin/bash
# description: PreToolUse hook for Bash and Monitor. Denies timed waits and poll loops on harness-tracked work.
# source: ["../instructions/session-interaction.md"]
#
# Prose header continues here.
```

## Rule in an instructions file

```markdown
- The rule.
  <!--
  Added 2026-06-07. Opus 4.8, CC 2.1.168 (read).
  Why: ...
  Evidence: ...
  -->
```

`read`: from the session where the rule was made. `inferred`: from the date. `sync.sh` strips these comments on deploy. The script that implements a rule names the rule in its `source`, so the rule doesn't name the script.

## Report

A file in `reports/` is left as written. It has a `description` and no edges, and it links to the files it concerns.
