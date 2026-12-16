# Monthly medal effects

Source: https://github.com/patch-gg/pixelfx
Revision: `5294518ce7c72e48b6100a744596e0acf57f2826` (0.3.1).
MIT, Copyright (c) 2026 Patch and Hugo Duprez. The original license ships with the assets.

The four sheets are generated from `weather/snow`, `weather/rain`,
`weather/falling-leaves`, and `weather/cherry-blossoms`. They use the original
foreground drawing code on a cropped 112×112 field. Backdrop haze, ground and glow
are omitted so the existing medal remains readable. Winter uses two seeds for
density; rain uses density 0.7. Each sheet contains 48 frames at 24 fps in seven
columns (784×784 PNG). Flutter uses nearest-neighbour filtering and a short fade.

Regenerate without installing packages:

```sh
git clone https://github.com/patch-gg/pixelfx /private/tmp/doggy-pixelfx
git -C /private/tmp/doggy-pixelfx checkout 5294518ce7c72e48b6100a744596e0acf57f2826
cd frontend
node tool/generate_medal_pixelfx.mjs /private/tmp/doggy-pixelfx
```

The generator checks the revision and visibility of every frame, writes the
four transparent sheets and license, and renders contact sheets to
`/private/tmp/doggy-pixelfx-preview` for inspection. Pass a second argument to
choose a different contact-sheet directory.
