# The hourglass

Three frame designs share the same blown glass and sand volume. The original has four finishes. Sakeena and Lunar Orbit have independent geometry. Mobile renderers interpolate the fill, animate the stream and select the colour of the sand at runtime.

For the two new frames, use a local environment containing Python 3.11, Blender bpy 4.2.13, NumPy 1.26.4 and Pillow. Run `python tools/glass/edition.py path/to/empty-output`. The batch produces 62 WebP assets, two front/back pairs and 29 intermediate turn views for each. Put identical copies into `android/app/src/main/assets/glass` and `ios/Resources/glass`. The batch resumes completed frames, so start in a fresh directory after any material or geometry change. Committed assets are ready for both projects.

| file | what it does |
| --- | --- |
| `shape.py` | the glass as numbers: its outline, where the sand lies at every moment (what leaves the upper bulb enters the lower one), how it slides while the glass is turned, and the camera |
| `hourglass.py` | Blender/Cycles: geometry, gold, enamel, crystal, sand, studio lamps. `--part back\|front\|bulb --level 0..48`, or `--turn 6..174` |
| `finish.py` | develops the measured light: film tone, and a transparency that keeps every highlight over the app's turquoise |
| `flow.py` | the falling thread, the grains that hop and roll on the hill, the skin that slides into the funnel: forty frames each, under real gravity |
| `pack.py` | masters in `.render/` -> `android/app/src/main/assets/glass/` |
| `icon.py`, `preview.py`, `film.py` | the launcher icon, a look without a phone, a short film |

The masters of 2026-12-16 are kept outside the repository, in `../Waqti-hourglass-masters` (copy them to `.render/` to pack again).

Photograph again (GitHub, about 25 minutes of waiting and 4 hours of runner time for all 173 pictures):

    bash scripts/render.sh            # jobs are in tools/glass/jobs.json; keep only the ones you need
    python tools/glass/pack.py && python tools/glass/icon.py .render android/app/src/main/assets/glass

The same numbers live in `Glass.kt` (`Eye`, `Sand`): if the camera, the levels or the angle of the sand change in `shape.py`, print the tables again and copy them there.
On a light page the glass stands in an enamel case (`Cased` in Kit.kt), because its transparency was measured over turquoise.
