import {vec} from '../meowky-3d/sculpture.mjs'
import {bakeClips} from '../meowky-3d/rig.mjs'
import {goroSteps} from './timing.mjs'

const {PI,sin,cos,max}=Math, turn=2*PI
const names=['G01 Sit','G02 Walk','G03 Float','G04 Leap','G05 Door hit','G06 Surprise']

// Solve in body space. The foot and mitten keep their shape as a limb
// reaches towards its target. A paw holding the sign shares its pivot.
function reach(start,end,side,x,y,z,length) {
  end.position.set(side*x,y-4.06,z)
  const delta=end.position.clone().sub(start.position)
  start.scale.x=delta.length()/length
  start.quaternion.setFromUnitVectors(vec(side,0,0),delta.normalize())
}

function pose(b,id,t,n) {
  const sit=id===0, walk=id===1, air=id===2, leap=id===3, hit=id===4, sign=id===5
  const cycle=turn*t/n, beat=turn*t/8
  const stride=cos(beat), sway=sin(beat)
  const breath=sin(cycle), bounce=1-cos(cycle)
  const body=b.Body
  if (!sign) b.Sign.scale.setScalar(.00001)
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
  } else if (walk) {
    body.position.y=4.05+.16*sway*sway
    b.Head.rotation.set(.026*sway,-.16+.085*stride,-.048*stride)
    b.Scarf.rotation.z=.06*stride
    b.Tail.rotation.y=.53+.075*sway
    b.Curl.rotation.z=.14*stride
    b.Mouth.scale.set(.69,.87,1)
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
    b.Curl.rotation.z=-.2*bounce
    b.Mouth.position.x-=.94
    b.Mouth.scale.set(2.62+.23*bounce,.70,1)
  } else {
    // The stunned sprite shows his back. Keep the weight on the haunches
    // and let the hands and ears quiver as the original recovery flashes.
    body.position.y=3.84
    body.rotation.y=PI
    b.Head.rotation.set(.105+.025*sin(4*cycle),.046*sin(3*cycle),.072*sin(2*cycle))
    b.Tail.position.y-=.89
    b.Tail.rotation.set(PI/2,1.74,0,'YXZ')
    b.Tail.scale.set(.69,.70,.78)
    b.Tip.rotation.z=.11*sin(3*cycle)
  }
  for (const s of [-1,1]) {
    const arm=b['Arm'+s], hand=b['Hand'+s], leg=b['Leg'+s], foot=b['Foot'+s]
    const paw=(x,y,z)=>reach(arm,hand,s,x,y,z,2.9)
    const step=(x,y,z)=>reach(leg,foot,s,x,y,z,2.23)
    const ear=b['Ear'+s]
    if (sit || sign) {
      step(2.69,1.68,2.71)
      if (sign && s<0) {
        paw(6.90,9.22,1.73)
        hand.rotation.z=.10
      } else {
        paw(3.51,3.53+.065*breath,2.39)
        hand.rotation.z=.23*s
      }
      ear.rotation.z=s*(.026*breath+.115*max(0,sin(cycle*2))**12)
    } else if (walk) {
      const lift=max(0,s*stride)
      step(2.53,1.09+(4.06-body.position.y)+1.02*lift,1.41+s*1.51*stride)
      foot.rotation.x=PI/2-1.06*lift
      paw(4.81+.38*sway*s,5.46-.59*s*stride,.72-s*2.44*stride)
      hand.rotation.z=s*.34
      ear.rotation.x=.082*sway
    } else if (air) {
      paw(6.55,7.46-.99*stride,.71)
      hand.rotation.z=s*.16*stride
      step(5.08+.43*stride,1.95-.21*stride,.25+s*.63*sway)
      foot.rotation.set(.22,s*.87,-s*.24)
      ear.rotation.z=s*.103*sway
    } else if (leap) {
      paw(6.50,7.69+.41*bounce,.77)
      step(s<0?4.92:4.44,2.15+.32*bounce,s<0?2.46:-2.02)
      foot.rotation.set(.12,s<0?-.23:1.19,.12*s)
      ear.rotation.x=-.12*bounce
    } else if (hit) {
      paw(6.48,7.18+.16*sin(6*cycle),.33)
      step(5.67,1.68,.42)
      foot.rotation.y=s*1.31
      ear.rotation.z=.11*s*sin(5*cycle)
    }
  }
}

export function clips(mesh,sequences,stepMs) {
  const ticks=goroSteps(sequences)
  const samples=[48,48,32,42,80,40]
  return bakeClips(mesh,stepMs,names.map((name,i)=>({
    name,ticks:ticks[i],samples:samples[i],recovery:i===4?sequences[i]:null
  })),pose,{startPosed:true})
}
