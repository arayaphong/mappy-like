// Lettering is drawn here, independent of typefaces and of the 3D sign.
// Local coordinates span approximately 176 x 40, before the glow.
const arcade = [
  'M1 39 L8 3 Q9 0 11 3 L22 19 L34 2 Q35 0 36 3 L43 39 H30 L28 23 L22 33 L15 23 L13 39 Z',
  'M39 39 L60 1 Q61 -1 62 1 L81 39 H67 L65 34 H51 L48 39 Z M55 26 H64 L60 16 Z',
  'M79 39 V4 Q87 2 95 3 C115 3 118 29 95 30 H91 V39 Z M91 12 V21 C103 22 103 11 91 12 Z',
  'M109 39 V4 Q118 2 126 3 C146 3 148 29 125 30 H121 V39 Z M121 12 V21 C133 22 133 11 121 12 Z',
  'M135 4 L149 3 L155 15 L165 3 H176 L160 25 L151 40 L137 40 L149 23 Z'
]
const gum = [
  'M1 32 Q1 24 4 9 C6 -1 16 -1 20 8 L23 16 L27 8 C32 -2 41 1 42 12 L44 30 C45 42 31 43 31 32 L30 25 C28 35 20 36 16 26 L15 24 L15 32 C15 44 1 43 1 32Z',
  'M42 28 L50 9 C56 -4 67 -1 70 10 L78 31 C81 42 67 44 65 35 L54 35 C51 45 37 40 42 28Z M56 25 L64 25 Q61 6 56 25Z',
  'M76 32 V10 Q76 3 84 2 C99 -1 110 5 110 16 C110 27 101 31 90 30 L90 33 C90 44 76 44 76 32Z M90 12 V21 Q97 21 97 16 Q97 11 90 12Z',
  'M107 31 L108 10 Q109 2 116 2 C132 0 142 6 141 17 Q140 31 121 30 C122 44 106 44 107 31Z M122 12 L121 21 Q129 21 128 16 Q128 11 122 12Z',
  'M139 14 C134 5 146 -3 151 6 L157 16 L164 6 C171 -3 181 6 175 15 L163 30 L162 35 C161 45 146 43 148 32 L149 28Z'
]
const bubbleTilt=['rotate(-7 22 23) translate(0 1)','rotate(-3 60 22) translate(0 -1)',
                  'rotate(-7 91 22) translate(0 -3)','rotate(3 122 22) translate(0 -3)','rotate(7 157 22)']
