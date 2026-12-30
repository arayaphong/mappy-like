// Author continuous poses on the rig. All four clips share the same bind pose.
import * as T from 'three'
import {bakeClips} from '../shared/rig.mjs'
import {ankleHeight,tailRadius} from './model.mjs'
const {sin,cos,PI}=Math
const turn=2*PI
// Resolve the curved ankle path between keys to within .001 game pixel.
export const walkSamples=8
// One stride of both legs, in ticks. The 24-tick walk clip holds two.
export const walkStride=12

function walkFoot(body,leg,foot,side,t) {
  // Alternate six ticks of support with six ticks of swing. The camera
  // follows the cat, so the ground moves right by 7/8 pixel per tick.
  const phase=(t+(side<0 ? 0 : walkStride/2))%walkStride
  const u=Math.max(0,phase/(walkStride/2)-1)
  // Swing from the hip: flick up behind, pass low, then kick up in front.
  const wave=sin(turn*u), behind=u<.5
  const lift=.5*sin(PI*u)+(behind ? 2.1 : 2.4)*wave*wave
  const pitch=behind ? 1.35*wave**3 : -1.3*wave*wave
  const x=.875*(phase-walkStride/4-walkStride*u*u*(3-2*u))+(behind ? 1.7 : 3.0)*wave*sin(PI*u)
  const ankle=new T.Vector3(x+.08+side*.2,ankleHeight+lift,side*(1.34+(behind ? .85*wave*wave : 0)))
  const inverse=body.quaternion.clone().invert()
  ankle.sub(body.position).applyQuaternion(inverse)

  // Aim the shin from the hip and seat its ankle exactly at the target.
  // Keep the paw level through stance, independent of the torso's roll.
  const direction=ankle.clone().sub(leg.position).normalize()
  leg.quaternion.setFromUnitVectors(new T.Vector3(0,-1,0),direction)
  leg.position.copy(ankle).sub(foot.position.clone().applyQuaternion(leg.quaternion))
  foot.quaternion.setFromEuler(new T.Euler(pitch,-1.39,0,'YXZ'))
  foot.quaternion.premultiply(inverse).premultiply(leg.quaternion.clone().invert())
}

function lieDown(b,rock) {
  // The head is wider than the torso. Tilt the spine so the two lowest
  // points of the head and back both rest on Y=0 while the paws move.
  const body=b.Body
  body.position.set(-2.15,2.04727,0)
  body.rotation.set(-1.22,-1.56,.16,'YXZ')
  body.rotateOnWorldAxis(new T.Vector3(1,0,0),.44)
  const look=new T.Quaternion().setFromEuler(new T.Euler(-.58,-.45,-.665,'YXZ'))
  b.Head.quaternion.copy(body.quaternion).invert().multiply(look)

  // Seat the full-size head on the floor. Turn the tail into depth to fit
  // the same silhouette box without shortening it or scaling any joint.
  const inverse=body.quaternion.clone().invert()
  b.Head.position.add(new T.Vector3(.02,-.85314,0).applyQuaternion(inverse))
  // Map the tail's local YZ plane onto the floor, one radius above it.
  const up=new T.Vector3(0,1,0).applyQuaternion(inverse)
  const base=b.Tail.position
  base.addScaledVector(up,tailRadius-body.position.y-base.dot(up))
  b.Tail.rotation.set(0,.49,PI/2,'YXZ')
  b.Tail.quaternion.premultiply(inverse)
  b.Curl.rotation.x=-.5
  b.Tip.rotation.x=-.33+.10*rock
}

function pose(b,act,t,n) {
  const walk=act===0, air=act===1, leap=act===2, down=act===3
  const phase=turn*t/(walk ? walkStride : 8)
  const stride=walk ? -cos(phase) : cos(phase), swing=walk ? -sin(phase) : sin(phase), pulse=sin(phase*2)
  const arc=sin(PI*t/n)
  const rock=sin(2*turn*t/n)
  const body=b.Body
  if(walk) {
    body.rotation.set(.085+.018*pulse,-1.39+.061*swing,-.04*stride,'YXZ')
    body.position.set(-.18,4.57+.15*swing*swing-0.35*stride*stride,0)
    b.Head.rotation.set(-.082-.032*pulse,.63-.048*swing,.038*stride)
    b.Curl.rotation.x=.14*swing
    b.Tail.rotation.x=.08*stride
    b.Tip.rotation.x=-.24*stride
  } else if(air) {
    body.position.y=4.98+.13*stride
    body.rotation.set(-.04,0,.03*swing)
    b.Head.rotation.set(-.056+.035*swing,0,-.045*swing)
    b.Tail.rotation.y=.18*swing
    b.Curl.rotation.x=.32*stride
  } else if(leap) {
    body.position.set(-.2,5+.28*arc,0)
    body.rotation.set(-.03-.09*arc,-1.58,.03,'YXZ')
    b.Head.rotation.set(.025,.79,.04)
    b.Tail.rotation.x=-.24-.09*arc
    b.Curl.rotation.x=-.17+.18*arc
    b.Tip.rotation.x=.20*arc
  } else if(down) {
    lieDown(b,rock)
  }
  for(const s of [-1,1]){
    const arm=b['Arm'+s],hand=b['Hand'+s],leg=b['Leg'+s],foot=b['Foot'+s]
    const ear=b['Ear'+s]
    if(walk) {
      walkFoot(body,leg,foot,s,t)
      arm.rotation.set(-.08+s*1.33*stride,0,s*.34)
      hand.rotation.set(-.41+.18*s*swing,0,-s*.10)
      ear.rotation.x=-.07+.10*pulse
    } else if(air) {
      arm.rotation.set(-.27,0,s*(1.07+.54*stride))
      hand.rotation.set(-.34,0,-s*(.60+.30*stride))
      leg.rotation.set(.27*stride,0,s*(.32+.26*stride))
      foot.rotation.set(.13*stride,s*.67,-s*.21)
      ear.rotation.z=s*(.11-.10*swing)
    } else if(leap) {
      leg.rotation.set((s>0?-1.48:1.11)+.12*arc,0,s*.12)
      foot.rotation.x=s*.44
      arm.rotation.set(s>0?1.50:-1.55,0,s*.23)
      hand.rotation.x=-.28
      ear.rotation.x=-.10-.16*arc
    } else {
      // Stagger the raised paws in the side view, including the two kick extremes.
      leg.rotation.set(-1.43+s*.315+.06*rock,0,s*.23)
      leg.position.z+=.60-s*.90
      leg.position.y+=.18-s*.08
      foot.rotation.x=.67+s*.05
      arm.rotation.set(-1.70-s*.17,0,s*.14)
      hand.rotation.x=.15+.12*rock
      ear.rotation.z=s*.08
    }
  }
}

export function clips(mesh,sequences,stepMs) {
  const names=['MK01 Walk','MK02 Float','MK03 Leap','MK04 Knockdown']
  return bakeClips(mesh,stepMs,sequences.map((cells,id)=>({
    name:names[id], ticks:cells.length, samples:id===3 ? 32 : (id===0 ? walkSamples : 2)*cells.length,
    recovery:id===3 ? cells : null
  })),pose)
}
