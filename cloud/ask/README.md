# Ask the books

A small Worker that answers a question only from passages found in the Shamela library.

1. A model turns the question into search phrases (`PLAN`). It never answers here.
2. Shamela's public research service is searched: the whole library, then the field's own shelves. In law, each of the four schools has its own seat, so one school never speaks for all.
3. The nearest passages are given to the model, which must quote them word for word.
4. Every quotation is looked up in its page. What is not there is removed; a slipped word is mended from the page.
5. A second call judges whether each quotation really carries its claim. If too little is left, the sentence is written again from the quotation alone and judged again (`MEND`). The same check judges the short answer. We only ask for a new lead when the evidence changes or the original lead fails.
   An editor's introduction is never given to the author: `kindOf` in `shamela.mjs` reads the page's chapter name and looks for words no old author used.
6. Nothing found: a second search with other words, then an honest "no answer".

Inside a book: `page` (a free question), `explain`, `compare`, `words`, `people`, `hadith`, `summary`, `quiz`. `explain`, `summary` and `quiz` use the open page only and are judged against the same window of text the writer saw. `compare` searches the other books, then weighs each point against the page: agrees, adds, differs.

While an answer is being written, each quotation is looked up at once and sent to the reader (`quote` events), so something true is on the screen within seconds.

## Models
`think.mjs` holds a ladder. Google's free tier first (`GEMINI_KEY`), then Groq (`GROQ_KEY`, optional), then Cloudflare's own Gemma 4, which needs no key and stops at `HOUSE_TOKENS` a day so it stays inside the free allowance. A model that says "too many requests" rests and the next one answers. `deep` questions start at `gemini-4-hydrogen`.
A reader may send a personal Gemini key (`x-key`): it is used for that request only and is never stored. `POST /v1/key` tells whether a key works, without spending anything.
Google's terms: the owner must be 18 or older, and the app must not be aimed at or likely to be used by people under 18 (https://ai.google.dev/gemini-api/terms). Without Google the server still works on Cloudflare's models; past the free share they cost $0.011 per 1,000 neurons, under one dollar for a thousand answers at about 70 neurons each.

## Memory
Public requests can reuse answers for 120 days. The key distinguishes numbers, context, scope and search depth. Private pages skip this shared answer cache. Android can reopen a matching answer from its local history without using a daily question.

Set POLISH=1 alongside GEMINI_KEY to enable scheduled improvements for up to two popular answers per run. They are disabled by default. The normal path uses up to six short sources for a general question, with extra room for comparisons and different legal schools. Only explicit deep searches get the largest context. Slow responses do not trigger speculative duplicate model calls.

Run `node cloud/ask/measure.mjs` for a deterministic local comparison using mock retrieval and model replies. Optionally pass a different worker directory as the first argument. The script checks two sourced points per case and counts calls and prompt characters. The second fixture runs with `node cloud/ask/measure-varied.mjs` and checks questions, explanations, summaries and a quiz on separate passages. Both scripts measure input volume. Neither measures billing or real model quality.

In 2.5 the worker limits explanations to a window around the selection, preserves significant numbers and negations, reduces repeated sentences and checks each quotation against the actual supplied evidence. The response header `X-Waqti-Version` identifies the release. The answer schema version remains 11 so valid cached responses can be reused. A request with personal text bypasses the shared answer cache.

## Run and deploy
Live since 2026-12-16 at https://waqti-thameen-ask.abdallahshaqoor8.workers.dev/v1/ask . Opening that address shows `strong`: `false` until the shared key is set, then the Google models that answer to it.

    node --test cloud/ask/test.mjs
    npx wrangler d1 create waqti-thameen-ask            # put the id in wrangler.jsonc
    npx wrangler d1 execute waqti-thameen-ask --remote --file cloud/ask/schema.sql
    npx wrangler deploy -c cloud/ask/wrangler.jsonc
    npx wrangler secret put GEMINI_KEY -c cloud/ask/wrangler.jsonc

Every device may ask 4 questions a day, whatever the source of the answer (own key and remembered answers included). Server failures are given back. `GET /v1/ask` with `x-device` returns `cap` and `left`.
