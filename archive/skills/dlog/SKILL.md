---
name: dlog
description: Write the decision log for this session.
disable-model-invocation: true
---

On invocation, write or update `dlog.md` in the scratchpad directory. In your reply, give its full path.

The session ID is the basename of the scratchpad directory. The transcript is `~/.claude/projects/*/<session ID>.jsonl`.

Layout:

    `<transcript path>`

    ## 1. User stated

    1. <decision>
       - Why: <reasoning>
       - <speaker>: <quote>

    ## 2. User elaborated

    ...

Sections:

1. User stated.
2. User elaborated – you proposed it, and the user built on it.
3. User agreed by item – you proposed it, and the user agreed to that item by reference.
4. User agreed by group – you proposed it within a group of items, and the user agreed to that group by reference.
5. User agreed by response – you proposed it within a response, and the user agreed without a reference.
6. Claude decided, user silent.
7. User deferred – the user said to decide it later.
8. Unsettled – the work cannot proceed without a decision, and none was made. Two items that conflict are one case.
9. Claude noted – the work can proceed without a decision, but in your judgment the user should still make one. Drop what would not change the outcome.

Rules:

- Keep every section, even when it has no items.
- In sections 7 to 9, the item is the question. For a conflict, reference the two items by number in place of the quote.
- Sections 8 and 9 hold only what was raised in the session. Do not add a concern at log time.
- One item per decision, in its final state, under the section of its final source.
- On an update, keep existing items and their numbers. When an item moves to another section, leave `moved to <section>.<item>` in its old slot.
- The quote is verbatim from the transcript, from whichever message best identifies the decision, prefixed with its speaker as `user` or `claude`. Keep it on one line and short, but distinctive enough to find with grep.
- The reasoning is the reason given in the session, in a sentence. If none was given, omit the line.

After writing, check every item against this skill, and fix what fails.
