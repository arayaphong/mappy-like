// Write the mansion SVGs to build/ for comparison, or render the game atlas inputs.
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { house } from '../../assets/svg/house.mjs';
import { worldMap } from '../../assets/svg/world-map.mjs';
import { skillSheets } from '../../assets/svg/skills.mjs';
const art = new URL('../../assets/svg/', import.meta.url);

if (process.argv.length === 2) {
  const out = new URL('../../build/art/house/', import.meta.url);
  mkdirSync(out, { recursive: true });
  for (const [name, svg] of Object.entries(house)) writeFileSync(new URL(name + '.svg', out), svg);
} else if (process.argv.length === 3 && process.argv[2] === '--atlas') {
  const sheets = { ...house, ...worldMap, ...skillSheets };
  const { Resvg } = await import('@resvg/resvg-js');
  const { renderAtlasImage } = await import('./atlas-render.mjs');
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
    const image = renderAtlasImage(svg);
    sheets[name] = image.asPng().toString('base64');
  }
  // Keep local SVG IDs isolated by rendering each pickup in its own document.
  const items = ['SVG013-radio', 'SVG014-tv', 'SVG015-computer', 'SVG016-painting', 'SVG017-safe'];
  sheets['sprites/items'] = items.map(name => {
    const source = readFileSync(new URL(`items/${name}.svg`, art));
    return renderAtlasImage(source).asPng().toString('base64');
  });
  // This SVG is already 6x. sync-assets averages it down to 4x.
  const { artwork } = await import('../../assets/svg/neon.mjs');
  sheets['ui/neon'] = new Resvg(artwork('a', true)).render().asPng().toString('base64');
  process.stdout.write(JSON.stringify(sheets));
} else {
  console.error('Usage: node tools/house-svg/build.mjs [--atlas]');
  process.exitCode = 2;
}
