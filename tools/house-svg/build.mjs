// SVG001–007, SVG012–018, SVG023–030 and SVG032–033. Coordinates use the original sheet's logical units.
// Write SVGs for the gallery, or render those same shapes for the Defold atlas.
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';
import { fileURLToPath } from 'node:url';
const out = fileURLToPath(new URL('../../assets/house/', import.meta.url));
const atlas = process.argv.includes('--atlas');
const sheets = {};
if (!atlas) mkdirSync(out, { recursive: true });
const gold = '#de9751', cream = '#ffdeae';
const rect = (x,y,w,h,c) => `<rect x="${x}" y="${y}" width="${w}" height="${h}" fill="${c}"/>`;
const path = (d,c=gold) => `<path fill="${c}" d="${d}"/>`;
const group = (transform,body) => `<g transform="${transform}">${body}</g>`;
const move = (x,y,s) => group(`translate(${x} ${y})`,s);
const mirror = (x,s) => group(`translate(${x} 0) scale(-1 1)`,s);
const repeat = (n,fn) => Array.from({length:n},(_,i)=>fn(i)).join('');
function save(name,w,h,body) {
  const svg = `<svg xmlns="http://www.w3.org/2000/svg" width="${w}" height="${h}" viewBox="0 0 ${w} ${h}">
<title>${name}</title>
${body.split('><').join('>\n<')}
</svg>\n`;
  if (atlas) sheets[name] = svg;
  else writeFileSync(out + name + '.svg',svg);
}

// Beam frames: left end, stretchable span, notch, right end, power door.
const end = path('M2 2Q2 0 4 0H8V5H6L5 8H3L2 5Z',cream)
  + path('M3 2Q3 1 4 1H8V4H5L4 5H3Z');
const span = rect(0,0,8,5,cream)+rect(0,1,8,3,gold);
save('beam',40,8,end + move(8,0,span)
  + move(16,0,span+path('M2 5H6L5 8H3Z',cream)+rect(3,4,2,1,gold))
  + mirror(32,end) + move(32,0,path('M0 0H8V5L6 8H2L0 5Z',cream)
  + path('M0 1H8V4H6L5 6H3L2 4H0Z')));

// SVG003 / SVG012. A running bond repeats every eight units across
// the floor. Clip the ends, so a half brick can continue into a cap.
function masonry(width, rows, offset=0, edge='', pitch=8) {
  const mortar='#733e2b', shadow='#ad5b2d', light='#ffc481';
  const top=rows===6?2:1;
  const height=top+5*rows;
  let art=rect(0,0,width,height,mortar);
  for(let j=0;j<rows;j++){
    const y=top+5*j;
    const phase=(offset+pitch/2*(j%2))%pitch;
    for(let x=phase-pitch;x<width;x+=pitch){
      const left=Math.max(0,x), right=Math.min(x+pitch-1,width);
      if(right<=left) continue;
      const w=right-left;
      art+=rect(left,y,w,4,shadow)+rect(left,y,w,3,gold)
        +rect(left,y,w,1,light);
    }
  }
  // The pale coping marks the exact walkable surface.
  art+=rect(0,0,width,top,cream);
  if(edge.includes('L')) art+=rect(0,top,1,height-top-1,light);
  if(edge.includes('R')) art+=rect(width-1,top,1,height-top-1,shadow);
  return art;
}
const leftCap=move(2,0,masonry(6,3,6,'L'));
const rightCap=masonry(6,3,0,'R');
save('foundation',384,16,'<defs><pattern id="brick" width="8" height="16" patternUnits="userSpaceOnUse">'
  +masonry(8,3)+'</pattern></defs>'+rect(0,0,384,16,'url(#brick)'));
save('foundation_caps',16,16,leftCap+move(8,0,rightCap));
const post = h => rect(2,0,4,h,cream)+rect(3,0,2,h,gold);
const corner = path('M2 8V0H8V5H6V8Z',cream)+path('M3 8V1H8V4H5V8Z');
const wall = corner+move(0,8,post(184));
save('walls',16,208,wall+mirror(16,wall)+move(0,192,rightCap+move(8,0,leftCap)));
const bracket = path('M0 0H6V5L5 8H3L2 5H0Z',cream)+path('M0 1H4L5 2V5H3L2 4H0Z');
save('extra_tiles',64,8,bracket+mirror(16,bracket)+move(16,0,post(8))+move(24,0,post(8))
  +move(32,0,corner)+mirror(48,corner)+move(48,0,post(8))+rect(56,0,8,2,cream));

// Rounded 12×8 tiles, staggered by half a tile. Keep the trim and window
// masks above the tile layer, including on the narrower menu facades.
function tiledRoof(shape,color,width=456) {
  let seams='', shine='';
  for (let row=-1; row<5; row++) {
    const y=row*8;
    for (let x=-12+(row%2)*6; x<width; x+=12) {
      seams+='M'+x+' '+y+'v2q0 6 6 6t6 -6V'+y;
      shine+='M'+(x+2)+' '+(y+3)+'q1 3 4 3';
    }
  }
  return path(shape,color)
    +'<defs><clipPath id="tiles">'+path(shape)+'</clipPath></defs>'
    +'<g clip-path="url(#tiles)" fill="none">'
    +'<path stroke="black" stroke-opacity=".32" stroke-width="1.25" d="'+seams+'"/>'
    +'<path stroke="white" stroke-opacity=".19" stroke-width="1.2" d="'+shine+'"/></g>';
}

