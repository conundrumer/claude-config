---
description: Instructions for calling Jev, TypeSafe's model for typed judgments.
disable-model-invocation: true
source: ["https://github.com/typesafe-ai/skills/blob/main/skills/typesafe-ai/SKILL.md"]
---

# Jev

Jev returns typed answers and probabilities, not generated text.

The key is in `JEV_API_KEY`. The SDKs read `TYPESAFE_API_KEY`, so set it from that key, e.g. `TYPESAFE_API_KEY="$JEV_API_KEY" python app.py`. The HTTP API takes the key as `Authorization: Bearer $JEV_API_KEY`. In web apps, keep the key server-side.

## Docs

Read the current docs before writing an integration.

| Task | Page |
| --- | --- |
| Prepare inputs and questions | [State](https://docs.typesafe.ai/concepts/state.md), [primitives](https://docs.typesafe.ai/primitives.md) |
| Handle uncertainty | [Confidence](https://docs.typesafe.ai/confidence.md) |
| Write API code | [HTTP API](https://docs.typesafe.ai/api.md), [Python SDK](https://docs.typesafe.ai/sdk/python.md), [JavaScript SDK](https://docs.typesafe.ai/sdk/javascript.md) |

## Questions

Choose the primitive by what the answer means, then read its page:

| Need | Primitive | Answer |
| --- | --- | --- |
| One of a defined set | [Choice](https://docs.typesafe.ai/primitives/choice.md) | One option, with a distribution over the options |
| Whether a condition holds | [Noul](https://docs.typesafe.ai/primitives/noul.md) | Probability of yes, with no separate confidence. Use one per label when several may apply. |
| Degree along a described dimension | [Score](https://docs.typesafe.ai/primitives/score.md) | Probability-weighted position on ordered levels |

Give each question the state it needs to answer, as named JSON fields when the state has several parts. Put the judgment in **instructions** and the possible answers in **criteria**. Question IDs are not sent to the model, so the question must carry its full meaning. Reference nested state with backticked paths such as `ticket.messages[0].text`.

Ask one narrow judgment per question. Use structured objects or arrays in instructions or criteria when definitions, exclusions, or examples make them clearer. Each Score level must describe a concrete situation on its own. Include a no-match outcome when nothing may fit. For selecting a value from candidates, make sure the candidates include it.

## Answers

Questions in one request run in parallel over the same state and can't see one another's answers. So ask independent questions together, and make a second request only when it depends on an earlier answer.

Choice and Score confidence measures how concentrated the distribution is. It does not mean the answer is correct. A Noul near 0.5 means yes and no are about equally likely, not a medium degree. To pick the best option, take the one with the highest confidence. Set thresholds only after testing them on representative cases.
