// The parts of the round map: small mansions, balloons, road pieces, round marks and the panel.
// Sizes are game units. defold/mappy/scenes/world_map_scene.lua places every part.
import { readFileSync } from 'node:fs';

const cream = '#ffdeae', edge = '#de9751', dark = '#0b0b14', wood = '#9c4630', woodLine = '#5b2318';
const red = '#de0000', blue = '#2168ff', green = '#00d400';
const roofs = [blue, red, green]; // By round, as in the mansions themselves.
const art = name => 'data:image/svg+xml;base64,' + readFileSync(new URL(name, import.meta.url)).toString('base64');
const picture = (file, x, y, w, h) => `<image href="${art(file)}" x="${x}" y="${y}" width="${w}" height="${h}"/>`;
const sheet = (w, h, body) => `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}">${body}</svg>`;
const at = (x, y, body, extra = '') => `<g transform="translate(${x} ${y})" ${extra}>${body}</g>`;
const dim = '<defs><filter id="dim" x="-20%" y="-20%" width="140%" height="140%"><feColorMatrix values=".10 .13 .05 0 .02 .11 .14 .06 0 .025 .17 .21 .09 0 .06 0 0 0 1 0"/></filter></defs>';

function arch(x, y, w, h, lit) {
  return `<path d="M${x - w / 2} ${y}V${y - h + w / 2}A${w / 2} ${w / 2} 0 0 1 ${x + w / 2} ${y - h + w / 2}V${y}Z" fill="${lit ? '#ffe95a' : dark}" stroke="${edge}" stroke-width=".8"/>`
    + `<path d="M${x} ${y - h}V${y}M${x - w / 2} ${y - h * .45}H${x + w / 2}" stroke="${edge}" stroke-width=".6"/>`;
}

let clips = 0;
function shingles(d, color) {
  const id = 'roof' + clips++, step = 4;
  let lines = '', shine = '';
  for (let row = 0; row < 9; row++) for (let k = -8; k < 9; k++) {
    const x = k * step + row % 2 * step / 2, y = -row * 2.7;
    lines += `M${x - 2} ${y - 2.7}v.7q0 2 2 2t2-2v-.7`;
    shine += `M${x - 1} ${y - 1.7}q.2 1 1 1.1`;
  }
  return `<clipPath id="${id}"><path d="${d}"/></clipPath><path d="${d}" fill="${color}"/><g clip-path="url(#${id})" fill="none">`
    + `<path d="${lines}" stroke="#000" stroke-opacity=".34" stroke-width=".6"/><path d="${shine}" stroke="#fff" stroke-opacity=".38" stroke-width=".5"/></g>`;
}

const beam = (x0, x1, y) => `<rect x="${x0}" y="${y}" width="${x1 - x0}" height="3" rx="1" fill="${cream}"/><rect x="${x0 + .8}" y="${y + .9}" width="${x1 - x0 - 1.6}" height="1.5" fill="${edge}"/>`;
const door = `<rect x="-2.7" y="-8" width="5.4" height="8" fill="${wood}" stroke="${woodLine}" stroke-width=".7"/><path d="M-1.5-6.8h3v2.2h-3zM-1.5-3.7h3v2.6h-3z" fill="none" stroke="#c9694a" stroke-width=".5"/><circle cx="1.7" cy="-3.9" r=".5" fill="#ffd84a"/>`;

// The origin is the middle of the doorstep. type follows the four mansions.
function mansion(type, color, lit) {
  const cr = `fill="${cream}" stroke="${edge}" stroke-width=".8"`;
  const roof = [
    shingles('M-17 0L-8-11.5H8L17 0Z', color) + `<path d="M-5.2 0V-9L0-14L5.2-9V0Z" ${cr}/>` + arch(0, 0, 5.4, 8, lit),
    `<path d="M-17 0L-14.5-7H14.5L17 0Z" ${cr}/>` + shingles('M-9.5 0V-7L-7.5-12.5H7.5L9.5-7V0Z', color)
      + `<path d="M-3.8 0V-6L-2.2-8.5H2.2L3.8-6V0Z" ${cr}/>` + arch(0, 0, 4, 6, lit) + arch(-12.4, -.8, 2.7, 4.2, lit) + arch(12.4, -.8, 2.7, 4.2, lit),
    shingles('M-17 0L-13-10.5H1L5.5 0Z', color) + arch(-6.5, -1.6, 4.4, 5.8, lit)
      + `<path d="M6 0L11.5-15.5L17 0Z" ${cr}/><path d="M8.6 0V-4A2.9 2.9 0 0 1 14.4-4V0Z" fill="${dark}"/>` + picture('../msvg/MSVG021-bell.svg', 8.3, -6.8, 6.4, 6.4),
    shingles('M-15 0V-9H15V0Z', color) + [-11.4, 0, 11.4].map(x => `<path d="M${x - 5.7} 0L${x}-13L${x + 5.7} 0Z" ${cr}/>` + arch(x, 0, 3.6, 5.4, lit)).join(''),
  ][type];
  return `<rect x="-14" y="-12" width="28" height="12" fill="${cream}"/><path d="M-13.6-12V0M13.6-12V0" stroke="${edge}" stroke-width=".8"/>`
    + arch(-9, -2.6, 4.4, 5.6, lit) + arch(9, -2.6, 4.4, 5.6, lit) + door + at(0, -14.5, roof) + beam(-17, 17, -14.5);
}

