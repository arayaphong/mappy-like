// The coin icons of the three skills (style A in docs/skill-icons.svg). The origin is the middle; the radius is 7.6.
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
const svg = body => 'data:image/svg+xml;base64,' + Buffer.from(`<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="-8 -8 16 16">${body}</svg>`).toString('base64')
export const images = Object.fromEntries(Object.keys(faces).flatMap(key => {
  const body = coin(key, faces[key])
  return [[key, svg(body.replace(' GRAY', ''))], [key+'-rest', svg(body.replace('GRAY', 'filter="url(#gray)"'))], [key+'-sign', svg(symbols[key])]]
}))
