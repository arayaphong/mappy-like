import {vec} from '../meowky-3d/sculpture.mjs'

const {sin,cos,PI,sqrt,pow}=Math, turn=2*PI
const grey=0xa9acc8, ivory=0xfff8ef, ink=0x1b1830, navy=0x122353
const gold=0xffc21b, blue=0x1856f5
const small={cols:12,rows:8}

// A continuous round ear with a padded rim and recessed pink bowl.
// Each ring gives its radius, depth and colour, from the back to the centre.
function sculptEar({joint,surface},head,s) {
  const ear=joint('Ear'+s,head,s*3.01,11.49,-.46)
  const section=[
    [0,-.92,0x777a9c],[.49,-.84,grey],[.78,-.60,grey],[.94,-.27,grey],
    [1,.16,grey],[.99,.43,grey],[.94,.72,0xc6c8dc],[.86,.84,0xc6c8dc],
    [.79,.78,grey],[.76,.68,0xc58098],[.72,.57,0xfe93b0],
    [.61,.31,0xff91ac],[.43,.16,0xf774a3],[.20,.10,0xea5a8c],[0,.09,0xe15588]
  ]
  surface(36,section.length-1,(u,v)=>{
    const [r,d,colour]=section[Math.round(v*(section.length-1))]
    const a=u*turn, x=2.53*r*cos(a), y=2.66*r*sin(a)
    const yaw=s*.23
    return [ear,vec(s*4.54+x*cos(yaw)+d*sin(yaw),12.46+y,
      -.52+d*cos(yaw)-x*sin(yaw)),colour,.92+.07*r*sin(a)]
  })
}

function policeCap({joint,oval,surface,tube},head) {
  const hat=joint('Cap',head,0,12.31,.37)
  // Rounded crown, ink band, rolled piping, and a separately curved peak.
  oval(hat,blue,[0,13.34,.29],[3.17,1.52,2.71],{power:.80,turn:[.16,0,0],cols:36,rows:20,shade:.35})
  oval(hat,navy,[0,12.68,.60],[2.89,.66,2.71],{power:.40,cols:36,rows:14})
  oval(hat,0x2676ff,[0,12.46,2.08],[2.98,.27,1.98],{power:.73,turn:[.06,0,0],cols:36,rows:14})
  oval(hat,0x142987,[0,12.30,2.10],[2.95,.14,1.94],{power:.76,turn:[.06,0,0],cols:36,rows:10})
  for(const s of [-1,1]){
    tube(hat,0xffb812,[[0,12.91,3.3],[s*1.5,12.91,2.99],[s*2.32,12.91,2.26],
      [s*2.77,12.90,1.28]],v=>.065*pow(sin(PI*v),.15),16,8)
    oval(hat,gold,[s*2.71,12.84,1.53],[.19,.19,.19],small)
  }
  oval(hat,0x183495,[0,13.35,2.96],[.95,.93,.42],{cols:24,rows:16})
  // A small embossed five-point badge is legible even in profile.
  const star=[[0,0],[.76,.10],[1,.21],[.86,.31],[0,.36]]
  surface(10,4,(u,v)=>{
    const [radius,z]=star[Math.round(v*4)]
    const r=radius*(Math.round(u*10)%2 ? .52 : .91)
    return [hat,vec(-r*sin(turn*u),13.37+r*cos(turn*u),3.22+z),
      v<.5?0xe6840a:0xffd731, .90+.1*cos(turn*u)]
  })
  oval(hat,0xffed80,[0,13.37,3.56],[.23,.23,.06],small)
}

function sculptEye({joint,oval,surface},head,s) {
  const cx=s*1.10, cy=10.61, cz=3.02
  const eye=joint('Eye'+s,head,cx,cy,cz)
  oval(eye,0xfffdff,[cx,cy,cz],[1.04,1.38,.64],{cols:28,rows:18,shade:.06})
  // Each inset follows the white, including at three-quarter angles.
  const iris=joint('Iris'+s,eye,cx,cy,cz)
  function spot(x,y,rx,ry,depth,paint){
    surface(18,14,(u,v)=>{
      const a=x-.15*s+rx*(2*u-1)*sin(PI*v)
      const b=y-.09-ry*cos(PI*v)
      const h=.64*sqrt(Math.max(0,1-(a/1.04)**2-(b/1.38)**2))
      return [iris,vec(cx+a,cy+b,cz+h+depth),paint,.83+.17*v]
    },false,true)
  }
  spot(0,0,.58,.88,.037,0x293257)
  spot(0,.05,.53,.79,.063,0x12132a)
  spot(-.16,.37,.176,.19,.09,0xffffff)
  spot(.19,-.40,.078,.089,.085,0xb4eaff)
}

export function sculptFace(tools,body,features=originalFeatures) {
  const {joint,surface}=tools
  const head=joint('Head',body,0,7.52,0)
  surface(44,28,(u,v)=>{
    const a=u*turn, y=sin(PI*(v-.5)), r=sqrt(Math.max(0,1-y*y))
    const p=vec(4.10*r*sin(a)*(1-.15*y),10.18+3.25*y,3.31*r*cos(a))
    return [head,p,grey,.72+.28*sin(PI*v*.74)]
  })
  features(tools,head,s=>sculptEar(tools,head,s))
  policeCap(tools,head)
  return head
}

function originalFeatures(tools,head,ear) {
  const {joint,oval,tube}=tools
  const mouth=joint('Mouth',head,0,8.38,3.02)
  oval(mouth,0x591934,[0,8.28,3.03],[.78,.57,.32],{cols:20,rows:14})
  oval(mouth,0xff6182,[.05,8.04,3.27],[.43,.22,.097],small)
  const teeth=joint('Teeth',head,0,8.39,3.08)
  for(const s of [-1,1]){
    ear(s)
    sculptEye(tools,head,s)
    oval(head,0xe48caa,[s*2.72,9.40,2.46],[.62,.28,.14],{turn:[0,s*.53,0]})
    oval(head,ivory,[s*.86,9.07,3.15],[1.38,.72,1.04],
      {power:.92,turn:[0,s*.2,0],cols:24,rows:14})
    oval(teeth,0xffffff,[s*.23,8.39,3.61],[.219,.32,.16],{power:.45,...small})
    for(const [height,tilt] of [[.11,.33],[-.13,-.28]]){
      tube(head,ink,[[1.64*s,9.16+height,3.72],[2.41*s,9.14+height+tilt*.48,3.51],
        [3.40*s,9.14+height+tilt,3.20]],v=>.051*pow(sin(PI*v),.32),12,6)
    }
  }
  oval(head,0xde6819,[0,9.49,4.10],[.69,.43,.48],{cols:22,rows:14,shade:.34})
  oval(head,0xffc471,[-.17,9.68,4.50],[.18,.079,.042],small)
}
