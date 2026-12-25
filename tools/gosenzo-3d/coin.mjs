// One indexed mesh. Both faces share the same enamel artwork, with a real
// raised bezel around the face. Coordinates are in coin radii, +Z faces us.
import {createRequire} from 'node:module'
import {readFileSync} from 'node:fs'
const {Resvg} = createRequire(new URL('../house-svg/package.json',import.meta.url))('@resvg/resvg-js')
const face = readFileSync(new URL('../msvg/faces/A5b.svg',import.meta.url),'utf8')
const count=192, tau=2*Math.PI, px=480, size=1024
const svg=(body)=>'<svg xmlns="http://www.w3.org/2000/svg" width="1024" height="1024">'+body+'</svg>'
const emblem='<g transform="translate(512 512) scale(3.06) translate(-120 -100)">'+
  face.replace(/^<svg[^>]*>/,'').replace('</svg>','')+'</g>'
const mask=new Resvg(svg(emblem)).render().pixels
const around=fn=>Array.from({length:count},(_,i)=>fn(tau*i/count,i))

// Trace the emblem from its centre so the enamel surface and gold lip meet.
const radii=around(a=>{
  for(let r=390;r>0;r--){
    const x=Math.floor(512+Math.cos(a)*r), y=Math.floor(512-Math.sin(a)*r)
    if(mask[4*(x+y*size)+3]>127) return r/px
  }
  throw Error('Incomplete face outline')
})
const repeat=(n,fn)=>Array.from({length:n},(_,i)=>fn(i*360/n,i)).join('')
const surface=svg(`
<defs>
 <radialGradient id="jade" cx=".4" cy=".25" r=".78">
  <stop stop-color="#30ee9a"/><stop offset=".44" stop-color="#00c776"/>
  <stop offset=".81" stop-color="#00995d"/><stop offset="1" stop-color="#006746"/>
 </radialGradient>
 <linearGradient id="foil" x2="0" y2="1">
  <stop stop-color="#fff3ab"/><stop offset=".55" stop-color="#ffd378"/><stop offset="1" stop-color="#d28031"/>
 </linearGradient>
</defs>
<rect width="1024" height="1024" fill="#005337"/>
<g transform="translate(512 512)">
 <circle r="440" fill="url(#jade)"/>
 ${repeat(48,a=>`<path transform="rotate(${a})" fill="#d0ffe4" opacity=".081" d="M0 0L-14 -397H14Z"/>`)}
 <circle r="398" fill="none" stroke="#00462d" stroke-width="9"/>
 <circle r="390" fill="none" stroke="#76ffc5" stroke-opacity=".53" stroke-width="3"/>
 <circle r="435" fill="none" stroke="#005b39" stroke-width="43"/>
 ${repeat(64,(a,i)=>`<g transform="rotate(${a}) translate(0 -430)" fill="url(#foil)">${i%8?
  '<circle r="5.1"/>':'<path d="M0 -11L8 0L0 11L-8 0Z"/>'}</g>`)}
 ${[[0,-324,36],[-272,-179,25],[272,-179,25],[0,337,25],[-62,333,11],[62,333,11]].map(([x,y,r])=>
  `<path transform="translate(${x} ${y}) scale(${r})" d="M0 -1Q.12 -.15 .81 0Q.12 .15 0 1Q-.12 .15 -.81 0Q-.12 -.15 0 -1" fill="url(#foil)"/>`).join('')}
</g>
${emblem}
<rect width="64" height="64" fill="#ffbf55"/>
<rect y="64" width="64" height="64" fill="#98501c"/>
`)
const texture=new Resvg(surface).render().asPng()
const positions=[],uv=[],indices=[],normals=[]
const gold=[.03,.03], antique=[.03,.095]
function point(x,y,z,mat,side) {
  const id=positions.length/3
  positions.push(side*x,y,side*z)
  uv.push(...(mat||[.5+x*px/size,.5-y*px/size]))
  normals.push(0,0,0)
  return id
}
function triangle(i,j,k){
  indices.push(i,j,k)
  const vec=v=>[0,1,2].map(d=>positions[3*v+d]-positions[3*i+d])
  const [x,y,z]=vec(j),[X,Y,Z]=vec(k)
  const n=[y*Z-z*Y,z*X-x*Z,x*Y-y*X], length=Math.hypot(...n)
  if(length<1e-10) throw Error('Empty triangle')
  for(const v of [i,j,k]) for(let d=0;d<3;d++) normals[v*3+d]+=n[d]/length
}
// Each separate band has independent normals at the hard edges of the die.
function band(side,mat,...profile){
  let last
  for(const [radius,z] of profile) {
    const ring=radius===0 ? [point(0,0,z,mat,side)] : around((a,i)=>{
      const r=typeof radius==='function'?radius(radii[i],i):radius
      return point(Math.cos(a)*r,Math.sin(a)*r,z,mat,side)
    })
    if(last) for(let i=0;i<count;i++){
      const j=(i+1)%count
      if(last.length===1) triangle(last[0],ring[i],ring[j])
      else {
        triangle(last[i],ring[i],ring[j])
        triangle(last[i],ring[j],last[j])
      }
    }
    last=ring
  }
}
for(const side of [1,-1]){
  band(side,null,[0,.125],[r=>r*.55,.122],[r=>r-.019,.115],[r=>r-.005,.107])
  band(side,gold,[r=>r-.005,.107],[r=>r+.003,.116],[r=>r+.012,.117],[r=>r+.024,.105])
  band(side,antique,[r=>r+.024,.105],[r=>r+.029,.076])
  band(side,null,[r=>r+.029,.076],[r=>r+.051,.081],[.832,.077])
  band(side,gold,[.832,.077],[.841,.095],[.853,.098],[.866,.081])
  band(side,null,[.866,.081],[.93,.081])
  band(side,antique,[.93,.081],[.939,.108])
  band(side,gold,[.939,.108],[.954,.123],[.976,.123],[.998,.100],[1,.082])
  band(side,antique,[1,.082],[.992,.073])
}
// Raised, straight reeds along the cylindrical edge. No pre-rendered angles.
const flutes=(_,i)=>i%2===0?1:.975
band(1,gold,[.992,.073],[flutes,.063],[flutes,-.063],[.992,-.073])
for(let i=0;i<normals.length;i+=3){
  const k=Math.hypot(normals[i],normals[i+1],normals[i+2])
  for(let d=0;d<3;d++) normals[i+d]/=k
}
export {positions,uv,indices,normals,texture}
