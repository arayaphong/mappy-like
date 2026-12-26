import {Euler} from 'three'
import {sculpture,vec} from './sculpture.mjs'
import {faceA} from './face-a.mjs'

const {cos,sin,PI,sqrt,abs,pow}=Math
const lilac=0xf182ff, violet=0xbb3fde
const paw=0xffdf3f, cream=0xffea65, orange=0xff952f, plum=0x371635
const ink=0x271431, white=0xfffcff
const sides=[-1,1]
export const tailRadius=.478
export const labTailRadius=.555
const detail={cols:12,rows:8}
const cap=v=>pow(sin(PI*v),.46)
const sq=(x,n)=>Math.sign(x)*pow(abs(x),n)

function sculptHead(tools,neck,pink,lab) {
  const {joint,oval,tube,surface}=tools
  const head=joint('Head',neck,0,7.22,0)
  // The cheeks flare at the bottom. Use the same surface for the tabby stripes.
  function skull(a,b,d=0){
    const y=sq(sin(b),.88),r=sq(cos(b),.88)*(1-.10*y)
    return vec((4.47+d)*r*sq(sin(a),.89),10.10+(3.27+d)*y,
      (3.55+d)*r*sq(cos(a),.89))
  }
  surface(48,28,(u,v)=>[head,skull(u*2*PI,(v-.5)*PI),pink,.62+.38*sin(PI*v*.74)])
  for(const s of sides) {
    const stripes=lab ? [[1.36,.15],[1.41,-.22]] : [[1.50,.17],[1.61,-.18]]
    for(const [angle,height] of stripes) {
      surface(24,6,(u,v)=>{
        const a=angle*s+(u-.5)*1.24
        const b=height+.041*cos(u*PI*2)+(v-.5)*.22*pow(sin(PI*u)+.003,.52)
        return [head,skull(a,b,.04),orange]
      },false,false)
    }
    // Rounded triangular ears with smaller inset panels.
    const ear=joint('Ear'+s,head,s*2.31,12,.05)
    function pinna(a,v,layer=0){
      const r=pow(sin(PI*v),.48)*(lab ? 1.48-.98*v : 1.51-1.17*v)
      return vec(s*(2.16+.71*v)+1.65*r*sin(a),10.96+4.04*v,
        -.04+1.23*r*cos(a)-.12*v+layer)
    }
    surface(26,18,(u,v)=>[ear,pinna(u*2*PI,v),pink,.66+.34*v])
    for(const [width,depth,paint] of [[1.05,.038,0xbc347e],[.82,.071,0xff97ab]]) {
      surface(16,16,(u,v)=>{
        const a=(u*2-1)*width*pow(sin(PI*v),.52)
        return [ear,pinna(a,.21+v*(.45+.18*width),depth),paint,1-.36*v]
      },false,true)
    }
    if(lab) continue
    // The iris and reflections follow the curvature of the eye, including
    // the view from the side. Both are attached to the same eye joint.
    const eye=joint('Eye'+s,head,s*1.42,10.57,3.21)
    const turn=[-.09,s*.27,-s*.11]
    oval(eye,white,[s*1.42,10.57,3.18],[1.28,1.57,.65],
      {turn,cols:32,rows:22,shade:.10})
    const gaze=joint('Gaze'+s,eye,s*1.29,10.39,3.75)
    const tilt=new Euler(...turn)
    function disc(dx,dy,rx,ry,h,color){
      surface(14,14,(u,v)=>{
        const x=-.10-s*.175+dx+rx*(2*u-1)*sin(PI*v)
        const y=-.16+dy-ry*cos(PI*v)
        const z=.65*sqrt(Math.max(0,1-x*x-y*y))+h
        const p=vec(1.28*x,1.57*y,z).applyEuler(tilt).add(vec(s*1.42,10.57,3.18))
        return [gaze,p,color,1-.15*v]
      },false,true)
    }
    disc(0,0,.535,.64,.042,ink)
    disc(.01,-.12,.432,.48,.068,0x803957)
    disc(0,.05,.44,.48,.091,0x1e132a)
    disc(-.14,.29,.164,.144,.117,white)
    disc(.17,-.24,.067,.056,.118,white)

    // Yellow cheek pads and short curved smile, modelled on the surface.
    oval(head,cream,[s*1.07,8.99,3.08],[1.70,1.055,1.02],
      {cols:24,rows:16,power:.9,turn:[0,s*.11,0]})
    const muzzleZ=(x,y)=>3.08+1.02*sqrt(Math.max(0,1-((x-1.07)/1.7)**2-((y-8.99)/1.055)**2))-.058*(x-1.07)+.04
    const cheek=(x,y)=>[s*x,y,muzzleZ(x,y)]
    tube(head,plum,[cheek(0,9.06),cheek(.20,8.82),cheek(.67,8.65),
      cheek(1.19,8.68),cheek(1.66,8.98)],v=>.071*pow(sin(PI*v),.23),18,8)
    for (const [x,y] of [[1.71,9.36],[2.08,9.2],[1.98,9.58]])
      oval(head,0xdf8228,cheek(x,y),[.077,.08,.049],{cols:8,rows:6})
    for(const [a,b] of [[.32,.29],[-.10,-.48]]) {
      tube(head,plum,[[s*2.34,9.15+a,3.39],[s*3.12,9.16+a+b*.46,3.02],
        [s*4.04,9.12+a+b,2.62]],v=>.057*cap(v),10,6)
    }
  }
  if(lab) return faceA(tools,head)
  const mouth=joint('Mouth',head,0,8.34,3.44)
  oval(mouth,0x481c39,[0,8.38,3.42],[.61,.66,.31],{cols:20,rows:14})
  oval(mouth,0xff7092,[0,8.08,3.63],[.37,.22,.091],detail)
  // Taper the lower edge of the nose, leaving a rounded triangular button.
  surface(24,14,(u,v)=>{
    const r=sin(v*PI)*(.66+.69*v)
    return [head,vec(.55*r*sin(2*PI*u),9.02+.83*v,4.046+.39*r*cos(2*PI*u)),
      0xed5b26,.55+.45*v]
  })
  oval(head,0xffc889,[-.16,9.59,4.38],[.157,.069,.049],detail)
}

