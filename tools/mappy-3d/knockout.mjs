import {vec} from '../meowky-3d/sculpture.mjs'
import {expression} from './expression.mjs'

const {sin,max,PI}=Math
// Targets in the supine torso's space. X is across the shoulders, Y runs
// from boots to ears, and Z is height above the back. Near limbs are +X.
// Each pair lists far, then near. The last component is ankle or wrist pitch.
const poses=[
  // 01. Stiff legs and startled fists.
  {boots:[[-1.55,.52,-.82,-.11],[1.59,.46,-.84,-.09]],
   hands:[[-3.84,5.75,2.23,-.27],[3.83,5.72,2.09,-.43]]},
  // 02. Kick up with the near leg, throw up the far fist.
  {boots:[[-1.78,1.12,-.94,-.29],[1.33,.08,6.15,-1.06]],
   hands:[[-3.06,6.52,4.94,-.54],[5.43,5.46,-1.5,.22]]},
  // 03. Draw the knees and fists in.
  {boots:[[-1.63,1.18,1.19,-.24],[1.61,1.24,1.27,-.29]],
   hands:[[-3.07,5.39,2.14,-.33],[3.11,5.24,2.21,-.37]]},
  // 04. Swap the high and low boot.
  {boots:[[-1.70,2.37,5.62,-1.32],[1.53,.31,-.95,-.07]],
   hands:[[-3.70,6.88,3.04,-.38],[5.59,6.97,.75,-.31]]},
  // 05. One last weak kick.
  {boots:[[-1.71,.86,.78,-.46],[1.63,.41,-1.18,.01]],
   hands:[[-3.34,5.40,.75,-.2],[5.49,5.75,-1.64,.21]]},
  // 06. Relax onto the floor.
  {boots:[[-1.68,.37,-1.28,0],[1.75,.36,-1.28,0]],
   hands:[[-4.71,5.24,-1.68,.31],[5.50,5.91,-1.68,.35]]}
]

// Bend towards the belly in the sagittal plane. Keep each segment inside
// the leather cuff even when a boot moves above its own hip.
function foldLeg(b,s,bend){
  const thigh=b['Leg'+s], shin=b['Shin'+s], boot=b['Boot'+s]
  const axis=vec(0,-1,0)
  const delta=boot.position.clone().sub(thigh.position)
  const offset=vec(0,delta.z,-delta.y).normalize().multiplyScalar(bend)
  shin.position.copy(thigh.position).lerp(boot.position,.5).add(offset)
  for(const [a,c] of [[thigh,shin],[shin,boot]]){
    const line=c.position.clone().sub(a.position)
    a.scale.set(1,line.length()/2,1)
    a.quaternion.setFromUnitVectors(axis,line.normalize())
  }
}

function accent(body,mark,anchor,x,y,tilt,size){
  mark.quaternion.copy(body.quaternion).invert()
  mark.position.copy(vec(x,y,0).applyQuaternion(mark.quaternion)).add(anchor)
  mark.rotateZ(tilt)
  mark.scale.setScalar(max(.00001,size))
}

export function caught(b,t,{keys,still},reach){
  const i=keys.findIndex(([time])=>time>=t)
  const [end,to]=i<0 ? keys.at(-1) : keys[i]
  const [start,from]=i<1 ? [end,to] : keys[i-1]
  const u=end===start ? 0 : (t-start)/(end-start)
  const mix=u*u*(3-2*u)
  const weight=id=>(from===id?1-mix:0)+(to===id?mix:0)
  const shock=weight(0), gasp=weight(1)+weight(3), tuck=weight(2)
  const tired=weight(4), faint=weight(5)
  const tremor=shock*sin(t*.97)*max(0,1-.55*t/keys[1][0])
  const twitch=tired*sin(.48*(t-still))
  const rock=weight(1)-weight(3)
  const arch=.55*gasp+.09*tremor

  // Slightly elevated three-quarter view, with the head at screen right.
  const body=b.Body
  body.scale.setScalar(.80)
  body.position.set(-.50,7.22,0)
  body.rotation.set(.50,-1.04,0)
  body.rotateX(-PI/2)
  b.Baton.scale.setScalar(.00001)
  b.Coat.position.z+=arch
  b.Coat.rotation.set(-.095*gasp,.12*rock,0)

  // Anchor the skull instead of swinging it around the upright neck pivot.
  const head=b.Head
  head.rotation.set(-.24-.095*gasp+.13*faint,-.23-.04*tuck,
    -.48+.06*rock-.15*faint+.022*tremor)
  head.quaternion.premultiply(body.quaternion.clone().invert())
  head.position.set(-.11,2.78-.16*tuck,.86+.13*tuck)
  head.position.sub(vec(0,2.66,0).applyQuaternion(head.quaternion))
  b.Cap.rotation.z=.036*tremor+.058*rock-.085*faint
  const pose=mix<.5 ? from : to
  expression(b,pose,gasp)
  accent(body,b.Jolt,vec(),4.08,8.58,-.41,shock*(1+.07*tremor))

  for(const s of [-1,1]){
    const index=s<0?0:1
    function target(limb){
      const a=poses[from][limb][index], c=poses[to][limb][index]
      return a.map((value,k)=>value+(c[k]-value)*mix)
    }
    b['Ear'+s].rotation.z=s*(.04*tremor+.059*gasp-.052*faint)
    b['Leg'+s].position.z+=arch
    b['Arm'+s].position.z+=.5*arch
    const [x,y,z,pitch]=target('boots')
    const boot=b['Boot'+s]
    boot.position.set(x,y-8,z+.16*tremor+(s<0 ? .34*twitch : 0))
    foldLeg(b,s,.20+1.75*tuck+.40*gasp+(s<0 ? .96*tired : 0))
    if(weight(s<0 ? 3 : 1)>.5){
      accent(body,b.Flick,boot.position,-1.29,2.17,.57,2*gasp-1)
    }
    boot.rotation.set(pitch+.04*tremor,.15*s,-s*.075)
    const [hx,hy,hz,angle]=target('hands')
    const hand=reach(b,s,true,hx,hy,hz+.25*tremor)
    hand.rotation.set(angle,0,.14*s*twitch)
  }
}