const comic = [
  'M0 36 L2 2 L19 14 L31 -2 L43 31 L29 34 L25 18 L20 26 L13 21 L15 35Z',
  'M35 32 L48 -2 L62 -4 L80 28 L65 30 L62 24 L51 26 L50 32Z M52 18 L59 17 L55 9Z',
  'M77 30 L68 -4 Q87 -10 98 -5 C110 2 106 16 89 18 L91 28Z M83 3 L86 11 Q94 10 93 5 Q92 1 83 3Z',
  'M104 29 L102 -6 Q121 -8 130 -1 C140 8 132 22 118 21 L118 30Z M116 3 L116 13 Q124 14 124 9 Q124 4 116 3Z',
  'M130 -4 L148 -2 L152 11 L165 1 L178 6 L157 23 L153 36 L137 33 L144 19Z'
]
// Rounded centre lines for bent glass. Spaces at the joints expose the tube ends.
const glass = [
  'M1 33 Q2 23 7 7 Q8 3 11 8 L18 24 L30 6 Q32 3 33 7 L33 33',
  'M41 33 Q46 21 55 5 Q57 1 59 7 L68 33 M47 24 L61 24',
  'M77 32 L79 4 Q101 -1 101 12 Q101 22 84 21',
  'M111 33 L113 4 Q135 0 135 13 Q134 23 118 21',
  'M142 5 Q145 14 153 21 M169 6 L157 21 L152 33'
]
const paints = {
  a:[['#ff284d','#ff8983','#fa0644','#bb003c'],['#ffce0a','#ffffa8','#ffee24','#ff9e00'],
     ['#ffde00','#ffffa8','#ffe300','#ffa600'],['#00ffc1','#a0fff0','#00efa3','#00af80'],['#2086ff','#9ffbff','#1ac4ff','#1867ff']],
  b:[['#ff278c','#ff9de3','#ff3793','#ed006e'],['#ff6e14','#ffce86','#ff8f1c','#ff4a14'],
     ['#ffdd05','#fffbb1','#ffe91f','#ffa200'],['#00efaa','#abffe6','#1dffaf','#05cbaa'],['#00bfff','#b8ffff','#41d9ff','#4970ff']],
  c:['#ff207b','#ff9825','#ffe408','#00ffc9','#428aff'],
  d:Array.from({length:5},()=>['#ff6016','#fffed3','#ffe316','#ff7223'])
}
const stars=(x,y,r,color='#ffffcd')=>`<g transform="translate(${x} ${y}) scale(${r})" fill="${color}"><path d="M0 -1 Q.09 -.14 .8 0 Q.09 .12 0 1 Q-.09 .12 -.8 0 Q-.09 -.14 0 -1"/></g>`
const gleam=(d,w=1.4)=>`<path d="${d}" stroke="#fff" opacity=".87" stroke-linecap="round" stroke-width="${w}" fill="none"/>`
const tubes=(shape,color,w,lit=true)=>[
  ...(lit?[[w*3.2,color,.58,'haze'],[w*1.55,color,.94,'shine']]:[]),
  [w,color,1],[w*.44,'#fff',.91]
].map(([width,ink,opacity,filter])=>`<g stroke="${ink}" stroke-width="${width}" opacity="${opacity}" fill="none"${filter?` filter="url(#${filter})"`:''}>${shape}</g>`).join('')
const use=i=>`<use xlink:href="#l${i}"/>`
const refs=arcade.map((_,i)=>use(i)).join('')
const stroke=(width,color,y=0,content=refs)=>`<g transform="translate(0 ${y})" fill="${color}" stroke="${color}" stroke-width="${width}">${content}</g>`
const backing=(color,width=6)=>`<g filter="url(#haze)" opacity=".8">${stroke(width,color)}</g><g filter="url(#shine)">${stroke(width-1,color)}</g>`
const arcShine=[
 'M4 31 L9 6 L17 17 M24 19 L33 6',
 'M47 29 L60 5 L64 13',
 'M82 21 V7 Q92 4 99 7',
 'M112 21 V7 Q122 4 129 7',
 'M140 6 L147 6 L152 15 M159 14 L166 6 H170'
]
const gumShine=['M7 18 Q8 6 12 7 M30 11 Q34 3 37 9','M49 20 Q54 5 59 6','M81 14 V10 Q81 5 94 6','M113 15 L114 9 Q114 5 125 7','M144 9 Q144 5 148 8 M164 13 Q170 4 172 8']
const comicShine=['M5 23 L5 8 L17 16','M45 16 L50 1 L60 0','M74 0 Q91 -5 98 0','M107 3 L107 -2 Q121 -3 127 2','M137 0 L146 1 L148 7']
const mapLetters=(k,f)=>paints[k].map((c,i)=>f(c,i)).join('')
function body(k,lit){
  if(k==='c'){
    const neon=mapLetters(k,(c,i)=>tubes(use(i),c,4.45,lit))
    const base=mapLetters(k,(c,i)=>`<g fill="none" stroke="#291049" stroke-width="8.6">${use(i)}</g>`)
    const tail=tubes('<path d="M26 43 Q75 36 145 43"/>','#ff3198',1.85,lit)
    return `<g transform="translate(3 0) skewX(-7)">${base}${neon}${tail}</g>`
        +stars(42,1,4.2)+stars(138,28,4,'#fffcc0')+stars(171,32,3,'#6ff')
  }
  const halo=k==='a'?'#176aff':k==='b'?'#ee21ff':'#09ddff'
  const edge=k==='a'?'#3578ff':k==='b'?'#ff5bdc':'#29faff'
  const outer=k==='a'?'#93ebff':k==='b'?'#fff2fd':'#b9ffff'
  let s=lit?backing(halo,6):''
  s+=stroke(6,edge)+stroke(4.4,outer)+stroke(3.2,'#14062f')
  s+=mapLetters(k,([color],i)=>`<g fill="url(#p${i})" stroke="#15082d" stroke-width="2.7" paint-order="stroke">${use(i)}</g>`)
  if(k==='a'){
    s+=mapLetters(k,(_,i)=>gleam(arcShine[i],1.1))
    s+=stars(36,7,4.5)+stars(110,31,3.5)+stars(164,5,4)
  } else if(k==='b'){
    s+=mapLetters(k,(_,i)=>`<g transform="${bubbleTilt[i]}">${gleam(gumShine[i],2.65)}</g>`)
    s+=gleam('M5 21 l0 .1 M46 27 l.1 -.4 M78 15 l0 .3 M112 16 l.1 .3 M168 16 l.3 -.4',1.85)
    s+=stars(42,7,5.7)+stars(105,32,4.6)+stars(152,1,4)+stars(178,25,3.5,'#e5ffff')
  } else {
    const swoosh='<path d="M12 44 Q84 24 155 44 Q86 34 12 44Z"/>'
    s+=mapLetters(k,(_,i)=>gleam(comicShine[i],1.5))
    s+=`<g fill="#ff236a" stroke="#180835" stroke-width="2">${swoosh}</g>`+tubes('<path d="M14 44 Q87 24 154 44"/>','#ff2565',3,lit)
    s+=stars(30,2,5)+stars(129,-2,3.4)+stars(149,37,5)
  }
  return s
}
export function artwork(k,lit=true){
  const paths=({a:arcade,b:gum,c:glass,d:comic})[k]
  const defs=paths.map((d,i)=>`<path id="l${i}" transform="${k==='b'?bubbleTilt[i]:''}" d="${d}"/>`).join('')
  const gradients=k==='c'?'':mapLetters(k,([color,first,mid,last],i)=>`<linearGradient id="p${i}" x2="0" y2="1"><stop stop-color="${first}"/><stop offset=".43" stop-color="${mid}"/><stop offset=".74" stop-color="${color}"/><stop offset="1" stop-color="${last}"/></linearGradient>`)
  const filters=[['haze',4.9],['shine',1.75]].map(([id,blur])=>`<filter id="${id}" filterUnits="userSpaceOnUse" x="-32" y="-28" width="245" height="100" color-interpolation-filters="sRGB"><feGaussianBlur stdDeviation="${blur}"/></filter>`).join('')
  const t={a:'translate(24 16)',b:'translate(24 17)',c:'translate(26 15)',d:'translate(23 18)'}[k]
  return `<svg xmlns="http://www.w3.org/2000/svg" xmlns:xlink="http://www.w3.org/1999/xlink" width="1344" height="432" viewBox="0 0 224 72"><defs>${defs}${gradients}${filters}</defs><g transform="${t}" fill-rule="evenodd" stroke-linecap="round" stroke-linejoin="round">${body(k,lit)}</g></svg>`
}
