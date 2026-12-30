// Coordinates in sprite units. The eyes, cheeks and bib follow curved surfaces
// so their silhouettes hold up when the viewer turns the model.
import {sculpture,vec} from '../shared/sculpture.mjs'
import {sculptSign} from './sign.mjs'
import {eyeA,sculptEye} from './eyes.mjs'

const {PI,sin,cos,sqrt,pow,abs}=Math, turn=2*PI
const red=0xed1825, scarlet=0xfa2523, pink=0xffadbe, plum=0x281022
const cobalt=0x1254ec, mint=0x00bf83
const tiny={cols:12,rows:8}
const cap=v=>pow(sin(PI*v),.34)
const sides=[-1,1]

function headShape(tools,body) {
  const {joint,oval,tube,surface}=tools
  const head=joint('Head',body,0,6.72,0)
  surface(48,32,(u,v)=>{
    const y=sin((v-.5)*PI), r=cos((v-.5)*PI)
    const p=vec(5.25*r*(1-.14*y)*sin(u*turn),10.19+4.02*y,4.03*r*cos(u*turn))
    return [head,p,red,.58+.42*sin(v*PI*.70)]
  })
  for(const s of sides){
    const ear=joint('Ear'+s,head,s*2.50,12.62,0)
    const pinna=(angle,v,d=0)=>{
      const r=pow(sin(v*PI),.48)*(1.60-1.26*v)
      return vec(s*(2.46+.47*v)+1.85*r*sin(angle),11.57+3.89*v,
        .32+1.64*r*cos(angle)-.1*v+d)
    }
    surface(28,18,(u,v)=>[ear,pinna(u*turn,v),scarlet,.63+.37*v])
    for(const [width,d,c] of [[1.1,.033,0xac1129],[.88,.066,0xff8d87]]) {
      surface(16,14,(u,v)=>{
        const a=(u*2-1)*width*sin(PI*v)**.56
        return [ear,pinna(a,.21+v*(.44+.18*width),d),c,.63+.37*v]
      },false,true)
    }

    // Pivots inside the skull keep inactive geometry out of view.
    const pivot=[s*eyeA.cx,11.52,0]
    const eye=joint('Eye'+s,head,...pivot)
    const pupil=sculptEye(tools,eyeA,s,eye)
    pupil(joint('Pupil'+s,eye,...pivot),false)
    if(s<0) pupil(joint('PupilWalk',eye,...pivot),true)
  }

  // A single double-lobed cheek cushion, wrapping around the red skull.
  const cheekMid=x=>8.58-.41*Math.exp(-20*x*x)
  const cheekHeight=x=>2.27+.40*sin(x*PI)**2
  const cheek=(x,y,z)=>vec(6.08*x,cheekMid(x)+cheekHeight(x)*y,
    2.23+2.38*z-1.62*x*x+.36*sin(x*PI)**2)
  surface(56,26,(u,v)=>{
    const t=PI*(v-.5), r=cos(t)
    return [head,cheek(r*sin(u*turn),sin(t),r*cos(u*turn)),pink,.70+.30*v]
  })
  const muzzle=(x,y,offset=0)=>{
    const a=x/6.08, h=(y-cheekMid(a))/cheekHeight(a)
    const z=cheek(a,h,sqrt(Math.max(0,1-a*a-h*h))).z
    return vec(x,y,z+offset)
  }
  for(const s of sides){
    surface(16,14,(u,v)=>{
      const x=s*3.92+1.08*(2*u-1)*sin(PI*v), y=8.47-.49*cos(PI*v)
      return [head,muzzle(x,y,.042),0xff8096]
    },false,true)
    for(const d of [-.4,0,.4]){
      const x=s*3.92+d
      tube(head,0xffb9bf,[muzzle(x-.083,8.32,.069).toArray(),muzzle(x+.083,8.64,.069).toArray()],
        v=>.053*cap(v),6,6)
    }
  }
  // Rounded black button nose, with a tapered underside.
  surface(28,14,(u,v)=>{
    const r=sin(v*PI)*(.64+.76*v)
    return [head,vec(.77*r*sin(turn*u),9.62+.98*v,4.10+.56*r*cos(turn*u)),0x281326]
  })
  oval(head,0x985665,[-.22,10.33,4.56],[.213,.084,.068],tiny)
  const mouth=joint('Mouth',head,.94,8.04,4.55)
  oval(mouth,plum,[.94,8.04,4.55],[.64,.73,.26],{power:.81,cols:24,rows:16})
  oval(mouth,0xfb5471,[.94,7.72,4.755],[.45,.26,.069],{cols:16,rows:10})
}

