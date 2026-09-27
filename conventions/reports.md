---
description: How to write a report in `reports/`.
target: ["../reports/*.md"]
---

A report tells a later agent which session to read. That agent reads the transcript to improve the files in this repo. So a report is a stub that points at the transcripts, and it does not restate what the session found.

The `description` names the session's subject and goals.

The body is short and high level. It covers:

- the question or goals as they stood at the start, including branches the session did not develop
- what was worked out, named but not restated
- the corrections the user made
- the transcript paths in order, and where the subagent transcripts are

A report records what happened and prescribes nothing: no targets, no pending items, no "should".

A report does not name the user's other projects, except in the paths of its own transcripts.

Files worth keeping from the session go in `scratch/`, and the report points to them.

The file is named `YYYY-MM-DD-<slug>.md`, dated by the session.