function castle(lit) {
  const tower = x => at(x, 0, `<rect x="-6" y="-26" width="12" height="26" fill="${cream}"/><path d="M-5.6-26V0M5.6-26V0" stroke="${edge}" stroke-width=".8"/>`
    + arch(0, -15, 4.4, 5.6, lit) + arch(0, -5, 4.4, 5.6, lit) + at(0, -28, shingles('M-8 0Q-2-6 0-14Q2-6 8 0Z', red)) + beam(-8, 8, -28.5)
    + `<path d="M0-41V-47" stroke="${cream}" stroke-width=".9"/><path d="M.4-47L6.5-45L.4-43Z" fill="#ffd200"/>`);
  return `<rect x="-20" y="-18" width="40" height="18" fill="${cream}"/>`
    + [-16.4, -9.6, -2.8, 4, 10.8].map(x => `<rect x="${x}" y="-22" width="4.6" height="5" fill="${cream}" stroke="${edge}" stroke-width=".7"/>`).join('')
    + beam(-20, 20, -18.5) + tower(-24) + tower(24) + arch(-11.5, -5, 4.4, 5.6, lit) + arch(11.5, -5, 4.4, 5.6, lit)
    + `<path d="M-5.5 0V-7.5A5.5 5.5 0 0 1 5.5-7.5V0Z" fill="${wood}" stroke="${edge}"/><path d="M0-13V0" stroke="${woodLine}" stroke-width=".7"/><circle cx="-1.4" cy="-5.6" r=".6" fill="#ffd84a"/><circle cx="1.4" cy="-5.6" r=".6" fill="#ffd84a"/>`;
}

const balloons = '<g transform="scale(.8)"><path d="M-8-15Q-5-5 0 0M8-15Q5-5 0 0M0-19V0" stroke="#0f0" stroke-width=".8" fill="none"/>'
  + picture('hud/SVG027-B.svg', -13, -26, 10, 20) + picture('hud/SVG027-B.svg', 3, -26, 10, 20)
  + picture('hud/SVG028-B.svg', -9.5, -33, 19, 19) + picture('hud/SVG030-B.svg', 7, -13, 12, 12) + '</g>';

// One mark: a button with its lower edge in shade. The lock covers rounds not reached yet.
function mark(w, face, side, body = '') {
  return `<rect x="${-w / 2}" y="0" width="${w}" height="12" rx="3" fill="#000"/><rect x="${1 - w / 2}" y="1" width="${w - 2}" height="10" rx="2.2" fill="${side}"/><rect x="${1 - w / 2}" y="1" width="${w - 2}" height="8.8" rx="2.2" fill="${face}"/>` + body;
}
const lock = '<rect x="-2.7" y="4.8" width="5.4" height="4" rx=".7" fill="#aeb6dc"/><path d="M-1.6 5V3.7a1.6 1.6 0 0 1 3.2 0V5" stroke="#aeb6dc" stroke-width=".9" fill="none"/>';
const road = d => `<g fill="none" stroke-linejoin="round"><path d="${d}" stroke="${cream}" stroke-width="6"/><path d="${d}" stroke="${edge}" stroke-width="3.2"/></g>`;

const rounds = [1, 2, 4, 5, 6, 8, 9, 10, 12, 13, 14];
const states = [[false, 'filter="url(#dim)"'], [false, ''], [true, '']]; // locked, open, cleared

