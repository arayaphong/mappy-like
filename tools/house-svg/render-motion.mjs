// One resvg process for the whole batch. Keep each SVG's definitions private.
import { readFileSync } from 'node:fs';
import { renderAtlasImage } from './atlas-render.mjs';

const frames = JSON.parse(readFileSync(0, 'utf8'));
for (const svg of frames) {
  process.stdout.write(renderAtlasImage(svg).pixels);
}
