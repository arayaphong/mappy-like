// Coordinates in sprite units. The eyes, cheeks and bib follow curved surfaces
// so their silhouettes hold up when the viewer turns the model.
import {sculpture,vec} from '../meowky-3d/sculpture.mjs'
import {sculptSign} from './sign.mjs'

const {PI,sin,cos,sqrt,pow,abs}=Math, turn=2*PI
const red=0xed1825, scarlet=0xfa2523, pink=0xffadbe, plum=0x281022
const white=0xfff9ff, cobalt=0x1254ec, mint=0x00bf83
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
  const front=(x,y)=>{
    const h=(y-10.19)/4.02
    return 4.03*sqrt(Math.max(0,1-h*h-(x/(5.25*(1-.14*h)))**2))
  }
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

    // A5b uses the *entire* white of each eye as a curved arch. The lower
    // edge clips the pupil, leaving the dark gaze just inside the white.
    const eye=joint('Eye'+s,head,s*2.03,11.44,3.4)
    const low=u=>10.48+.61*(1-u*u)
    const height=u=>.055+1.51*sqrt(Math.max(0,1-u*u))
    const eyePoint=(u,y,depth=0)=>{
      const x=2.03*s+1.52*u
      const v=(y-low(u))/height(u)
      const z=front(x,y)+.065+.29*sqrt(Math.max(0,(1-u*u)*sin(PI*v)))+depth
      return vec(x,y,z)
    }
    surface(36,14,(u,v)=>{
      const x=2*u-1
      return [eye,eyePoint(x,low(x)+v*height(x)),white,.86+.14*v]
    },false,false)
    const gaze=joint('Pupil'+s,eye,s*2.03-.90,11.17,3.4)
    surface(22,12,(u,v)=>{
      const x=-.62+.36*(2*u-1)
      const y=low(x)+(.018+.78*sin(u*PI)**.56)*v
      return [gaze,eyePoint(x,y,.044),0x201326]
    },false,false)
    const glint=eyePoint(-.70,low(-.70)+.49,.088)
    oval(gaze,white,glint.toArray(),[.098,.095,.065],tiny)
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

export function model(){
  const tools=sculpture()
  const {joint,oval,tube,finish}=tools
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
    const hand=joint('Hand'+s,body,6.25*s,5.66,.54)
    oval(hand,pink,[6.25*s,5.66,.54],[.88,1.04,.91],{power:.83,cols:20,rows:12})
    oval(hand,0xffbcc7,[5.63*s,5.66,1.05],[.46,.56,.50],tiny)
    const leg=joint('Leg'+s,body,2.41*s,2.58,0)
    oval(leg,red,[s*3.44,2.58,0],[1.87,1.14,1.31],{shade:.30})
    const foot=joint('Foot'+s,body,s*4.64,2.58,0)
    oval(foot,pink,[s*4.64,2.58,0],[1.34,1.46,1.01],{power:.84,cols:24,rows:14})
    oval(foot,0xe62b43,[s*4.64,2.31,.93],[.78,.73,.16],{power:.83})
    for(const i of [-1,0,1])
      oval(foot,0xe43852,[s*4.64+i*.55,3.30-.12*abs(i),.91-.016*abs(i)],[.208,.212,.119],tiny)
  }
  const base=joint('Tail',body,0,2.05,-2.12)
  const mid=joint('Curl',base,4.71,1.62,-2.47)
  const tip=joint('Tip',mid,6.70,3.49,-1.88)
  const path=[[0,2.05,-2.12],[2.87,1.58,-2.78],[4.71,1.62,-2.47],
    [6.37,2.35,-2.09],[6.70,3.49,-1.88],[6.53,4.81,-1.76],[6.70,6.14,-1.65]]
  const bind=v=>v<.5?[base,mid,2*v]:[mid,tip,Math.min(1,3.1*(v-.5))]
  const stripe=v=>v<.355 || (v>.495 && v<.62) || (v>.74 && v<.87) ? red : 0xffcf15
  tube(bind,stripe,path,v=>.555*sqrt(Math.min(1,15*v,Math.max(0,1-(Math.max(0,v-.936)/.064)**2))),72,12)
  sculptSign(tools,root)
  return finish('Goro')
}