// The coin of a perfect bonus round, with the M of Mappy.
const goldCoin = `<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 160 160">
  <defs>
    <linearGradient id="rim" x2=".5" y2="1"><stop stop-color="#fff39a"/><stop offset=".5" stop-color="#ffc21a"/><stop offset="1" stop-color="#d97a00"/></linearGradient>
    <radialGradient id="face" cx=".35" cy=".28" r=".8"><stop stop-color="#ffe96b"/><stop offset=".6" stop-color="#ffb70f"/><stop offset="1" stop-color="#ea8f00"/></radialGradient>
  </defs>
  <circle cx="80" cy="84" r="73" fill="#8a4300"/>
  <circle cx="80" cy="78" r="73" fill="url(#rim)"/>
  <circle cx="80" cy="78" r="56" fill="#b86200"/>
  <circle cx="80" cy="81" r="54" fill="url(#face)"/>
  <g fill="none" stroke-linejoin="round" stroke-linecap="round" stroke-width="17">
    <path stroke="#9a4c00" d="M53 112V58L80 90L107 58V112"/>
    <path stroke="#fffbe0" d="M53 106V52L80 84L107 52V106"/>
  </g>
  <path fill="none" stroke="#fff" stroke-width="8" stroke-linecap="round" d="M17 62Q26 30 56 17"/>
</svg>`;

export const worldMap = {
  'ui/gold_coin': goldCoin,
  // The empty line under each house keeps it out of the cell below.
  'map/houses': sheet(396, 96, dim + states.map(([lit, extra], row) => rounds.map((round, i) =>
    at(18 + 36 * i, 32 * (row + 1) - 1, mansion(round >> 2, roofs[round & 3], lit), extra)).join('')).join('')),
  'map/castle': sheet(198, 50, dim + states.map(([lit, extra], i) => at(33 + 66 * i, 50, castle(lit), extra)).join('')),
  'map/balloons': sheet(64, 28, dim + at(14, 28, balloons, 'filter="url(#dim)"') + at(46, 28, balloons)),
  // Locked, then cleared and current, each for one digit and for two.
  'map/marks': sheet(110, 12, at(11, 0, mark(14, '#3b4270', '#23284a', lock)) + at(33, 0, mark(14, '#ffdf4a', edge)) + at(55, 0, mark(14, '#ff2020', '#8a0000'))
    + at(77, 0, mark(20, '#ffdf4a', edge)) + at(99, 0, mark(20, '#ff2020', '#8a0000'))),
  // Across, up, the top right corner, a dot of the closed road, two stars.
  'map/road': sheet(48, 8, road('M0 4H8') + at(8, 0, road('M4 0V8')) + at(16, 0, road('M0 4H4V8'))
    + '<circle cx="28" cy="4" r=".95" fill="#5a628c"/><circle cx="36" cy="4" r=".45" fill="#ffdeae"/><circle cx="44" cy="4" r=".8" fill="#fff"/>'),
  'map/scenery': sheet(36, 24, '<path transform="translate(1.5 0)" d="M12.5 2A11 11 0 1 0 20 19A9.5 9.5 0 0 1 12.5 2Z" fill="#ffe95a"/>'
    + at(30, 24, `<rect x="-.9" y="-3" width="1.8" height="3" fill="${edge}"/><path d="M0-14.5L3.2-9H1.8L4.4-5H2.6L5-2H-5L-2.6-5H-4.4L-1.8-9H-3.2Z" fill="#0a8f2a"/><path d="M0-14.5L-3.2-9H-1.8L-4.4-5H-2.6L-5-2H-1.4Z" fill="#23d04c"/>`)),
  'map/badge': sheet(12, 12, picture('hud/SVG026-B.svg', 0, 0, 12, 12)),
  // The frame of one letter, still and with the arrows of the letter being chosen.
  'map/name-box': sheet(72, 44, `<rect x="4" y="5" width="28" height="34" rx="4" fill="#0b0f26" stroke="#3b4270" stroke-width="2"/>`
    + `<rect x="40" y="5" width="28" height="34" rx="4" fill="#0b0f26" stroke="#ffdf4a" stroke-width="2"/><path d="M37 22l3-3.4v6.8zM71 22l-3-3.4v6.8z" fill="#ffdf4a"/>`),
  'map/letter': sheet(16, 16, '<rect x=".5" y=".5" width="15" height="15" rx="3" fill="#ff2020"/>'),
  'map/panel': sheet(224, 36, `<rect x="4" y="2" width="216" height="32" fill="#000" stroke="${cream}" stroke-width="3.4"/><rect x="4" y="2" width="216" height="32" fill="none" stroke="${edge}" stroke-width="1.6"/>`),
};
