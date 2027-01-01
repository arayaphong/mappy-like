// The skills: coin icons (style A in docs/skill-icons.svg), the perfect mark and the light effects.
// Own work. Skill Lab uses the same icons. The origin of an icon is its middle; the radius is 7.6.
const star = (n, R, r, turn) => Array.from({length:2*n}, (_, i) => {
  const a = turn + Math.PI*i/n - Math.PI/2, q = i % 2 ? r : R
  return (i ? 'L' : 'M') + (q*Math.cos(a)).toFixed(2) + ' ' + (q*Math.sin(a)).toFixed(2)
}).join('') + 'Z'
const leaf = 'M0-.6C-1.2-2.2-3.6-3.2-3.6-5.2C-3.6-7.2-1-7.6 0-5.7C1-7.6 3.6-7.2 3.6-5.2C3.6-3.2 1.2-2.2 0-.6Z'
export const symbols = {
  bomb: `<path d="${star(9,7,3.9,.1)}" fill="#ff3b00" stroke="#7a1000" stroke-width=".7" stroke-linejoin="round"/><path d="${star(9,5,2.8,.1)}" fill="#ffc21a"/><circle r="2.1" fill="#fffbe0"/>`,
  run: '<path d="M1.9-7.3L-4.9 1.1H-.7L-2.1 7.3L5-1.7H.7Z" fill="#ffdf1a" stroke="#8a4300" stroke-width=".8" stroke-linejoin="round"/><path d="M1-5.2L-3.2 .2H.3" fill="none" stroke="#fff9c4" stroke-width=".8" stroke-linecap="round" stroke-linejoin="round"/>',
  luck: '<path d="M.2 .5Q1 4.4 3.6 6.8" stroke="#0a7a22" stroke-width="1.5" fill="none" stroke-linecap="round"/>' + [45,135,225,315].map(a =>
    `<path transform="rotate(${a}) scale(.93)" d="${leaf}" fill="#22d14a" stroke="#06601c" stroke-width=".7"/><path transform="rotate(${a})" d="M0-1.5V-4.4" stroke="#b6ffbf" stroke-width=".55" stroke-linecap="round"/>`).join(''),
}
const faces = {
  bomb: ['#4a1030','#1f0418','#ff8a5a','#c01818'],
  run: ['#1d4fd0','#0a1f6a','#8fc4ff','#2168ff'],
  luck: ['#0b4a3a','#03211a','#9cf0b0','#129a44'],
}
const coin = (key, [in0,in1,rim0,rim1]) => `<defs><radialGradient id="f" cx=".4" cy=".3" r=".8"><stop stop-color="${in0}"/><stop offset="1" stop-color="${in1}"/></radialGradient><linearGradient id="r" x2=".4" y2="1"><stop stop-color="${rim0}"/><stop offset="1" stop-color="${rim1}"/></linearGradient><filter id="gray"><feColorMatrix values=".16 .22 .08 0 .05 .16 .22 .08 0 .06 .17 .24 .10 0 .10 0 0 0 1 0"/></filter></defs>`
  + `<g GRAY><circle r="7.6" fill="#000"/><circle r="7.3" fill="url(#r)"/><circle r="6.1" fill="url(#f)"/><g transform="scale(.74)">${symbols[key]}</g><path d="M-5.6-3.6A6.7 6.7 0 0 1-2-6.4" stroke="#fff" stroke-width=".8" stroke-linecap="round" fill="none"/></g>`

