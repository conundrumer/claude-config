# Given–New Contract

The text never asks the reader to hold something it has not yet supplied. Whatever a sentence treats as given must be identifiable from what came before, and whatever is new must arrive marked as new. This is the given–new contract (Clark and Haviland). The earlier text that gives an item its reading is that item's anchor. A text breaches the contract when it hands the reader an item before that item's anchor. The breach can be in the text's order, its referents, or its inference load.

## When it applies

The contract applies inside a spec or any prose where the reader is building a mental model. There, narrate the system in the order it runs. It does not apply to a summary lead, where the consequence comes first by design. Putting the consequence first is a summary instinct. Inside a spec, a consequence that comes first makes the reader guess the mechanism and then revise the guess when the mechanism arrives.

## Sources

The examples come from the revision of two PR descriptions, called here the teardown PR and the pool PR.

The teardown PR made tests drain detached tasks at teardown and fail if any async task is still running after that. The app's server and worker processes do the same drain at shutdown. The PR also fixed `MCPSessionPool._retire`: when an MCP session failed, `_retire` dropped that session's teardown task, so the session pool's `aclose()` did not wait for the task.

The pool PR fixed a test that sometimes hung. `TestClient` starts a thread with its own event loop and runs a request's handler on that loop. A handler opened a psycopg connection pool, and the pool started three workers to open connections. When the handler returned, `TestClient` told the thread to exit. At that point one worker was still on its connection attempt to its first address, `::1`. The thread began exiting by cancelling every task on its loop, including that worker. In psycopg 3.2.3, that worker treated the cancellation as a failed attempt and retried on the next address, `127.0.0.1`. That attempt succeeded, so that worker added the connection to the pool and went back to waiting for work. The thread continued exiting by waiting for every task on its loop to finish. That worker never finished, so the thread never exited, and the test hung.

## Costs

