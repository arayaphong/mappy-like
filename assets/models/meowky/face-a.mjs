// Keep the same expression in the game and the lab. Bind the whole
// face to the skull so turning the head cannot separate the pupils or smile.
import {Euler} from 'three'
import {vec} from '../shared/sculpture.mjs'

const {cos,exp,PI,sin,sqrt}=Math
const ink=0x2a1131

export function faceA({oval,surface,tube},head) {
  for(const s of [-1,1]){
    const center=[1.32*s,10.82,3.25],turn=[-.13,s*.235,0]
    const tilt=new Euler(...turn),origin=vec(...center)
    oval(head,0xfffaff,center,[1.12,1.53,.52],{turn,cols:32,rows:22,shade:.08})
    surface(16,18,(u,v)=>{
      const x=-s*.15+.535*(2*u-1)*sin(PI*v)
      const y=-.16-.96*cos(PI*v)
      const z=.52*sqrt(1-(x/1.12)**2-(y/1.53)**2)+.032
      return [head,vec(x,y,z).applyEuler(tilt).add(origin),ink]
    },false,true)
  }

  // A continuous double cheek, with a shallow notch along the lower edge.
  // Bend its sides back around the face. The smile follows the same curve.
  const depth=x=>3.30-.075*x*x
  surface(64,28,(u,v)=>{
    const a=u*2*PI,b=(v-.5)*PI
    const x=2.72*cos(b)*sin(a)
    const y=8.68+1.12*sin(b)+.28*exp(-x*x/.30)*Math.max(-sin(b),0)**3
    return [head,vec(x,y,depth(x)+.98*cos(b)*cos(a)),0xffdc49,.82+.18*v]
  })
  const smile=([x,y])=>[x,y,depth(x)+.98*sqrt(1-(x/2.72)**2-((y-8.68)/1.12)**2)+.05]
  const path=[[-1.47,8.75],[-1.21,8.49],[-.82,8.37],[-.35,8.49],[0,8.78],
    [.35,8.49],[.82,8.37],[1.21,8.49],[1.47,8.75]].map(smile)
  tube(head,ink,path,v=>v===0||v===1 ? 0 : .132,40,10)
  for(const p of [path[0],path.at(-1)]) oval(head,ink,p,[.13,.13,.13],{cols:12,rows:8})
  // Rounded triangle with the broad part at the brow.
  surface(28,18,(u,v)=>{
    const r=sin(v*PI)*(.40+1.05*v)
    return [head,vec(.52*r*sin(2*PI*u),8.92+.74*v,4.13+.34*r*cos(2*PI*u)),0x923415,.61+.39*v]
  })
}