// The fourth reward and the mark of a perfect bonus round (docs/skill-reward-icons.svg).
const twice = 'M-4.3-.9L-1.5 2.3M-1.5-.9L-4.3 2.3M.5-1.7C.7-4 4.1-4 4.1-1.6C4.1 .2 1.6 1.2 .5 3H4.3';
symbols.double = `<g transform="scale(1.3514)" fill="none" stroke-linecap="round" stroke-linejoin="round"><path d="${twice}" stroke="#5a2600" stroke-width="2.6"/><path d="${twice}" stroke="#ffe95a" stroke-width="1.5"/></g>`
faces.double = ['#5a2aa8','#200a4a','#e0b8ff','#8a3aff']
const order = ['bomb','run','luck','double']
// Coins get their own copy of the ids, for several in one sheet.
export const icon = (key, grey = false) => coin(key, faces[key]).replace(' GRAY', grey ? ` filter="url(#gray)"` : '')
  .replace(/id="(f|r|gray)"/g, `id="$1-${key}${grey ? 0 : 1}"`).replace(/url\(#(f|r|gray)\)/g, `url(#$1-${key}${grey ? 0 : 1})`)
const sheet = (w, h, body) => `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}">${body}</svg>`
const at = (x, y, s, body) => `<g transform="translate(${x} ${y}) scale(${s})">${body}</g>`
const row = (keys, size, y, grey) => keys.map((key, i) => at(size*(i+.5), y+size/2, size/16, icon(key, grey))).join('')
const both = (keys, size) => sheet(size*keys.length, size*2, row(keys, size, 0, false)+row(keys, size, size, true))

// The colours the owner chose for the burst in Skill Lab.
const fire = ['#ffffff','#ffe95a','#ff9a1a','#ff3b00']
const police = ['#ffffff','#bfe4ff','#4aa0ff','#1f4dff']
const rainbow = ['#ffe95a','#3dff6a','#34c8ff','#ff5af0'] // Of the Power Doors.
const twinkle = (x, color, s = 1) => `<path transform="translate(${x} ${2*s}) scale(${s})" d="M0-2Q0 0 2 0Q0 0 0 2Q0 0-2 0Q0 0 0-2Z" fill="${color}"/>`
const stop = (at, color, alpha) => `<stop offset="${at}" stop-color="${color}" stop-opacity="${alpha}"/>`
// One of the three stars in the burst, 20 across its longest ray.
const ray = (x, n, color) => `<path transform="translate(${x} 20)" d="${Array.from({length:2*n}, (_, i) => {
  const a = Math.PI*i/n, q = i % 2 ? 11 : 17+3*Math.abs(Math.sin(i*1.7))
  return (i ? 'L' : 'M')+(q*Math.cos(a)).toFixed(2)+' '+(q*Math.sin(a)).toFixed(2)
}).join('')}Z" fill="${color}"/>`

export const skillSheets = {
  // Ready above, resting below.
  'ui/skills': both(order, 16),
  'ui/skills_small': both(order.slice(0, 3), 14),
  'ui/charges': sheet(6, 3, '<circle cx="1.5" cy="1.5" r="1.25" fill="#ffe95a"/><circle cx="4.5" cy="1.5" r="1.25" fill="#3b4270"/>'),
  'map/skills': sheet(48, 12, row(order, 12, 0, false)),
  'map/star': sheet(12, 12, '<defs><linearGradient id="g" x2=".4" y2="1"><stop stop-color="#fffbd0"/><stop offset=".45" stop-color="#ffd21a"/><stop offset="1" stop-color="#f08a00"/></linearGradient></defs>'
    + `<path transform="translate(6 6.2) scale(.74)" d="${star(5, 7.3, 3.4, 0)}" fill="url(#g)" stroke="#7a3a00" stroke-linejoin="round"/>`),
  'fx/stars': sheet(8, 4, twinkle(2, '#ffffff')+twinkle(6, '#ffe95a')),
  'fx/glow': sheet(68, 36, `<defs><radialGradient id="g">${stop(0, fire[0], 1)}${stop(.35, fire[1], .87)}${stop(.7, fire[2], .53)}${stop(1, fire[3], 0)}</radialGradient></defs><ellipse cx="34" cy="18" rx="34" ry="18" fill="url(#g)"/>`),
  'fx/wall': sheet(36, 4, `<defs><linearGradient id="g">${stop(0, fire[3], 0)}${stop(.6, fire[2], .67)}${stop(.9, fire[1], 1)}${stop(1, fire[0], 1)}</linearGradient></defs><rect width="36" height="4" fill="url(#g)"/>`),
  'fx/bolt': sheet(16, 16, at(8, 8, 1, symbols.run)),
  'fx/streak': sheet(44, 2, `<defs><linearGradient id="g">${stop(0, police[3], 0)}${stop(1, police[1], 1)}</linearGradient></defs><rect width="44" height="2" fill="url(#g)"/>`),
  'fx/rush': sheet(30, 24, `<defs><radialGradient id="g">${stop(0, police[0], 1)}${stop(.35, police[1], .87)}${stop(.7, police[2], .53)}${stop(1, police[3], 0)}</radialGradient></defs><ellipse cx="15" cy="12" rx="15" ry="12" fill="url(#g)"/>`),
  'fx/dust': sheet(6, 6, '<circle cx="3" cy="3" r="2.9" fill="#e8ecff"/>'),
  'fx/clover': sheet(16, 16, at(8, 8, 1, symbols.luck)),
  'fx/charm': sheet(32, 28, `<defs><radialGradient id="g">${stop(0, rainbow[0], 1)}${stop(.35, rainbow[1], .87)}${stop(.7, rainbow[2], .53)}${stop(1, rainbow[3], 0)}</radialGradient></defs><ellipse cx="16" cy="14" rx="16" ry="14" fill="url(#g)"/>`),
  'fx/sparks': sheet(24, 6, rainbow.map((color, i) => twinkle(3+6*i, color, 1.5)).join('')),
  'fx/blast': sheet(120, 40, ray(20, 14, fire[2])+ray(60, 12, fire[1])+ray(100, 10, fire[0])),
}
