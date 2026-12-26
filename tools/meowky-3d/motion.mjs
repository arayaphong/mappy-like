// Author continuous poses on the rig. All four clips share the same bind pose.
import * as T from 'three'
import {tailRadius} from './model.mjs'
const {sin,cos,PI}=Math
const turn=2*PI

function lieDown(b,rock) {
  // The head is wider than the torso. Tilt the spine so the two lowest
  // points of the head and back both rest on Y=0 while the paws move.
  const body=b.Body
  body.position.set(-2.9,1.8886,0)
  body.rotation.set(-1.30658,-1.29,.14,'YXZ')
  b.Head.rotation.set(.30,.20,-.33)

  // The tail curve lies in the local YZ plane. Map its normal to world
  // up and offset its centre line one radius above the floor.
  const inverse=body.quaternion.clone().invert()
  const up=new T.Vector3(0,1,0).applyQuaternion(inverse)
  const base=b.Tail.position
  base.addScaledVector(up,tailRadius-body.position.y-base.dot(up))
  b.Tail.rotation.set(0,2.02,PI/2,'YXZ')
  b.Tail.quaternion.premultiply(inverse)
  b.Tip.rotation.x=.10*rock
}

function pose(b,act,t,n) {
  const walk=act===0, air=act===1, leap=act===2, down=act===3
  const phase=turn*t/8
  const stride=walk ? -cos(phase) : cos(phase), swing=walk ? -sin(phase) : sin(phase), pulse=sin(phase*2)
  const arc=sin(PI*t/n)
  const rock=sin(2*turn*t/n)
  const body=b.Body
  if(walk) {
    body.rotation.set(.085+.018*pulse,-1.39+.061*swing,-.04*stride,'YXZ')
    body.position.set(-.18,4.57+.15*swing*swing,0)
    b.Head.rotation.set(-.082-.032*pulse,.51-.048*swing,.038*stride)
    b.Curl.rotation.x=.14*swing
    b.Tail.rotation.x=.08*stride
    b.Tip.rotation.x=-.24*stride
  } else if(air) {
    body.position.y=4.98+.13*stride
    body.rotation.set(-.04,0,.03*swing)
    b.Head.rotation.set(-.056+.035*swing,0,-.045*swing)
    b.Tail.rotation.y=.18*swing
    b.Curl.rotation.x=.32*stride
    b.Mouth.scale.set(.92,1.21+.09*stride,1)
  } else if(leap) {
    body.position.set(-.2,5+.28*arc,0)
    body.rotation.set(-.03-.09*arc,-1.58,.03,'YXZ')
    b.Head.rotation.set(.025,.67,.04)
    b.Tail.rotation.x=-.24-.09*arc
    b.Curl.rotation.x=-.17+.18*arc
    b.Tip.rotation.x=.20*arc
  } else if(down) {
    lieDown(b,rock)
  }
  if(!air) b.Mouth.scale.set(.76,.13,.4)
  for(const s of [-1,1]){
    const arm=b['Arm'+s],hand=b['Hand'+s],leg=b['Leg'+s],foot=b['Foot'+s]
    const eye=b['Eye'+s],gaze=b['Gaze'+s],ear=b['Ear'+s]
    if(walk) {
      leg.rotation.x=-s*.88*stride
      leg.position.y+=Math.max(0,-s*swing)*.48
      foot.rotation.set(-leg.rotation.x*.61+.09,0,s*.025)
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
      leg.rotation.set(-.94+s*.16+.12*rock,0,s*.19)
      foot.rotation.x=-.42
      arm.rotation.set(-1.32+s*.10,0,s*.21)
      hand.rotation.x=.59+.10*rock
      ear.rotation.z=s*.12
    }
    if(air || down) {
      eye.scale.y=1.08
      gaze.scale.set(.96,.97,1)
      gaze.position.x+=.08
      gaze.position.y+=down ? .12 : .015
    } else {
      gaze.position.x-=.036
      eye.scale.y=.93
    }
  }
}

export function clips(mesh,sequences,stepMs) {
  const joints=mesh.skeleton.bones
  const bones=Object.fromEntries(joints.map(j=>[j.name,j]))
  const properties=['position','quaternion','scale']
  const rest=joints.map(j=>properties.map(k=>j[k].clone()))
  const reset=()=>joints.forEach((j,i)=>properties.forEach((k,p)=>j[k].copy(rest[i][p])))
  const sec=t=>t*stepMs/1000
  return sequences.map((sequence,id)=>{
    const n=sequence.length
    const samples=id===3?32:2*n
    const keys=[],values=joints.map(()=>properties.map(()=>[]))
    for(let i=0;i<=samples;i++){
      const t=n*i/samples
      reset()
      pose(bones,id,t,n)
      keys.push(sec(t))
      joints.forEach((j,a)=>properties.forEach((k,p)=>values[a][p].push(...j[k])))
    }
    reset()
    const tracks=[]
    joints.forEach((j,a)=>properties.forEach((k,p)=>{
      const v=values[a][p],base=rest[a][p].toArray()
      if(v.every((x,i)=>Math.abs(x-base[i%base.length])<1e-7)) return
      const Type=k==='quaternion'?T.QuaternionKeyframeTrack:T.VectorKeyframeTrack
      const constant=v.every((x,i)=>Math.abs(x-v[i%base.length])<1e-7)
      tracks.push(new Type(j.name+'.'+k,constant?[0]:keys,constant?v.slice(0,base.length):v))
    }))
    // Visibility has no standard glTF channel. Key the root scale as STEP
    // at the same boundaries as the transparent sprite in the recovery.
    if(id===3) {
      const times=[],scales=[]
      sequence.forEach((cell,t)=>{
        if(t && cell===sequence[t-1]) return
        const scale=(cell===9 || cell===10) ? .00001 : 1
        times.push(sec(t))
        scales.push(scale,scale,scale)
      })
      tracks.push(new T.VectorKeyframeTrack('Body.scale',times,scales,T.InterpolateDiscrete))
    }
    return new T.AnimationClip(['MK01 Walk','MK02 Float','MK03 Leap','MK04 Knockdown'][id],sec(n),tracks)
  })
}
