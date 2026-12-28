---
description: Instructions for calling Echo, a model that writes in a named person's voice.
disable-model-invocation: true
source: ["https://echo.fulcrum.inc/dev/"]
---

# Echo

The key is in `ECHO_API_KEY`. The base URL is `https://echo.fulcrum.inc/api/v1`, and the only model is `echo`. Both Chat Completions and the Responses API work.

```python
import os

from openai import OpenAI

client = OpenAI(base_url="https://echo.fulcrum.inc/api/v1", api_key=os.environ["ECHO_API_KEY"], timeout=900)
reply = client.chat.completions.create(
    model="echo",
    messages=[{"role": "user", "content": "Explain GRPO in one paragraph."}],
    extra_body={"persona": "Emily Dickinson"},
)
text = reply.choices[0].message.content
```

```bash
curl -sS https://echo.fulcrum.inc/api/v1/chat/completions \
  -H "Content-Type: application/json" \
  -H "Authorization: Bearer $ECHO_API_KEY" \
  -d '{"model": "echo", "persona": "Emily Dickinson", "messages": [{"role": "user", "content": "Explain GRPO in one paragraph."}]}' \
  | jq -r '.choices[0].message.content'
```

## Parameters

- `persona` — the writer's name. Every request needs it. It works best with widely published writers, or with writing samples in the message.
- Reasoning effort — `low` (the default), `medium`, `high`, or `max`. Set `reasoning_effort` in Chat Completions, or `reasoning={"effort": ...}` in the Responses API. Above `low`, a reply often takes a minute or more, so stream it. The reasoning comes back apart from the text: as `reasoning_content` in Chat Completions, and as reasoning items in the Responses API.
- Length — output is capped at 20,480 tokens, thinking included. Set `max_tokens` (Chat Completions) or `max_output_tokens` (Responses) up to 131,072 for more.

Echo is stateless. For a conversation, send the whole history on every turn, including Echo's previous outputs.

## Prompting

Give Echo plain facts and let it choose the wording. Do not write the prompt in the target voice. Echo follows an outline closely, so a styled or sloppy outline makes the output worse.

```text
Facts, in order:
- Jasmine is testing the app on Tuesday.
- Two schedulers will get 7 or 8 proposals each.
- Each proposal names a dollar saving.

Write a Teams message of about 100 words in my voice from these facts.
```

The prompt can also include:

- A length, like "about 800 words". Echo treats it as a rough target.
- Writing samples, for a writer Echo doesn't know, such as the user. Paste a few of their posts above the request and pass their name as `persona`.
- A draft to revise, with what to change.

## Checking the output

Echo can invent quotes, citations, links, dates, and statistics, and attribute statements to real people. Check every fact in the output against the facts you gave it.