// The 480-unit sheets have 456 units of art and a transparent right margin.
// Cut windows out of every layer, leaving the original transparent interiors.
const towers = [24,72,120,168,288,336,384,432];
function roof(style,color) {
  let body = '', openings = '', trim = '';
  function arch(x,y,w,h,bars=true) {
    const r = w/2, spring = y+Math.min(r,10);
    const d = w===35 ? 'M210.5 40V28Q210.5 21 219 20Q220 11 228 11Q236 11 237 20Q245.5 21 245.5 28V40'
      : `M${x-r} ${y+h}V${spring}Q${x-r} ${y+3} ${x} ${y}Q${x+r} ${y+3} ${x+r} ${spring}V${y+h}`;
    openings += path(d,'black');
    trim += `<path d="${d+(bars?'Z':'')}" fill="none" stroke="${gold}" stroke-width="1.25"/>`;
    if (bars) {
      trim += rect(x-1,y,2,h,gold);
      for(let yy=y+8; yy<y+h-2; yy+=(w===15?8:6)) trim+=rect(x-r,yy,w,1,gold);
    }
  }
  function gable(x,shape,inside) {
    body+=move(x,0,path(shape)+path(inside,cream));
    arch(x,19,19,21,false);
  }
  if (style==='plain') {
    body=tiledRoof('M0 40L40 0H416L456 40Z',color);
    for(const x of [108,228,348]) gable(x,'M-20 40V16L0 0L20 16V40Z','M-18 40V17L0 2L18 17V40Z');
    for(const x of [68,148,308,388]) arch(x,20,17,19.5);
  } else if (style==='attic') {
    const wing=path('M0 40L16 8H147V3H156V40Z')+path('M1.5 40L17 9H147V4H154V40Z',cream);
    body=wing+mirror(456,wing)+tiledRoof('M144 40V24L156 0H300L312 24V40Z',color);
    gable(228,'M-20 40V24L-12 8H12L20 24V40Z','M-19 40V25L-11 9H11L19 25V40Z');
    for(const x of [24,56,88,120,336,368,400,432]) arch(x,22,15,17.5);
    for(const x of [164,188,268,292]) arch(x,20,17,19.5);
  } else if (style==='bell') {
    body=tiledRoof('M104 40L124 0H332L352 40Z',color);
    for(const x of [20,436]) gable(x,'M-20 40L0 0L20 40Z','M-18.5 40L0 3L18.5 40Z');
    for(const x of [132,228,324]) arch(x,20,17,19.5);
    for(const x of [168,192,264,288]) arch(x,13.5,15,18);
    // Each 64-unit rail ends in half posts, with 15 alternating posts between.
    const rail=rect(40,34,64,1,cream)+rect(40,35,1,5,cream)+rect(103,35,1,5,cream)
      +repeat(15,i=>rect(43+4*i,33+i%2*2,2,7-i%2*2,cream));
    body+=rail+mirror(456,rail);
  } else {
    // Carry both outlines to the baseline. Separate gables leave triangular
    // gaps where the two outer slopes meet the lower band.
    function silhouette(inset) {
      const base = inset ? 1 : 0;
      const valley = inset ? 25 : 24;
      let d = 'M'+base+' 40';
      for (const x of [...towers.slice(0,4),228,...towers.slice(4)]) {
        const tip = (x===228 ? 17 : 5) - 2*inset;
        const foot = (x===228 ? 29 : 17) - inset;
        if (x!==24) d+='L'+(x-foot)+' '+valley;
        d+='L'+(x-tip)+' 0H'+(x+tip);
        if (x!==432) d+='L'+(x+foot)+' '+valley;
      }
      return d+'L'+(456-base)+' 40Z';
    }
    body=tiledRoof("M24 0H432V25H24Z",color)+path(silhouette(0))+path(silhouette(1),cream);
    for(const x of towers) arch(x,22,15,17.5);
    arch(228,11,35,29,false);
    for (const x of [48,96,144,192,264,312,360,408]) {
      openings+=`<circle cx="${x}" cy="32.5" r="5.5" fill="black"/>`;
      trim+=`<circle cx="${x}" cy="32.5" r="5.5" fill="none" stroke="${gold}" stroke-width="1.3"/>`+rect(x-5,32,10,1,gold);
    }
  }
  return `<defs><mask id="cut" maskUnits="userSpaceOnUse" x="0" y="0" width="480" height="40">${rect(0,0,480,40,'white')}${openings}</mask></defs><g mask="url(#cut)">${body}</g>${trim}`;
}
const tips=towers.map(x=>move(x,0,path('M-5 8L0 0L5 8Z')+path('M-3 8L0 3L3 8Z',cream))).join('')
  +path('M211 8L215 0H241L245 8Z')+path('M213 8L216 1H240L243 8Z',cream);
