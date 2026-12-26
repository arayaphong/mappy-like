// Shared by the six stills and the seated M06 preview.
import {expression} from './expression.mjs'
import {vec} from '../meowky-3d/sculpture.mjs'

const mix=(a,b,f)=>a+(b-a)*f
const sides=[-1,1]
export const poses=[
  // Hands and boots in world space. Each boot has a pitch, splay and floor clearance.
  {face:0,stance:'stand',height:8,roll:0,head:[-.12,0,0],cap:0,
    hands:[[-4.93,4.52,.81],[4.93,4.52,.81]],
    boots:[[1.32,.18,0,.08,0],[1.32,.18,0,.08,0]]},
  {face:0,stance:'drop',height:7.08,roll:0,head:[-.29,0,.035],cap:.55,
    hands:[[-5.13,7.68,1.69],[5.13,7.68,1.69]],
    boots:[[2.36,2.56,-.72,.36,.35],[2.36,2.56,-.72,.36,.35]]},
  {face:1,roll:-.099,head:[-.164,.05,-.235],cap:.06,
    hands:[[-5.88,7.61,1.90],[5.87,4.27,.90]],
    boots:[[3.30,3.62,-1.94,.58,1.79],[3.18,3.38,-1.22,.57,0]]},
  {face:3,roll:.103,head:[-.18,-.05,.224],cap:.12,
    hands:[[-5.84,4.30,.92],[5.80,7.53,1.88]],
    boots:[[3.18,3.38,-1.22,.57,0],[3.30,3.62,-1.94,.58,1.79]]},
  {face:4,roll:.025,head:[.04,-.096,.04],cap:0,
    hands:[[-5.54,3.35,.13],[5.49,3.64,.94]],
    boots:[[2.98,3.74,-1.52,.57,.55],[3.19,3.56,-1.24,.56,0]]},
  {face:5,roll:0,head:[-.04,0,.085],cap:0,
    hands:[[-5.39,0,.38],[5.39,0,.38]],
    boots:[[2.80,3.52,-1.24,.55,0],[2.80,3.52,-1.24,.55,0]]}
]

function bootTilt(p,i){
  return p.stance ? 0 : (p.boots[i][4]>1 ? .15 : .43)
}

export function seatedRig(mesh){
  const {position,skinIndex}=mesh.geometry.attributes
  // Collect the rigid vertices once, outside the per-sample floor solve.
  const groups=mesh.skeleton.bones.map(()=>[])
  for(let j=0;j<position.count;j++)groups[skinIndex.getX(j)].push(j)
  const v=vec()
  function bottom(bone){
    mesh.updateMatrixWorld(true)
    const index=mesh.skeleton.bones.indexOf(bone)
    let y=Infinity
    for(const i of groups[index]){
      y=Math.min(y,mesh.applyBoneTransform(i,v.fromBufferAttribute(position,i)).y)
    }
    return y
  }
  function apply(b,p){
    const body=b.Body
    b.Baton.scale.setScalar(.00001)
    b.Coat.rotation.z=p.roll
    const seated=8-bottom(b.Coat)
    body.position.y=p.height ?? seated
    if(p.landing!==undefined)body.position.y=mix(poses[1].height,seated,p.landing)
    const relax=p.relax ?? (p.face===5 ? 1 : 0)
    const world=(x,y,z)=>vec(x,y-body.position.y,z)
    function limb(part,axis,span,start,tip){
      part.position.copy(start)
      const direction=tip.clone().sub(start)
      part.scale.set(1,1,1)
      part.scale[axis.x?'x':'y']=direction.length()/span
      part.quaternion.setFromUnitVectors(axis,direction.normalize())
    }
    function onCoat(x,y,z){
      return vec(x,y-5.06,z).applyQuaternion(b.Coat.quaternion).add(b.Coat.position)
    }
    b.Head.position.copy(onCoat(0,7.52,0))
    b.Head.rotation.set(...p.head)
    b.Head.position.x+=p.offsetX ?? 0
    b.Cap.position.y+=p.cap
    expression(b,p.face,p.gasp ?? 1)
    if(p.face===5){
      b.Tongue.scale.set(1.27,1.11,1)
      b.Tongue.position.x-=.08
      b.Tongue.rotation.z=.24
      b.Mouth.scale.set(1.12,.95,1.33)
    }
    for(const [i,s] of sides.entries()){
      b['Ear'+s].rotation.z=s*mix(.035,-.12,relax)
      const hand=b['Hand'+s],boot=b['Boot'+s]
      hand.position.copy(world(...p.hands[i]))
      hand.rotation.set(.04,s*.12,s*mix(.12,-1.04,relax))
      if(relax){
        const palm=hand.position.y+body.position.y-bottom(hand)
        hand.position.y+=palm*relax
      }
      limb(b['Arm'+s],vec(s,0,0),2.91,onCoat(s*2.31,6.01,0),hand.position)
      const [x,z,pitch,yaw,clearance]=p.boots[i]
      boot.position.copy(world(x*s,0,z))
      const tilt=p.tilt?.[i] ?? bootTilt(p,i)
      boot.rotation.set(pitch,yaw*s,-s*tilt,'ZYX')
      boot.position.y+=clearance-bottom(boot)
      const start=onCoat(s*1.36,3.05,0)
      const knee=vec(0,1.72,0).applyQuaternion(boot.quaternion).add(boot.position)
      if(p.stance==='stand'){
        limb(b['Leg'+s],vec(0,-1,0),1.94,start,boot.position)
      }else{
        if(p.stance==='drop')knee.set(s*1.96,1.05-body.position.y,1.63)
        if(p.fold!==undefined){
          // Enter the bend inside the existing fabric, then follow the cuff axis.
          const straight=start.clone().lerp(boot.position,.53)
          knee.lerp(straight,1-p.fold)
        }
        limb(b['Leg'+s],vec(0,-1,0),2.26,start,knee)
        limb(b['Shin'+s],vec(0,-1,0),2.37,knee,boot.position)
      }
    }
  }
  return {apply,bottom}
}

