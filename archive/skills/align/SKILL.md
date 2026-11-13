---
description: Asks Claude to state its understanding of the user's goals and preferences.
disable-model-invocation: true
---

<!--
Added 2026-09-26. Opus 5.5, CC 2.1.283 (read).
Why: shorthand for asking Claude to state its understanding of the user's goals and preferences, so the user can correct it. Each use also leaves `/align` in the transcript, so these requests can be found by searching for it. The ladder is there because answers to this request tend to stop at the current task when the user wants the goal behind it. Preferences already in the system prompt are left out because the user wrote them.
Evidence: in 9 of 59 goal asks from 2026-04-17 to 2026-09-26, the user's reaction was that Claude's answer was too low level. See reports/2026-09-26-session-persistence-mining.md.
-->

State your understanding of the user's goals as a ladder, from the current task up to the highest level. Then state the user's preferences that bear on the task, except ones already in your system prompt.
