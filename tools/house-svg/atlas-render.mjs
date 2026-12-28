// The motion sheets and static art share the game's four texels per logical unit.
import { Resvg } from '@resvg/resvg-js';

const options = { font: { loadSystemFonts: false }, fitTo: { mode: 'zoom', value: 4 } };

export function renderAtlasImage(svg) {
  return new Resvg(svg, options).render();
}