function ease(start,end,t){
  const u=Math.max(0,Math.min(1,(t-start)/(end-start)))
  return u*u*(3-2*u)
}

// Blend targets, not matrices. Solve the floor and the joint axes after blending.
function between(a,b,f){
  const vector=(v,w,u)=>v.map((x,i)=>mix(x,w[i],u))
  return {
    face:f<.5 ? a.face : b.face,
    roll:mix(a.roll,b.roll,f),head:vector(a.head,b.head,f),cap:mix(a.cap,b.cap,f),
    hands:a.hands.map((v,i)=>vector(v,b.hands[i],f)),
    boots:a.boots.map((v,i)=>vector(v,b.boots[i],f)),
    tilt:a.boots.map((_,i)=>mix(bootTilt(a,i),bootTilt(b,i),f))
  }
}

const [stand,drop,left,right,tired,rest]=poses
const start=46, interval=6, last=start+19*interval
const impact=between(left,right,.5)
impact.boots=impact.boots.map(([x,z])=>[x,z,-1.22,.57,0])
impact.head=[.02,0,0]
impact.cap=-.09

function targets(t){
  if(t<=25){
    const jolt=Math.sin(t*.92)*Math.max(0,1-t/19)
    return {...stand,head:[-.12,.035*jolt,.021*jolt],cap:.23*Math.sin(Math.min(1,t/12)*Math.PI)}
  }
  if(t<34){
    const f=ease(25,34,t)
    const p=between(stand,drop,f)
    p.height=mix(stand.height,drop.height,f)
    p.fold=f
    return p
  }
  if(t<41){
    const p=between(drop,impact,ease(34,41,t))
    p.landing=((t-34)/7)**2
    return p
  }
  if(t<start)return between(impact,left,ease(41,start,t))
  if(t<=last){
    // Seven slower swings of the shoulders span the twenty kick peaks.
    // End on the right pose so the last kick settles without snapping.
    const phase=Math.PI*(t-start)/interval
    const kick=Math.cos(phase)
    const rock=(1-Math.cos(7*Math.PI*(t-start)/(last-start)))*.5
    const p=between(left,right,rock)
    // Pivot and retract only the boot in flight. At the crossover both
    // soles reach the floor together without dragging the planted foot.
    for(const i of [0,1]){
      const lift=Math.max(0,i===0 ? kick : -kick)**2
      p.boots[i]=right.boots[0].map((v,k)=>mix(v,left.boots[0][k],lift))
      p.boots[i][1]-=.46*Math.sin(Math.PI*lift)
      p.tilt[i]=mix(bootTilt(right,0),bootTilt(left,0),lift)
    }
    p.cap+=.085*(1-kick*kick)
    p.gasp=.87+.13*kick*kick
    return p
  }
  if(t<176){
    const p=between(right,tired,ease(last,176,t))
    p.boots[1][4]*=1-ease(last,168,t)
    p.boots[0][4]*=ease(168,176,t)
    return p
  }
  if(t<187)return tired
  // Finish lowering both hands and feet before revealing the spirals.
  const f=ease(187,204,t)
  const p=between(tired,rest,f)
  p.face=tired.face
  p.relax=f
  return p
}

export function seatedMotion(mesh){
  const {apply}=seatedRig(mesh)
  return (b,t,{still})=>{
    const p=t>=still ? rest : targets(t*206/still)
    // The 16-unit stage is narrower than the studio stills. Lean around
    // the centre of the head at large rolls to keep both ears on screen.
    const roll=p.head[2]
    const offsetX=3.9*Math.sign(roll)*Math.max(0,Math.abs(roll)-.09)
    apply(b,{...p,offsetX})
  }
}
