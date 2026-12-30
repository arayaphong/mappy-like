import {sculpture,vec} from '../shared/sculpture.mjs'
import {faceA} from './face-a.mjs'

const {cos,sin,PI,sqrt,abs,pow}=Math
const pink=0xe956f4, paw=0xffdf3f, orange=0xff952f
const sides=[-1,1]
export const tailRadius=.555
// Oversized feet keep each step readable at game size.
const ankleY=1.06, pawY=1.078, pawRadiusY=1.02
export const ankleHeight=ankleY-pawY+pawRadiusY
const sq=(x,n)=>Math.sign(x)*pow(abs(x),n)

function sculptHead(tools,neck) {
  const {joint,surface}=tools
  const head=joint('Head',neck,0,7.22,0)
  // The cheeks flare at the bottom. Use the same surface for the tabby stripes.
  function skull(a,b,d=0){
    const y=sq(sin(b),.88),r=sq(cos(b),.88)*(1-.10*y)
    return vec((4.47+d)*r*sq(sin(a),.89),10.10+(3.27+d)*y,
      (3.55+d)*r*sq(cos(a),.89))
  }
  surface(48,28,(u,v)=>[head,skull(u*2*PI,(v-.5)*PI),pink,.62+.38*sin(PI*v*.74)])
  for(const s of sides) {
    for(const [angle,height] of [[1.36,.15],[1.41,-.22]]) {
      surface(24,6,(u,v)=>{
        const a=angle*s+(u-.5)*1.24
        const b=height+.041*cos(u*PI*2)+(v-.5)*.22*pow(sin(PI*u)+.003,.52)
        return [head,skull(a,b,.04),orange]
      },false,false)
    }
    // Rounded triangular ears with smaller inset panels.
    const ear=joint('Ear'+s,head,s*2.31,12,.05)
    function pinna(a,v,layer=0){
      const r=pow(sin(PI*v),.48)*(1.48-.98*v)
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
  }
  faceA(tools,head)
}

export function model() {
  const tools=sculpture()
  const {joint,oval,tube,finish}=tools
  const root=joint('Body',null,0,4.54,0)
  oval(root,pink,[0,4.67,0],[2.28,2.54,1.84],{cols:26,rows:18,power:.92,shade:.28})
  oval(root,0xff9bdd,[0,4.57,1.39],[1.39,1.86,.61],{cols:28,rows:18})
  const neck=joint('Neck',root,0,6.8,0)
  oval(neck,0x2455dc,[0,6.94,0],[2.40,.51,2.06],{power:.58,cols:32,rows:16})
  sculptHead(tools,neck)
  for(const s of sides) {
    const arm=joint('Arm'+s,root,1.86*s,5.92,0)
    const hand=joint('Hand'+s,arm,1.86*s,4.12,0)
    oval(arm,pink,[s*1.86,5.14,0],[.687,1.34,.744],{shade:.26})
    oval(hand,paw,[s*1.86,3.81,0],[.79,.81,.79],{cols:24,rows:16})
    const leg=joint('Leg'+s,root,1.14*s,3.17,0)
    const ankle=joint('Foot'+s,leg,1.14*s,ankleY,0)
    oval(leg,pink,[1.14*s,2.27,0],[.832,1.52,.86],{power:.89,shade:.23})
    oval(ankle,paw,[1.14*s,pawY,.58],[1.24,pawRadiusY,1.80],{cols:24,rows:16,power:.88})
  }

  // The striped tail bends continuously between its three joints.
  const base=joint('Tail',root,0,3.17,-1.2)
  const mid=joint('Curl',base,0,2.90,-4.05)
  const tip=joint('Tip',mid,0,4.5,-5.71)
  const path=[[0,3.17,-1.18],[0,2.83,-3.3],[0,3.03,-4.64],
    [0,4.30,-5.73],[0,5.62,-5.79],[0,6.56,-5.29]]
  const bind=v=>v<.5?[base,mid,Math.min(1,2*v)]:[mid,tip,Math.min(1,2.85*(v-.5))]
  const colour=v=>(v>.39 && v<.53) || (v>.72 && v<.86) ? orange : pink
  const radius=v=>tailRadius*Math.min(1,sqrt(Math.max(0,v*15)),
    sqrt(Math.max(0,1-(Math.max(0,v-.921)/.079)**2)))
  tube(bind,colour,path,radius,96,16)
  const mesh=finish()
  mesh.userData.design='A'
  return mesh
}
