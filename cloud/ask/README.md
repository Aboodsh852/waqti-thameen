# Ask the books

A small Worker that answers a question only from passages found in the Shamela library.

## 5.0: all the books, in their own words (not deployed yet)

An open question with no chosen shelf is answered by `study.mjs` from our own index of the whole library in a private R2 bucket (`LIBRARY`):

- `stacks.mjs` reads `k/`: the text of 8,301 books of Shamela in eight parts, passage by passage. Every passage keeps its printed volume and page and the chapter it stands in; the words of the chapter are searched with it. Left out: other prints of a book that is there, five collections of fatwas that are searched as fatwas, and Dar al-Ifta al-Misriyya (the owner's wish).
- `shelf.mjs` reads `f/`: 153,000 fatwas, by words and by meaning.

1. `PLAN` names the matter and writes old wordings of it.
2. All shelves are searched for every question. The passages are put in order by meaning (`bge-m3`); `ROOMS` says how many seats the shelves that own the matter have, the others compete for four free seats.
3. The decision model (`clef`) goes over some twenty-five passages and fatwas and gives each a chance of answering this very matter. The best seven to ten are read.
4. `READ` points at line numbers only. The code copies those lines.
5. `clef` sets the chosen texts side by side: which answers, which completes, which speaks of another matter and is dropped, and whether they differ. Where the books differ the answer is marked `split` and no one saying is called the answer.
6. The text that takes the first place is judged alone by `clef` and `clef-2`; the mean of their chances must reach `SURE`. Books come first. (Until 2026-12-26 a fatwa took the first place where no book spoke of the very case; see below.)
7. If it is not reached, what is missing is named and looked for once more, in the books and in the fatwas.

No sentence the reader sees is written by a model. If the decision models are away, a model that writes its verdict (`JUDGE`, `CHECK`) judges. A chosen shelf or book, and the tools inside a book, still use the way described below. If the library cannot be read, the old way answers.

### What never goes to a model

`facts.mjs` is asked first. It answers at once, for nothing, and such an answer is not taken from the reader's questions of the day; it stays open when his share or the house's share is spent (`FREE` limits it per device).

- `heirs.mjs`: the shares of an estate, by reckoning; also from a table of heirs (`mode: heirs`). Every kinsman who is named is told his state. A small model is asked only who the heirs are, when the wording is not a plain list.
- `quran.mjs`: the mushaf: numbers, places, words, meaning, parsing, causes of revelation, from the books of tafsir.
- `hadith.mjs`, `sayings.mjs`: the grade and the meaning of a hadith, and who said a saying. What books ascribe to the Prophet is never told without what the men of hadith say of it, and one book alone is no witness for anyone.
- `people.mjs`, `lexicon.mjs`: the men and the words.
- `page.mjs`: the tools of an open page.

### Beside the library

A read from the bucket takes a tenth of a second and only six may run at once, while a question needs some two hundred. `desk.mjs` is the door: it hands a question to the desk, a Durable Object that sits beside eight others (`parts.mjs`), each of which keeps an eighth of the library on its own disk and fills it by itself from the bucket (a few minutes after the first question; until then it reads from the bucket). After a new edition of the library call `renew` on each. If the desk is away the worker answers by itself, slower. Compared place by place with the library on the laptop: five searches, 600 passages, all the same.

### The engine of three voices (`engine.mjs`, 2026-12-25)

It takes the place of the engine described above (`study.mjs`), which stays as the fallback when it stumbles. `clef-flash` chooses the passages, points at their lines and lays the four best side by side; `clef-2`, and `clef` where it is needed, say whether one of them answers. An answer they leave in doubt goes before two models that think before they judge (`DOUBT`: DeepSeek V4.1 Flash and Gemma 4) and is called certain only if both accept it. Then:

- `lock.mjs`: another degree of kinship is never accepted; all the models took a niece for the grandchild of an aunt.
- `GRAVE` in `worker.mjs`: circumcision of girls, abortion, blood, takfir, a reader's own divorce, self-harm and beating are never called certain and say where to turn.
- `contested`: two models say only whether the matter is known to be disputed; the reader is then told that there may be another saying. Of 20 certain answers whose ruling differs from the mufti's, 14 carry a mark or this notice (4 before it). Six still do not: this is the weakest point.
- `honest`: words that are not a verse never stand between the brackets of the Quran, whatever the print has.
- `spare.mjs`: when the share of the day is spent, the places where scholars spoke of the matter, by the names of 1.8 million chapters (`Heads`), with no model at all.

Measured on 105 real questions of aliftaa.jo that no engine had seen, every certain answer read against the official fatwa (by Claude, not by a scholar): 64 called certain, none about another matter, some three to five incomplete, some five that give another saying than the mufti's; 97 neurons a question. On the first 40 of them the older engine called 19 certain at 344 neurons, this one 24 at 101. Everyday questions: 39 of 40 at 66 neurons (these were used while building). The notice of dispute, the grave matters and the guard of the brackets came after most of these runs.

### The ruling comes from books alone (the owner's rule, 2026-12-26)

`ready.mjs` says what a ready-made fatwa is: the fatwa sites, the collections of the muftis of our time (shelf 22, dead after 1350 or living), and passages of journals that print a question with its answer. The fatwas of the old are books like others. A ready fatwa never stands as the ruling and never counts for certainty; at most one is shown, last, under «للاستئناس». `booksOnly` is the last guard, whichever engine answered. `READY=1` brings the former rule back, for comparison only; a shelf that the reader chose himself is left as he chose it. In return more passages of books are seated (15 instead of 11), the chapter names are searched by meaning for every question, and the books on the matters of our time (`TODAY`: the journal of the Fiqh Academy, the books on new transactions) are searched beside the comparative ones.

First trial of the rule (questions 149 to 188, 4,158 neurons, 104 each): every ruling came from a book; 8 were called certain, where the former rule had 25 of which 18 stood on ready fatwas. Read by hand: none of the 8 speaks of another matter, one (160) tells one side of a dispute without a notice; of the 32 others some nine hold the ruling, though it was not called certain.

`cited.mjs` came of it and is NOT tried with the models and is OFF (`LED` = 1 turns it on); the owner settled on the version before it (2026-12-26): the nearest fatwas quote the scholars («Ibn Qudama said in al-Mughni: …»); the quoted words are looked for in the library, and the page of the scholar's own book is laid before the judges. No model, no cost. For 25 of the same 40 questions it finds at least one such page.

### 2026-12-26: kinship, the other saying, the memory, the night

- `kin.mjs`: who may marry whom is reckoned from a family tree (blood, marriage, milk). A question whose every word is known is read by code and costs nothing; a story is put into lines by two models, and counts only if both trees end in the same verdict (about 25 to 35 neurons). On 15 real stories: 10 as the mufti ruled, 4 silent, 1 rightly silent, none against him; these were used while building. On titles of fatwas: 37 read plainly, then 8 new ones, all as the fatwa says. Before the rule of known words it took about 30 of 88 titles for what they were not.
- `other.mjs`: where a matter is known to be disputed and the answer shows one side, the books are searched for a text that rules otherwise; two different judges must let it pass and it must name what was asked about. It finds one in about a quarter of such matters (about 35 to 60 neurons, only there); of those read by hand none was of another matter. The same question may find it once and miss it once.
- `bank.mjs`: a sure answer is kept for 150 days and opened when the question comes back in other words. Live: 11 of 12 rewordings opened, 0 of 14 look-alikes, 16 neurons instead of 108, half a second.
- `night.mjs`: the rest of the free share may answer the questions asked most before midnight UTC. OFF (`FILL` = 0) until the owner asks for it, and it needs `seeds.txt` in the bucket. It counts only what this server used: other workers of the account draw on the same free share.
- `by`: a ruling taken from one house of fatwa says so.

Eighty questions of aliftaa.jo that neither engine had seen (109 to 188), read by hand, not by a scholar: this engine was sure in 46 at 108 neurons, the one before it in 35 at 344. Rulings against the mufti without any notice: 6 of the 46 (four of them are fatwas of one house, which `by` now names), 1 of the 35; where both were sure (29 questions) 2 against 1. So the extra sure answers are the less certain ones.

### Two rules for quoting

- A colon ends nothing. About a quarter of the passages begin right after one, and one in a hundred after «it was said:»; `whole` brings what stands before them, or a mere saying would pass for the ruling. The later sentences of an objector are marked the same way (`objections` in `study.mjs`).
- A fatwa cut between its question and its answer is joined (`answered`).

What was measured (2026-12-25) before these last changes, every answer read and judged by hand:

- 40 new questions on the whole library, most of them disputed: 39 called certain, no wrong ruling among them. Two did not say that the schools differ, two began in the middle of a sentence (mended since: `whole` in `stacks.mjs`, `cont` in `study.mjs`).
- 40 other new questions, one version earlier: 38 called certain, no wrong ruling, 4 did not say that the schools differ. The reviewer now sees every chosen passage, also those the reader passed over, and is asked of each whether it rules otherwise.
- 28 hard ones (dialect, long stories): 11 certain, all right; the rest called near or a neighbouring matter.
- On 126 marked answers the mean of `clef` and `clef-2` kept 83 of 94 right ones and let none of 32 wrong ones through. The sharper questions beside the first one matter (`SINGLE`).
- What did not help: stronger readers (DeepSeek V4.1 Flash, GPT-OSS 120B, Inkling 2 Small, at two to four times the price), a third reviewer, and a third model that names the matter for the search.
- Dividing an inheritance is reckoned now: 995 of the 1,000 questions of the published QIAS 2025 exam; in natural wordings 1,403 of 1,435 shares.
- About 300 neurons a question, 370 for a hard one.

A question is counted only after its answer is kept. `TRIES` limits attempts per device, `HOUSE_NEURONS` the shared daily cost. The index itself is never in this repository.

## The way through Shamela's own search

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
Google's terms: the owner must be 18 or older, and the app must not be aimed at or likely to be used by people under 18 (https://ai.google.dev/gemini-api/terms). Without Google the server still works on Cloudflare's models; past the free share they cost $0.011 per 1,000 neurons, under one dollar for a thousand answers at about 72 neurons each (measured on 53 unseen questions, 2026-12-24: 37 called certain, 36 of them right and one incomplete).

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

Every device may ask 4 questions a day (`PER_DEVICE`; both apps read the number from the server), whatever the source of the answer (own key and remembered answers included). A question is counted only once its answer is in hand. `GET /v1/ask` with `x-device` returns `cap` and `left`.