for (const [tone,color] of Object.entries({red:'#de0000',blue:'#2168ff',green:'#00ff00'})) {
  save(tone==='red'?'roof':'roof_'+tone,480,40,roof('plain',color));
  for(const style of ['attic','bell','twin']) save('roof_'+style+'_'+tone,480,40,roof(style,color));
  save('roof_twin_'+tone+'_top',480,8,tips);
}

// SVG006–007: the two 216-unit facades share their geometry. Use real
// openings, so the underlying scene shows through both windows and the door.
function menuRoof(color) {
  const window = 'M-9 40V27Q-8 22 0 19Q8 22 9 27V40Z';
  const bars = rect(-1,19,2,21,gold)+repeat(3,i=>rect(-9,27+6*i,18,1,gold));
  const side = path(window);
  const opening = 'M-8 39V27Q-7 23 0 20.5Q7 23 8 27V39Z';
  const windows = [68,148].map(x=>move(x,0,path(opening,'black'))).join('');
  const door = 'M99 40V28A9 9 0 0 1 117 28V40Z';
  const facade = tiledRoof('M0 40L40 0H176L216 40Z',color,216)
    +path('M88 40V16L107 0H109L128 16V40Z')
    +path('M90 40V17L108 2L126 17V40Z',cream)
    +path('M98 40V28A10 10 0 0 1 118 28V40Z')
    +[68,148].map(x=>move(x,0,side)).join('');
  return '<defs><mask id="openings" maskUnits="userSpaceOnUse" x="0" y="0" width="216" height="40">'
    +rect(0,0,216,40,'white')+windows+path(door,'black')+'</mask></defs>'
    +'<g mask="url(#openings)">'+facade+'</g>'
    +[68,148].map(x=>move(x,0,bars)).join('');
}
save('credit_roof',216,40,menuRoof('#de0000'));
save('top5_roof',216,40,menuRoof('#2168ff'));

// SVG012: ten piers spaced 48 units apart. The scene clips the column
// layer at y=184 and y=224 when the final balloon pops.
function bonusStage() {
  const runs = [
    [[12,224]], [[16,48],[88,144],[216,224]], [[16,176],[216,224]],
    [[16,48],[120,224]], [[16,112],[184,224]], [[16,48],[120,144],[184,224]],
    [[16,80],[120,224]], [[16,112],[184,224]], [[16,48],[88,176],[216,224]],
    [[12,224]]
  ];
  const foot = path('M-2 -3H2L4 0H-4Z',cream)+path('M-1 -3H1L2 0H-2Z');
  const ledge = foot+path('M-4 0H8Q10 0 10 2V5L9 8H7L6 5H-4Z',cream)
    +path('M-4 1H8L9 2V5H7L6 4H-4Z')+rect(-1,0,2,5,gold);
  const lintel = rect(10,8,436,5,cream)+rect(11,9,434,3,gold)
    +repeat(8,i=>move(60+48*i,12,path('M-4 0H4L2 4H-2Z',cream)+path('M-2 0H2L1 2H-1Z')));
  // Each 20-unit plinth has six courses. Its top stays flush at y=224.
  // Two ten-unit bricks fit the narrow plinth without slivers on its edges.
  const base = '<defs><g id="plinth">'+masonry(20,6,0,'LR',10)+'</g></defs>';
  const piers = runs.map((segments,i)=>move(12+48*i,0,
    segments.map(([a,b])=>move(-4,a,post(b-a))).join('')
    +move(0,224,foot+'<use href="#plinth" x="-10"/>'))).join('');
  const ledges = [[12,104],[108,152],[252,136],[396,120]].map(([x,y])=>
    move(x,y,ledge+mirror(48,ledge))).join('');
  return base+lintel+piers+ledges;
}
save('bonus_stage',480,256,bonusStage());

if (atlas) {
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
    sheets[key] = readFileSync(new URL(file, import.meta.url));
  }
  for (const [name, svg] of Object.entries(sheets)) {
    const image = new Resvg(svg, options).render();
    sheets[name] = image.asPng().toString('base64');
  }
  // Keep local SVG IDs isolated by rendering each pickup in its own document.
  const items = ['SVG013-radio', 'SVG014-tv', 'SVG015-computer', 'SVG016-painting', 'SVG017-safe'];
  sheets['sprites/items'] = items.map(name => {
    const source = readFileSync(new URL(`items/${name}.svg`, import.meta.url));
    return new Resvg(source, options).render().asPng().toString('base64');
  });
  // This SVG is already 6x. sync-assets averages it down to the target density.
  const { artwork } = await import('../logo-neon/art.mjs');
  sheets['ui/neon'] = new Resvg(artwork('a', true)).render().asPng().toString('base64');
  process.stdout.write(JSON.stringify(sheets));
}
