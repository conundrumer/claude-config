---
name: settle
description: Settle a decision before presenting it to the user. Use whenever a reply would ask the user to rule on something.
argument-hint: [<decision>]
---

# Settle

The text after `/settle` identifies one decision: a question asked in the conversation, or an item specified by the user. With no text, settle every decision to be put to the user in the reply being written, and every question asked earlier in the conversation and not yet answered.

## Settling

The default is the option that applies unless the user rules otherwise. Rules for choosing it:

- Check a reported problem against the version on which it was observed.
    - When a change since the observation explains the difference, make the default that the change resolves the report.
- Look for a general option, one that resolves the decision and other instances of the same question. When one exists, make it the default, and list the specific option after it.
    - When tooling can enforce the rule, make the tooling change the default.
- Do not make an option the default when it applies only to the instance that caused the decision.
- When any reachable outcome of an option violates a written principle, do not make that option the default, even when it is the general option.
    - When the reasons for that option outweigh the principle's own basis, present instead the decision whether to amend the principle.

When `/settle` follows a proposal you already made, settle again from scratch. Do not use the proposal as an input, and list it as an option only when the settling produces it.

## Reasons

A ground is a source that is checkable. A conditional reason depends on a condition that no ground establishes. A reason with no ground must state its assumptions.

- Before stating a reason, verify each claim that it depends on.
- Do not state a conditional reason or assumption that is ruled out by a ground.
- Do not rest the default on a conditional reason or assumption.

## Discretion

The discretion level is how much room the default took beyond what the grounds determine. Read it from the grounds under the reasons for the default.

1. A ground states the default outright, or the default fixes a bug.
2. A ground determines the default through a reading of the user's intent or of an existing convention, and that reading admits no other.
3. The grounds permit more than one option, and the default is defensible from them.
4. No ground bears on the default. Give a default at this level too.

## Report

```
### 1. [<discretion level>] <the question, in one sentence>? <the default's label>.

- **Context:**
    - <what the decision is about>
    - <its current state>
    - <other context helpful for making a decision>
- **Options:**
    1. **<label>.** <the default option's action>
        - **For:** <a reason>
            - <the reason's ground>
        - **For:** <a reason>
            - <the reason's ground>
        - **Against:** <a reason>
            - Given <condition>. <likelihood>.
    2. **<label>.** <the option's action>
        - **For:** <a reason>
            - <the reason's ground>
        - **Against:** <a reason>
            - Assumption: <assumption>
```

- Order decisions by dependency, then by discretion level ascending.
- Write context as the current text or state of what the decision concerns, so the user can follow the decision without opening its source.
- After the default, order options strongest first.
- Label each option in one word.
- When the default makes no change, say in option 1 what stays as is.
- Order reasons strongest first.
- When a change consistent with principles resolves a reason against and adds no reason against of its own, include that change in the default. Otherwise list that change as an option.

## After

- Take the user's ruling on each decision by index. A ruling accepts the default, picks another option, or rejects a reason.
- Do not act on a decision until the user rules on it.
