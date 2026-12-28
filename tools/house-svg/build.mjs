// Write the mansion SVGs to build/ for comparison, or render the game atlas inputs.
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { house } from '../../assets/svg/house.mjs';
const art = new URL('../../assets/svg/', import.meta.url);

if (!process.argv.includes('--atlas')) {
  const out = new URL('../../build/art/house/', import.meta.url);
  mkdirSync(out, { recursive: true });
  for (const [name, svg] of Object.entries(house)) writeFileSync(new URL(name + '.svg', out), svg);
} else {
  const sheets = { ...house };
  const { Resvg } = await import('@resvg/resvg-js');
  const option = process.argv.indexOf('--render-scale');
  const scale = option < 0 ? 1 : Number(process.argv[option+1]);
  if (![1, 2, 4].includes(scale)) throw Error('Expected --render-scale 1, 2 or 4');
  const options = { font: { loadSystemFonts: false }, fitTo: { mode: 'zoom', value: scale } };
  // Keep the original atlas keys so Lua can use the same layouts and colour indices.
  for (const [key, file] of Object.entries({
    'sprites/item_scores': 'scores/SVG023-item_scores.svg',
    'sprites/multipliers': 'scores/SVG024-multipliers.svg',
    'sprites/wave_scores': 'scores/SVG025-wave_scores.svg',
    'sprites/goro_signs': 'signs/goro-score.svg',
    'ui/life_badge': 'hud/SVG026-B.svg',
    'ui/round_rose': 'hud/SVG027-B.svg', // Small red balloon, one round.
    'ui/round_five': 'hud/SVG028-B.svg',
    'ui/round_ten': 'hud/SVG029-B.svg',
    'ui/music_note': 'hud/SVG030-B.svg',
    'ui/game_over': 'signs/SVG032-A.svg',
    'ui/hurry': 'signs/SVG033-B.svg',
  })) {
    sheets[key] = readFileSync(new URL(file, art));
  }
  for (const [name, svg] of Object.entries(sheets)) {
    const image = new Resvg(svg, options).render();
    sheets[name] = image.asPng().toString('base64');
  }
  // Keep local SVG IDs isolated by rendering each pickup in its own document.
  const items = ['SVG013-radio', 'SVG014-tv', 'SVG015-computer', 'SVG016-painting', 'SVG017-safe'];
  sheets['sprites/items'] = items.map(name => {
    const source = readFileSync(new URL(`items/${name}.svg`, art));
    return new Resvg(source, options).render().asPng().toString('base64');
  });
  // This SVG is already 6x. sync-assets averages it down to the target density.
  const { artwork } = await import('../../assets/svg/neon.mjs');
  sheets['ui/neon'] = new Resvg(artwork('a', true)).render().asPng().toString('base64');
  process.stdout.write(JSON.stringify(sheets));
}