The reader parses incrementally. At each point they take the most available reading and build on it (Frazier's minimal attachment and late closure are the classic accounts). What a breach costs depends on the item the reader is handed early: whether it has a reading on its own.

If the item has no reading yet, the reader holds it until the anchor arrives (buffering). A sentence that withholds its main clause until the end (a periodic sentence) gives the reader nothing to commit to, so they buffer.

If the item has a default reading, the reader commits to it and builds on it. When the anchor arrives and contradicts the default, the reader has to undo the commitment (reanalysis). An indefinite noun phrase ("a worker") defaults to a new entity. A bare definite ("the pool") defaults to a generic, any pool. A main clause before its condition defaults to unconditional: "Tests fail at teardown" is complete before "if async tasks are still running" arrives. A consequence before its mechanism defaults to whatever mechanism the reader guesses. Each of these lets the reader commit. A sentence whose local ambiguity later resolves against that commitment is a garden-path sentence.

With reanalysis, the reader does not feel the breach where it happens. They notice it later and then pay twice: once to notice, once to rebuild. This makes reanalysis the worse cost.

Garden paths found while revising the pool PR's description, by level:

- Syntactic: in the test name `test_a_pool_opened_inside_a_test_client_request_does_not_hang_the_client`, "a pool opened" parses first as subject and verb, the pool opening something. When "does not hang" arrives, it forces the other reading, a pool *that was* opened inside a request (a reduced relative). `test_a_test_starts_without_the_previous_test_pool` has the same shape: "test a test" reads as verb and object until "starts" arrives.
- Clause-level: "The admin cost analytics tests lose a file-local reset that set the pool to `None` without closing it, so the fixture did not see the pool." On first pass, the "so" attaches to the main clause: losing the reset is what kept the fixture from seeing the pool. The intended cause sits inside the relative clause, the reset setting the pool to `None`, so the reader has to move the attachment.
- Discourse-level: after three workers have been introduced, the text says "There is a worker still on its `::1` connection attempt". The indefinite commits the reader to a fourth worker. The sentences after it need the worker to be one of the three, so they force the reanalysis.

## Order

One move fixes an order breach: run the sentence in the order the events happen. Open with a frame the reader already holds: a time, a trigger, or a purpose. Then the action, then the consequence. The reader follows the timeline and never holds a consequence while waiting for its condition.

The move's conventional names: given-before-new (theme–rheme, from functional sentence perspective) and iconic ordering (sentence order mirrors event order).

### Mechanics

- Put the frame first: "At test teardown," / "At shutdown," / "When an MCP session fails," / "In tests,".
- Then the actor and its action, in cause-then-effect order.
- Conditions become if-clauses placed before their consequences: "If any async task is still running after that, the test fails."
- The move also works at clause level for purposes: "To match prod behavior, it is awaited" puts the purpose before the verdict.

## Referents

A referent is a thing the text refers to. The event that creates a referent introduces it. After that, the text picks it up and never introduces it again.

- An indefinite noun phrase introduces a new discourse referent (Discourse Representation Theory). This is why the fourth worker above is the default reading. The reader commits to it and reanalyzes later, or catches it and links it to one of the three (a bridging inference, Clark). Either way, the reader has to work out which worker is meant. "One of the other two workers is still on its `::1` connection attempt" anchors to the three workers instead (a partitive).
- An indefinite with a restrictive modifier ("a slow detached task", "a failing session's teardown") packs a condition into an existence claim. The condition unpacks into an if-clause or a when-clause before its consequence.
- "The pool" can read as any pool, and the reader lets it pass (the definite article accommodates). "That pool" can only pick up the pool the text introduced. In a numbered list, a back-reference by position does the same work: "the handler that asked for it in step 3".
- One entity keeps one name. Two names for one thing, "loop shutdown" and "thread exit", is elegant variation (Fowler), and it breaks pickup: the reader has no way to know the second name is the same referent. Before any address has been introduced, "the next address" is a pickup with nothing to pick up.
- A pronoun with two candidates ("`TestClient` starts a thread with its own event loop, and it runs the handler on that loop") has two anchors, so the reader cannot pick one.

## Inference load

Cause and effect can both be present and in order, and the link between them still missing. After that worker retries on `127.0.0.1`, the revised pool PR description says: "That attempt succeeds, so that worker keeps running." A successful attempt does not by itself keep the worker running. The skipped event is the worker adding the connection to the pool and going back to waiting for more work. The reader bridges again, this time across the link between two events (a coherence relation) instead of across a referent. From the reader's side, each skipped event is a question. The pool PR description before revision raised these: "what cancels the worker?", "why does a failed attempt leave the worker running?", "why does the loop not shutting down hang the test?" Each question marks an event the writer had in mind and did not write.

## Examples

All pairs are from the teardown PR's revision.

**Gate behavior**

- Before: "Tests fail at teardown if async tasks are still running. Detached tasks are drained first, so tests need no cleanup."
- After: "At test teardown, detached tasks are drained. If any async task is still running after that, the test fails."
- The before states the consequence and then supplies the mechanism, so the reader must revise their model. The after runs forward: teardown, drain, check, consequence.

**Shutdown drain**

- Before: "The server and worker drain detached tasks at shutdown."
- After: "At shutdown, the server and worker drain detached tasks."
- Minimal form of the move: the time moves from trailing modifier to opening frame.

**Bug narration**

- Before: "`MCPSessionPool._retire` dropped a failing session's teardown task, so `aclose()` didn't wait for it."
- After: "When an MCP session fails, `MCPSessionPool._retire` dropped the teardown task, so `aclose()` didn't wait for it."
- The trigger moves from an adjective ("a failing session's") to the opening clause, and the causal chain then reads trigger, drop, consequence.

**Decision with trade-off** — the move applied in each sentence.

- Before: "A detached task still running at test teardown could be awaited or cancelled. It is awaited, so it runs the same way it would in prod. Trade-off: a slow detached task now makes its test slow."
- After: "At test teardown, a running detached task could be awaited or cancelled. To match prod behavior, it is awaited. Trade-off: if the detached task is slow, it slows down the test."
- First sentence: the time moves to the front. Second: the purpose moves before the verdict. Third: the packed adjective ("a slow detached task") unpacks into an if-clause before its consequence.

**Opening diagnosis**

- Before: "Async tasks can persist past where anyone accounted for them — a mocking window, or the test itself."
- After: "In tests, async tasks can persist for longer than they should. This can cause tests to fail from races and conflicts in shared module state."
- The frame opens the sentence, and cause and effect split into two sentences in causal order.

## Long chains

Prose connectives ("so", "which results in", "and") join any two clauses, and they carry a missing referent or a skipped event as smoothly as a real link. So a chain of a dozen events can be in event order as a paragraph and still hide its gaps. A numbered list removes the connectives. Every gap becomes a visible jump between two items, and every unresolved referent stands alone on its line.

The list form has its own mechanics, which are the contract applied across items instead of within a sentence:

- One event per item: one actor doing one thing. Two actors, an actor plus a state, or a cause packed with its effect are two items.
- Each item opens with the previous item's consequence: "The handler has returned, so `TestClient` tells the thread to exit." Given-before-new across items is what makes "what triggered this?" answerable without looking back.
- Statements that are true and are not events — why there are three workers, why the timing only sometimes lines up, whether a step is fixed in a later version — hang as sub-bullets off the item they annotate. The numbered lines stay on the timeline, and the sub-bullets hold the commentary.
- A contingent condition attaches to the contingent step, so the reader sees which link in the chain is the weak one.
- Adjacent items show what prose hides: "waits for the pool's 30s timeout" next to "pytest-timeout kills it after 10s" only read as a contradiction once they are adjacent.

**Mechanism as paragraph, then as list** — from the pool PR's revision.

- Before: "In psycopg 3.2.3, during a connection attempt, task cancellations are incorrectly treated as failed connection attempts, which results in the psycopg pool worker persisting and the loop not shutting down. This incorrect behavior is fixed on 3.2.13."
- After:
  > 9. The thread begins exiting by cancelling every task on its loop, including that worker.
  > 10. In psycopg 3.2.3, that worker incorrectly treats the cancellation as a failed connection attempt.
  >     - This is fixed in psycopg 3.2.8
  > 11. After this apparent failed connection attempt, that worker retries with the next address: `127.0.0.1`.
  > 12. That attempt succeeds, so that worker keeps running.
  > 13. The thread continues exiting by waiting for every task on its loop to finish. That worker never finishes, so the thread never exits.
- The before is in event order and still leaves the questions from Inference load open. The list answers each one on its own line, and the two events that were missing (the retry on the next address, the thread waiting on its tasks) become items 11 and 13.