function kerchief({joint,oval,surface},body) {
  const cloth=joint('Scarf',body,0,6.26,0)
  oval(cloth,0x192fa9,[0,6.19,0],[4.14,.68,3.55],{power:.67,cols:32})
  oval(cloth,cobalt,[0,6.39,0],[4.21,.65,3.65],{power:.63,cols:32})
  for(const [r,y,c,d] of [[2.57,2.14,mint,.10],[2.04,2.90,cobalt,.19]]){
    surface(24,16,(u,v)=>{
      const x=(2*u-1)*r*(.07+.93*v**.76)
      const h=y+v*(6.29-y)
      const z=3.19*sqrt(Math.max(0,1-(x/4.35)**2-((h-4.06)/3.84)**2))
      return [cloth,vec(x,h,z+d+.81*v**4),c,.7+.30*v]
    },false,false)
  }
}

function frontPaw({joint,oval},body,s) {
  const x=6.25*s, y=5.66, z=.54
  const hand=joint('Hand'+s,body,x,y,z)
  oval(hand,pink,[x,y,z],[.88,1.04,.91],{power:.83,cols:20,rows:12})
  oval(hand,0xffbcc7,[x-.62*s,y,z+.51],[.46,.56,.50],tiny)
  // The pad side turns out for balance. The opposite side keeps the
  // curled thumb visible when resting or gripping the sign.
  oval(hand,0xe62b43,[x,y-.19,z-.86],[.47,.39,.13],{power:.87})
  for(const i of [-1,0,1])
    oval(hand,0xe43852,[x+i*.43,y+.49-.13*abs(i),z-.77+.03*abs(i)],[.173,.18,.13],tiny)
}

function tail({joint,surface},body) {
  // A single swept plume. The straight root blends into a quarter turn
  // and a hemispherical end, with no seam where the cap starts.
  const z=-2.12, y=1.91, bend=4.23, radius=1.81, width=1.49
  const base=joint('Tail',body,0,y,z)
  const mid=joint('Curl',base,bend,y,z)
  const tip=joint('Tip',mid,bend+radius,y+radius,z)
  surface(28,48,(u,v)=>{
    const t=Math.min(1,v*3), a=Math.max(0,Math.min(1,v*3-1))
    const angle=a*PI/2, capAngle=Math.max(0,v*3-2)*PI/2
    const r=width*sqrt(t*(2-t))*cos(capAngle)
    const offset=r*sin(turn*u)
    const x=bend*t+(radius+offset)*sin(angle)
    const h=y+radius-(radius+offset)*cos(angle)+width*sin(capAngle)
    const skin=t<1 ? [base,mid,t] : [mid,tip,a]
    return [skin,vec(x,h,z+r*cos(turn*u)),red,.76+.24*v]
  })
}

// Only the viewer-left pupil changes position between the two gazes.
const hidden=.00001
export function setGaze(b,walk) {
  b['Pupil-1'].scale.setScalar(walk ? hidden : 1)
  b.PupilWalk.scale.setScalar(walk ? 1 : hidden)
}

export function model({defold=false}={}){
  const tools=sculpture()
  const {joint,oval,finish}=tools
  const root=joint('Base',null,0,0,0)
  const body=joint('Body',root,0,4.06,0)
  oval(body,red,[0,4.06,0],[4.35,3.84,3.19],{cols:40,rows:26,shade:.35})
  kerchief(tools,body)
  headShape(tools,body)
  for(const s of sides) {
    // Paws are positioned independently of the limb's length. The connecting
    // sleeves stay anchored at the shoulder and hip throughout the motion.
    const arm=joint('Arm'+s,body,3.35*s,5.66,.54)
    oval(arm,red,[s*4.74,5.66,.54],[1.95,.88,.96],{shade:.26,cols:20,rows:12})
    frontPaw(tools,body,s)
    const leg=joint('Leg'+s,body,2.41*s,2.58,0)
    oval(leg,red,[s*3.44,2.58,0],[1.87,1.14,1.31],{shade:.30})
    const foot=joint('Foot'+s,body,s*4.64,2.58,0)
    // Oversized feet keep each step readable at game size. They grow away
    // from the pads, so the sole stays where the motion plants it.
    oval(foot,pink,[s*4.64,2.58,-.27],[1.74,1.92,1.28],{power:.84,cols:24,rows:14})
    oval(foot,0xe62b43,[s*4.64,2.22,.93],[1.02,.96,.16],{power:.83})
    for(const i of [-1,0,1])
      oval(foot,0xe43852,[s*4.64+i*.72,3.53-.16*abs(i),.91-.016*abs(i)],[.275,.28,.119],tiny)
  }
  tail(tools,body)
  sculptSign(tools,root,defold)
  const mesh=finish('Goro')
  mesh.getObjectByName('PupilWalk').scale.setScalar(hidden)
  return mesh
}
