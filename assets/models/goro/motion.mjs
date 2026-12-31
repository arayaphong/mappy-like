import {vec} from '../shared/sculpture.mjs'
import {bakeClips} from '../shared/rig.mjs'
import {goroSteps} from './timing.mjs'
import {setGaze} from './model.mjs'

const {PI,sin,cos,max}=Math, turn=2*PI
const names=['G01 Sit','G02 Walk','G03 Float','G04 Leap','G05 Door hit','G06 Surprise']
export const walkCycles=3
// Beats of the six-beat step when each foot leaves the floor and lands.
// All fall on exported keys, .075 beat apart, so no key pair blurs a landing.
export const stepBeats={lead:[0,2.625],trail:[2.925,5.55]}
// Angle of the sole while a foot rests on its heel: 0 is flat on the floor,
// PI/2 faces the viewer.
export const heelTilt=.9
const plantedSize=1.15, raisedSize=1.5

// Height of a foot's pivot above its lowest vertex when the sole turns up
// from the floor by the given angle.
function heelHeight(mesh) {
  const {position,skinIndex}=mesh.geometry.attributes
  const bones=mesh.skeleton.bones, foot=mesh.getObjectByName('Foot1')
  mesh.updateMatrixWorld(true)
  const pivot=foot.getWorldPosition(vec()), index=bones.indexOf(foot)
  const outline=[]
  for(let j=0;j<position.count;j++)
    if(skinIndex.getX(j)===index) outline.push([pivot.y-position.getY(j),position.getZ(j)-pivot.z])
  return angle=>outline.reduce((h,[y,z])=>max(h,y*sin(angle)+z*cos(angle)),0)
}

// Solve in body space. The foot and mitten keep their shape as a limb
// reaches towards its target. A paw holding the sign shares its pivot.
function reach(start,end,side,x,y,z,length) {
  end.position.set(side*x,y-4.06,z)
  const delta=end.position.clone().sub(start.position)
  start.scale.x=delta.length()/length
  start.quaternion.setFromUnitVectors(vec(side,0,0),delta.normalize())
}

// The six beats are close, reach, plant, lift, draw in and settle.
// Each foot lands one stride further left in world space. In the centered
// preview the ground moves right one pixel per tick, even during a plant.
function sidestep(b,t,n,heel) {
  const stride=n/walkCycles
  const phase=(t/n*walkCycles)%1
  const beat=phase*6
  const weight=sin(turn*phase)
  const body=b.Body
  body.position.x=.27*weight
  const rise=.12+.07*weight**2
  body.position.y+=rise
  b.Head.rotation.z=-.017*weight
  b.Scarf.rotation.z=-.042*weight
  // Let the rounded tip follow the dipping paw without touching it.
  b.Tail.rotation.y=.31+.075*weight
  b.Curl.rotation.z=-.14-.14*weight
  b.Mouth.scale.set(.69,.87,1)

  let balance=0
  for(const s of [-1,1]){
    // Leave a moment with both feet planted at the open and closed stances.
    const [from,to]=s<0 ? stepBeats.lead : stepBeats.trail
    const u=Math.min(1,max(0,(beat-from)/(to-from)))
    const advance=u*u*(3-2*u)
    const lift=sin(PI*u)**2
    const reachX=1.56+s*(stride*(phase-advance)+.28-body.position.x)
    // Turn the sole to the viewer for most of the swing. The foot swells as
    // it comes up and shrinks again before the heel lands wide.
    const edge=Math.min(1,u/.22,(1-u)/.22)
    const open=edge*edge*(3-2*edge)
    const angle=heelTilt+(PI/2-heelTilt)*open
    const size=plantedSize+(raisedSize-plantedSize)*lift
    const foot=b['Foot'+s]
    const height=size*heel(angle)+lift
    reach(b['Leg'+s],foot,s,reachX,height-rise,2,2.23)
    foot.scale.setScalar(size)
    foot.rotation.z=-s*.30*lift
    foot.rotateX(PI/2-angle)
    balance+=s*lift
    b['Ear'+s].rotation.z=-.030*weight
  }

  // Both arms stay out. Lift the paw above the stepping foot and dip
  // the opposite one, returning to level whenever both feet are down.
  for(const s of [-1,1]){
    const hand=b['Hand'+s]
    const tilt=.29+.24*s*balance
    reach(b['Arm'+s],hand,s,3.35+3.04*cos(tilt),5.66+3.04*sin(tilt),1.65,2.9)
    hand.rotation.set(0,PI+s*.16,s*(tilt-1.25),'ZYX')
    hand.scale.set(.90,1.16,1)
  }
}

