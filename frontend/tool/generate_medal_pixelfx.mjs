// node tool/generate_medal_pixelfx.mjs /path/to/pixelfx [preview-directory]
import assert from 'node:assert/strict';
import { execFileSync } from 'node:child_process';
import { mkdirSync, writeFileSync, readFileSync } from 'node:fs';
import { resolve, dirname, join } from 'node:path';
import { fileURLToPath, pathToFileURL } from 'node:url';

const revision = '5294518ce7c72e48b6100a744596e0acf57f2826';
const checkout = resolve(process.argv[2] ?? '');
assert.equal(execFileSync('git', ['-C', checkout, 'rev-parse', 'HEAD'], { encoding: 'utf8' }).trim(), revision);
const load = path => import(pathToFileURL(join(checkout, path)).href);
const { createFrame, clearFrame, createFx, composite } = await load('src/core/index.js');
const { spriteSheet, contactSheet } = await load('tools/lib/fxlib.mjs');
const output = resolve(dirname(fileURLToPath(import.meta.url)), '../assets/effects/pixelfx');
const preview = resolve(process.argv[3] ?? '/private/tmp/doggy-pixelfx-preview');
mkdirSync(output, { recursive: true });
mkdirSync(preview, { recursive: true });

const size = 112, fps = 24, frames = 48;
for (const [season, name, copies] of [
  ['winter', 'snow', 2], ['summer', 'rain', 1],
  ['autumn', 'falling-leaves', 1], ['spring', 'cherry-blossoms', 1],
]) {
  const mod = await load(`src/fx/weather/${name}.js`);
  const field = createFrame(size, size);
  const effects = Array.from({ length: copies }, (_, i) => createFx(mod, {
    x: size / 2 + i * 13, y: size + 2, seed: mod.meta.options.seed + i * 9,
    light: 0, ...(season === 'summer' ? { density: 0.7 } : {}),
  }));
  // Foreground only: the original backdrop haze and ground would obscure the medal.
  effects.forEach(fx => fx.update(2));
  const rendered = [];
  for (let i = 0; i < frames; i++) {
    clearFrame(field);
    effects.forEach(fx => { fx.draw(field, 'front'); fx.update(1 / fps); });
    const clear = composite(field, new Uint8ClampedArray(size * size * 4), null);
    const color = clear.slice();
    let visible = 0;
    for (let p = 0; p < clear.length; p += 4) {
      const a = clear[p + 3] / 255;
      if (a) visible++;
      for (let channel = 0; channel < 3; channel++) color[p + channel] = Math.round(clear[p + channel] * a + 240 * (1 - a));
      color[p + 3] = 255;
    }
    assert(visible > 0 && visible < size * size * 0.3, `${season} frame ${i}: empty or obscures medal`);
    rendered.push({ t: i / fps, clear, color });
  }
  const effect = { id: `weather/${name}`, mod, meta: { ...mod.meta, size: [size, size], origin: [size / 2, size], duration: 2, fps, loop: false } };
  const r = { w: size, h: size, fps, frames: rendered };
  const sheet = spriteSheet(effect, r, season);
  assert.equal(sheet.json.meta.pixelfx.columns, 7);
  writeFileSync(join(output, `${season}.png`), sheet.png);
  writeFileSync(join(preview, `${season}.png`), contactSheet(effect, r, { max: 8, zoom: 3 }));
  console.log(`${season}: ${frames} frames, ${size}px, ${sheet.png.length} bytes`);
}
writeFileSync(join(output, 'LICENSE.txt'), readFileSync(join(checkout, 'LICENSE')));