export function model({defold=false}={}) {
  const lab=!defold
  const pink=lab ? 0xe956f4 : 0xe16bff
  const tools=sculpture()
  const {joint,oval,tube,finish}=tools
  const root=joint('Body',null,0,4.54,0)
  oval(root,pink,[0,4.67,0],[2.28,2.54,1.84],{cols:26,rows:18,power:.92,shade:.28})
  if(lab) oval(root,0xff9bdd,[0,4.57,1.39],[1.39,1.86,.61],{cols:28,rows:18})
  else oval(root,0xfeabec,[0,4.72,1.39],[1.36,1.77,.535],{cols:18,rows:14})
  const neck=joint('Neck',root,0,6.8,0)
  if(lab) {
    oval(neck,0x2455dc,[0,6.94,0],[2.40,.51,2.06],{power:.58,cols:32,rows:16})
  } else {
    oval(neck,0x2142be,[0,6.88,0],[2.54,.585,2.13],{cols:28,power:.56})
    oval(neck,0x3284ff,[0,7,0],[2.61,.525,2.18],{cols:28,power:.52})
    oval(neck,0x87d3ff,[0,7.23,0],[2.606,.118,2.20],{cols:28})
  }
  sculptHead(tools,neck,pink,lab)
  for(const s of sides) {
    const arm=joint('Arm'+s,root,1.86*s,5.92,0)
    const hand=joint('Hand'+s,arm,1.86*s,4.12,0)
    oval(arm,pink,[s*1.86,5.14,0],[.687,1.34,.744],{shade:.26})
    if(lab) {
      oval(hand,paw,[s*1.86,3.81,0],[.79,.81,.79],{cols:24,rows:16})
    } else {
      oval(hand,paw,[s*1.86,3.81,0],[.73,.87,.78],{power:.90})
      oval(hand,cream,[s*1.63,3.97,.56],[.406,.49,.45],detail)
    }
    const leg=joint('Leg'+s,root,1.14*s,3.17,0)
    const ankle=joint('Foot'+s,leg,1.14*s,1.06,0)
    oval(leg,pink,[1.14*s,2.27,0],[.832,1.52,.86],{power:.89,shade:.23})
    if(lab) {
      oval(ankle,paw,[1.14*s,.825,.43],[.94,.767,1.37],{cols:24,rows:16,power:.88})
      continue
    }
    oval(ankle,paw,[1.14*s,.825,.43],[.94,.767,1.37],{power:.79,cols:20,rows:12})
    oval(ankle,orange,[1.14*s,.075,.38],[.46,.069,.50],detail)
    for(const i of [-1,0,1])
      oval(ankle,orange,[1.14*s+.36*i,.163+.034*abs(i),1.11-.083*abs(i)],[.14,.07,.18],detail)
  }

  // The striped tail bends continuously between its three joints.
  const base=joint('Tail',root,0,3.17,-1.2)
  const mid=joint('Curl',base,0,2.90,-4.05)
  const tip=joint('Tip',mid,0,4.5,-5.71)
  const path=[[0,3.17,-1.18],[0,2.83,-3.3],[0,3.03,-4.64],
    [0,4.30,-5.73],[0,5.62,-5.79],[0,6.56,-5.29]]
  const bind=v=>v<.5?[base,mid,Math.min(1,2*v)]:[mid,tip,Math.min(1,2.85*(v-.5))]
  const colour=lab
    ? v=>(v>.39 && v<.53) || (v>.72 && v<.86) ? orange : pink
    : v=>v<.08?violet:v<.14?pink:v<.28?paw:v<.47?pink:v<.61?orange:v<.79?lilac:v<.9?orange:pink
  const radius=lab ? labTailRadius : tailRadius
  tube(bind,colour,path,v=>radius*Math.min(1,sqrt(Math.max(0,v*15)),sqrt(Math.max(0,1-(Math.max(0,v-.921)/.079)**2))),lab?96:56,lab?16:12)
  const mesh=finish()
  if(lab) mesh.userData.design='A'
  return mesh
}
