# Ask the books

A small Worker that answers a question only from passages found in the Shamela library.

1. A model turns the question into search phrases (`PLAN`). It never answers here.
2. Shamela's public research service is searched: the whole library, then the field's own shelves. In law, each of the four schools has its own seat, so one school never speaks for all.
3. The nearest passages are given to the model, which must quote them word for word.
4. Every quotation is looked up in its page. What is not there is removed; a slipped word is mended from the page.
5. A second call judges whether each quotation really carries its claim. If too little is left, the sentence is written again from the quotation alone and judged again (`MEND`). The short answer is rewritten from what survives.
   An editor's introduction is never given to the author: `kindOf` in `shamela.mjs` reads the page's chapter name and looks for words no old author used.
6. Nothing found: a second search with other words, then an honest "no answer".

Inside a book: `page` (a free question), `explain`, `compare`, `words`, `people`, `hadith`, `summary`, `quiz`. `explain`, `summary` and `quiz` use the open page only and are judged against the whole page. `compare` searches the other books, then weighs each point against the page: agrees, adds, differs.

While an answer is being written, each quotation is looked up at once and sent to the reader (`quote` events), so something true is on the screen within seconds.

## Models
`think.mjs` holds a ladder. Google's free tier first (`GEMINI_KEY`), then Groq (`GROQ_KEY`, optional), then Cloudflare's own Gemma 4, which needs no key and stops at `HOUSE_TOKENS` a day so it stays inside the free allowance. A model that says "too many requests" rests and the next one answers. `deep` questions start at `gemini-4-hydrogen`.
A reader may send a personal Gemini key (`x-key`): it is used for that request only and is never stored. `POST /v1/key` tells whether a key works, without spending anything.
Google's terms: the owner must be 18 or older, and the app must not be aimed at or likely to be used by people under 18 (https://ai.google.dev/gemini-api/terms). Without Google the server still works on Cloudflare's models; past the free share they cost $0.011 per 1,000 neurons, under one dollar for a thousand answers at about 70 neurons each.

## Memory
The same question in other little words is answered from D1. Each night the most asked answers are rewritten by the strongest model, and kept only if they prove at least as much.

## Run and deploy
Live since 2026-12-16 at https://waqti-thameen-ask.abdallahshaqoor8.workers.dev/v1/ask . Opening that address shows `strong`: `false` until the shared key is set, then the Google models that answer to it.

    node --test cloud/ask/test.mjs
    npx wrangler d1 create waqti-thameen-ask            # put the id in wrangler.jsonc
    npx wrangler d1 execute waqti-thameen-ask --remote --file cloud/ask/schema.sql
    npx wrangler deploy -c cloud/ask/wrangler.jsonc
    npx wrangler secret put GEMINI_KEY -c cloud/ask/wrangler.jsonc

Every device may ask 4 questions a day, whatever the source of the answer (own key and remembered answers included). Server failures are given back. `GET /v1/ask` with `x-device` returns `cap` and `left`.