function pose(b,id,t,n,heel) {
  const sit=id===0, walk=id===1, air=id===2, leap=id===3, hit=id===4, sign=id===5
  const cycle=turn*t/n, beat=turn*t/8
  const stride=cos(beat), sway=sin(beat)
  const breath=sin(cycle), bounce=1-cos(cycle)
  const body=b.Body
  setGaze(b,walk)
  if (!sign) b.Sign.scale.setScalar(.00001)
  if (walk) return sidestep(b,t,n,heel)
  if (sit || sign) {
    body.position.y=3.84
    b.Head.position.y+=.095*breath
    b.Head.rotation.set(.015+.017*breath,sign?-.19:-.075+.046*breath,sign?-.11:.027*breath)
    b.Scarf.position.y+=.055*breath
    b.Curl.rotation.z=.08*breath
    b.Tip.rotation.z=-.10*breath
    if (sign) {
      b.Mouth.position.x-=.76
      b.Mouth.scale.set(1.15,1.28,1)
      b.Head.rotation.x=-.047+.033*breath
      b.Sign.rotation.z=.040*sin(2*cycle)
    }
  } else if (air) {
    body.position.y=4.24+.14*sway
    b.Head.rotation.set(-.022+.02*sway,0,.045*stride)
    b.Tail.rotation.y=1.46+.065*sway
    b.Curl.rotation.z=.15*stride
    b.Mouth.position.x-=.84
    b.Mouth.scale.set(1.08,1.11+.12*stride,1)
  } else if (leap) {
    body.position.y=4.21+.10*bounce
    b.Head.rotation.set(-.015-.02*bounce,-.12,.055*breath)
    b.Tail.rotation.y=1.12+.26*breath
    b.Curl.rotation.z=-.06*bounce
    b.Mouth.position.x-=.94
    b.Mouth.scale.set(2.62+.23*bounce,.70,1)
  } else {
    // The stunned sprite shows his back. Keep the weight on the haunches
    // and let the hands and ears quiver as the original recovery flashes.
    body.position.y=3.84
    body.rotation.y=PI
    b.Head.rotation.set(.105+.025*sin(4*cycle),.046*sin(3*cycle),.072*sin(2*cycle))
    b.Tail.position.y-=.64
    b.Tail.rotation.set(PI/2,1.74,0,'YXZ')
    b.Tail.scale.set(.69,.70,.57)
    b.Tip.rotation.z=.11*sin(3*cycle)
  }
  for (const s of [-1,1]) {
    const arm=b['Arm'+s], hand=b['Hand'+s], leg=b['Leg'+s], foot=b['Foot'+s]
    const paw=(x,y,z)=>reach(arm,hand,s,x,y,z,2.9)
    const step=(x,y,z)=>reach(leg,foot,s,x,y,z,2.23)
    const ear=b['Ear'+s]
    if (sit || sign) {
      step(2.86,2.22,2.86)
      if (sign && s<0) {
        paw(6.90,9.22,1.73)
        hand.rotation.z=.10
      } else {
        paw(3.66,4.02+.065*breath,2.39)
        hand.rotation.z=.23*s
      }
      ear.rotation.z=s*(.026*breath+.115*max(0,sin(cycle*2))**12)
    } else if (air) {
      paw(6.55,7.46-.99*stride,.71)
      hand.rotation.z=s*.16*stride
      step(5.24+.43*stride,2.42-.21*stride,.25+s*.63*sway)
      foot.rotation.set(.22,s*.87,-s*.24)
      ear.rotation.z=s*.103*sway
    } else if (leap) {
      paw(6.50,7.69+.41*bounce,.77)
      step(s<0?5.02:4.66,2.62+.32*bounce,s<0?2.46:-2.02)
      // The rear leg extends equally far sideways and back. Face its
      // sole along that diagonal while the lead sole faces the viewer.
      foot.rotation.set(-.12*s,s<0?-.23:3*PI/4,.12*s)
      ear.rotation.x=-.12*bounce
    } else if (hit) {
      paw(6.48,7.18+.16*sin(6*cycle),.33)
      // The pads face forward with the chest, away from the viewer.
      hand.rotation.y=PI
      step(5.72,2.22,.42)
      foot.rotation.y=s*1.31
      ear.rotation.z=.11*s*sin(5*cycle)
    }
  }
}

export function clips(mesh,sequences,stepMs) {
  const ticks=goroSteps(sequences)
  const heel=heelHeight(mesh)
  // Ten keys per tick for the walk: Defold imports each one at 30 Hz.
  const samples=[48,10*ticks[1],32,42,80,40]
  return bakeClips(mesh,stepMs,names.map((name,i)=>({
    name,ticks:ticks[i],samples:samples[i],recovery:i===4?sequences[i]:null
  })),(b,id,t,n)=>pose(b,id,t,n,heel),{startPosed:true})
}
