# Given–New Contract

The contract: the reader is never asked to hold something the text has not yet supplied. Whatever a sentence treats as given must be identifiable from what came before, and whatever is new must arrive marked as new. The conventional name is the given–new contract (Clark and Haviland). It has three faces, each a way the text can hand the reader something before its anchor: order, referents, and inference load.

## Two costs

A breach costs the reader in one of two ways. Either the item has no available reading yet, and the reader holds it until the anchor arrives (buffering); or the item has a default reading, and the reader commits to it, builds on it, and later has to undo it (reanalysis). The second is the garden path. The reader is an incremental parser and commits to the most available reading at each point (Frazier's minimal attachment and late closure are the classic accounts); a garden-path sentence is one whose local ambiguity later resolves against that commitment.

Which cost a breach produces depends on whether the form has a complete default reading. An indefinite defaults to a new entity. A bare definite defaults to a generic. A main clause before its condition defaults to unconditional: "Tests fail at teardown" is complete before "if async tasks are still running" arrives. A consequence before its mechanism defaults to whatever mechanism the reader guesses. Each of these lets the reader commit, so each garden-paths. A periodic sentence withholds the main clause, so the reader cannot commit and buffers instead.

Reanalysis is the worse cost. The reader does not feel the breach where it happens, only later, and then pays twice: once to notice, once to rebuild.

Three garden paths from one revision, at three levels:

- Syntactic: the test name `test_a_pool_opened_inside_a_test_client_request_does_not_hang_the_client`. "A pool opened" parses first as subject and verb, the pool opening something, and "does not hang" then forces the reduced relative: a pool *that was* opened inside a request. `test_a_test_starts_without_the_previous_test_pool` has the same shape, with "test a test" read as verb and object until "starts" arrives.
- Clause-level: "The admin cost analytics tests lose a file-local reset that set the pool to `None` without closing it, so the fixture did not see the pool." The "so" attaches to the main clause on first pass: losing the reset made the fixture blind. The intended cause sits inside the relative clause, the reset setting the pool to `None`, and the reader has to move the attachment.
- Discourse-level: "There is a worker still on its `::1` connection attempt", after three workers have been introduced. The indefinite commits the reader to a fourth worker, and the next items, which need it to be one of the three, force the reanalysis.

## Order

The move: run the sentence in the order the events happen. Open with the frame — a time, trigger, or purpose the reader already holds — then the action, then the consequence. The reader walks the timeline and never holds a dangling consequence waiting for its condition.

The conventional names: given-before-new (theme–rheme, from functional sentence perspective) and iconic ordering (sentence order mirrors event order).

### Mechanics

- Front the circumstance: "At test teardown," / "At shutdown," / "When an MCP session fails," / "In tests,".
- Then the actor and its action, in cause-then-effect order.
- Conditions become if-clauses placed before their results: "If any async task is still running after that, the test fails."
- The move also works at clause level for reasons: "To match prod behavior, it is awaited" puts the purpose before the verdict.

## Referents

A referent is introduced by the event that creates it. After that it is picked up, and never introduced again.

- An indefinite noun phrase introduces a new discourse referent (Discourse Representation Theory). "There is a worker still on its `::1` attempt", said of one of three workers already on the table, has a fourth worker as its default reading. The reader commits to it and reanalyzes later, or catches it and makes a bridging inference (Clark) to one of the three. Either way is the "pulled out of nowhere" feel. A partitive anchors to the set instead: "One of the other two workers is still on its `::1` attempt."
- An indefinite with a restrictive modifier ("a slow detached task", "a failing session's teardown") smuggles a condition in as an existence claim. The condition unpacks into an if-clause or a when-clause before its result.
- The definite article accommodates: "the pool" can read as any pool, and the reader lets it pass. The anaphoric demonstrative cannot: "that pool" picks up only the instance the text introduced. A back-reference by position does the same work: "the handler that asked for it in step 3".
- One entity keeps one name. "Loop shutdown" and "thread exit" for one process is elegant variation (Fowler), and it breaks pickup: the reader has no way to know the second name is the same referent. "The next address", before any address has been introduced, is a pickup with nothing to pick up.
- A pronoun with two candidates ("`TestClient` starts a thread with its own event loop, and it runs the handler on that loop") is a pickup with two anchors, which is none.

## Inference load

Cause and effect can both be present and in order, and the link between them still missing: "That attempt succeeds, so the worker keeps running." Success does not entail survival; the skipped event is the worker adding the connection to the pool and going back to waiting for more work. The reader bridges again, this time across a coherence relation instead of a referent. From the reader's side it sounds like a question: "what is making it cancel?", "why does it wait for the loop?", "why does the test hang?" Each question marks an event the writer had in mind and did not write.

## When it applies

Inside a spec or any prose where the reader is building a mental model: narrate the machine in the order it runs. It does not apply to a summary lead, where the punchline comes first by design. Consequence-first is a summary instinct; applied inside a spec it forces the reader to buffer.

## Examples

All pairs are from one PR description's revision.

**Gate behavior**

- Before: "Tests fail at teardown if async tasks are still running. Detached tasks are drained first, so tests need no cleanup."
- After: "At test teardown, detached tasks are drained. If any async task is still running after that, the test fails."
- The before states the verdict, then backfills the mechanism; the reader must revise their model. The after runs forward: teardown, drain, check, verdict.

**Shutdown drain**

- Before: "The server and worker drain detached tasks at shutdown."
- After: "At shutdown, the server and worker drain detached tasks."
- Minimal form of the move: the time frame moves from trailing modifier to opening frame.

**Bug narration**

- Before: "`MCPSessionPool._retire` dropped a failing session's teardown task, so `aclose()` didn't wait for it."
- After: "When an MCP session fails, `MCPSessionPool._retire` dropped the teardown task, so `aclose()` didn't wait for it."
- The trigger leaves its buried position as an adjective ("a failing session's") and becomes the opening clause; the causal chain then reads trigger, drop, consequence.

**Decision with trade-off** — three applications in one item.

- Before: "A detached task still running at test teardown could be awaited or cancelled. It is awaited, so it runs the same way it would in prod. Trade-off: a slow detached task now makes its test slow."
- After: "At test teardown, a running detached task could be awaited or cancelled. To match prod behavior, it is awaited. Trade-off: if the detached task is slow, it slows down the test."
- First sentence: the time frame moves to the front. Second: the purpose moves before the verdict. Third: the packed adjective ("a slow detached task") unpacks into an if-clause before its consequence.

**Opening diagnosis**

- Before: "Async tasks can persist past where anyone accounted for them — a mocking window, or the test itself."
- After: "In tests, async tasks can persist for longer than they should. This can cause tests to fail from races and conflicts in shared module state."
- The setting fronts the sentence, and cause and effect split into two sentences in causal order.

## Long chains

The paragraph form has a ceiling. A chain of a dozen events can be event-ordered and still unreadable as a paragraph, because prose connectives ("so", "which results in", "and") join any two clauses, and they carry a missing referent or a skipped event as smoothly as a real link. The numbered list removes the connectives. Every gap becomes a visible jump between two items, and every unresolved referent stands alone on its line.

The list form has its own mechanics, which are the contract applied across items instead of within a sentence:

- One event per item: one actor doing one thing. Two actors, an actor plus a state, or a cause packed with its effect are two items.
- Each item opens with the previous item's result: "The handler has returned, so `TestClient` tells the thread to exit." Given-before-new across items is what makes "what triggered this?" answerable without looking back.
- Statements that are true and are not events — why there are three workers, why the timing only sometimes lines up, whether a step is fixed in a later version — hang as sub-bullets off the item they annotate. The numbered line stays timeline; the sub-bullet layer holds the commentary.
- A contingent condition attaches to the contingent step, so the reader sees which link in the chain is the weak one.
- Adjacent items expose what prose absorbs: "waits for the pool's 30s timeout" next to "pytest-timeout kills it after 10s" only read as a contradiction once they were adjacent.

**Mechanism as paragraph, then as list** — from a second PR description's revision.

- Before: "In psycopg 3.2.3, during a connection attempt, task cancellations are incorrectly treated as failed connection attempts, which results in the psycopg pool worker persisting and the loop not shutting down. This incorrect behavior is fixed on 3.2.13."
- After:
  > 9. The thread begins exiting by cancelling every task on its loop, including that worker.
  > 10. In psycopg 3.2.3, that worker incorrectly treats the cancellation as a failed connection attempt.
  >     - This is fixed in psycopg 3.2.8
  > 11. After this apparent failed connection attempt, that worker retries with the next address: `127.0.0.1`.
  > 12. That attempt succeeds, so that worker keeps running.
  > 13. The thread continues exiting by waiting for every task on its loop to finish. That worker never finishes, so the thread never exits.
- The before is in event order and still hides three things: what cancels the task, why a failed attempt leads to a persisting worker, and what "the loop not shutting down" has to do with the test. The list makes each one a line, and the two that were missing (the retry on the second address, the thread waiting on its tasks) become items 11 and 13.
