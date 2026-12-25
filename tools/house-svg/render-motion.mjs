// One resvg process for the whole batch. Keep each SVG's definitions private.
import { readFileSync } from 'node:fs';
import { Resvg } from '@resvg/resvg-js';

const [scale, frames] = JSON.parse(readFileSync(0, 'utf8'));
const options = { font: { loadSystemFonts: false }, fitTo: { mode: 'zoom', value: scale } };
for (const svg of frames) {
  process.stdout.write(new Resvg(svg, options).render().pixels);
}
