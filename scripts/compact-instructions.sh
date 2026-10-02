#!/bin/bash
# description: PreCompact hook. Prints instructions that the compaction summarizer follows for pending tasks.
# source: ["../instructions/global-claude.md#session-interaction"]
#
# Claude Code adds a PreCompact hook's output to the summarizer's instructions,
# for full and partial compaction.

cat <<'EOF'
Under Pending Tasks, start each item with its status:
- [requested]: the user asked for it.
- [blocked]: the work cannot continue until the user answers it.
- [closed: no response]: Claude raised it and the user did not respond to it. Do not raise it again.
Leave out an item that either speaker dropped. The next step, or the context for continuing work, mentions only [requested] or [blocked] items.
EOF
