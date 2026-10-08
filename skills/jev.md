---
description: Instructions for calling Jev, TypeSafe's model for typed judgments.
disable-model-invocation: true
source: ["https://docs.typesafe.ai/api.md"]
---

# Jev

Jev returns typed answers and probabilities, not generated text. These instructions are for calling it from the shell during a session. To write Jev into project code, start from the [docs index](https://docs.typesafe.ai/llms.txt) and the [Python](https://docs.typesafe.ai/sdk/python.md) or [JavaScript](https://docs.typesafe.ai/sdk/javascript.md) SDK page.

## Calling it

```bash
curl -sS https://api.typesafe.ai/v1/systemone \
  -H "Authorization: Bearer $JEV_API_KEY" \
  -H "Content-Type: application/json" \
  -d @- <<'EOF' | jq '.answers'
{
  "model": "jev-latest",
  "state": "Help! My payouts have been failing for 3 days.",
  "questions": {
    "is_urgent": {
      "type": "noul",
      "instructions": "Does this convey urgency?",
      "criteria": {"true": "Explicitly time-sensitive", "false": "No urgency expressed"}
    },
    "department": {
      "type": "choice",
      "instructions": "Which team should handle this?",
      "criteria": {"billing": "Payments, invoicing, refunds", "technical": "Bugs, outages, integrations", "other": null}
    },
    "frustration": {
      "type": "score",
      "instructions": "How frustrated is the customer?",
      "criteria": ["Calm", "Frustrated", "Very angry"]
    }
  }
}
EOF
```

To pass a file as the state, build the body with `jq -n --rawfile s FILE '{model: "jev-latest", state: $s, questions: {...}}'`.

## Request

- `state` — a string, object, or array.
- `questions` — a map from IDs you choose to questions. Answers come back under the same IDs. Each question has `type`, `instructions`, and `criteria`.

| `type` | `criteria` | Answer fields |
| --- | --- | --- |
| `noul` (yes/no) | Optional: `{"true": ..., "false": ...}` | `noul`: probability of yes |
| `choice` | Required: a map from each option to its description, or `null`. At most 255 options. | `choice`: the most likely option. `probabilities`: a map from each option to its probability. `confidence`. |
| `score` | Required: an ordered array of 2 to 10 levels. | `score`: a level index, which can fall between levels. `legend`: a map from each index to its level. `probabilities`: a map from each index to its probability. `confidence`. |

`instructions` and each criterion can also be an object or an array. Put the question in one field and the data it refers to in other fields, and refer to those fields by name in backticks.

## Questions

Give each question the state it needs to answer, as named JSON fields when the state has several parts. Question IDs are not sent to the model, so the question must carry its full meaning. Reference nested state with backticked paths such as `ticket.messages[0].text`.

Ask one narrow judgment per question. Each Score level must describe a concrete situation on its own. Include a no-match option when nothing may fit. For selecting a value from candidates, make sure the candidates include it.

## Answers

Questions in one request run in parallel over the same state and can't see one another's answers. So ask independent questions together, and make a second request only when it depends on an earlier answer.

Choice and Score `confidence` is between 0 and 1 and measures how concentrated the distribution is. It does not mean the answer is correct. A Noul near 0.5 means yes and no are about equally likely, not a medium degree. To pick the best option, take the one with the highest confidence.

## Errors

- `401` — the key is missing or invalid.
- `422` — the body failed validation. The response names the bad field.
- `429`, `529` — rate limited or overloaded. Retry with backoff.
