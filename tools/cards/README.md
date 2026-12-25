# Cards of the sayings

`scenes.js` draws the five hundred scenes: some thirty simple drawings under eighteen light, soft colours, each with its own places. `build.mjs` writes `scenes.txt`, which both apps read
(`android/app/src/main/assets/scenes.txt`, `ios/Content/scenes.txt`: the same file), and a page to look at them. `look.mjs` photographs many at once.

    py logos.py ASSETS.json && node build.mjs ASSETS.json TEMP_FOLDER

A line is one scene: `sky low ink dark` (the sky passes from the first colour to the second), then its shapes, parted by tabs: `f colour alpha path`, `l colour alpha width path`, `c colour alpha x y r`. Paths use M, L, C, Q and Z alone.
The strip is 1080 by 260, at the foot of the card; the card is a square of 1080 with the words in its very middle, and grows only for a very long text. The apps deal the scenes like a pack (181 at a time from a random start), so all pass before one returns.
