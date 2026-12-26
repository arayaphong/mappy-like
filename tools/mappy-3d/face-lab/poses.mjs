// Six individual stills, with the camera on +Z. No game clips are baked here.
import assert from 'node:assert/strict'
import {mkdirSync,writeFileSync} from 'node:fs'
import {model} from '../model.mjs'
import {expression} from '../expression.mjs'
import {proposal} from './proposals.mjs'
import {vec} from '../../meowky-3d/sculpture.mjs'

const out=new URL('../../../build/m06-stills/',import.meta.url)
mkdirSync(out,{recursive:true})
const sides=[-1,1]
const poses=[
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

function makeStill(p){
  const mesh=model({features:proposal('a')})
  const bones=mesh.skeleton.bones
  const b=Object.fromEntries(bones.map(j=>[j.name,j]))
  const {position,skinIndex,color}=mesh.geometry.attributes
  const v=vec()
  function bottom(bone){
    mesh.updateMatrixWorld(true)
    const index=bones.indexOf(bone)
    let y=Infinity
    for(let i=0;i<position.count;i++){
      if(skinIndex.getX(i)===index)y=Math.min(y,mesh.applyBoneTransform(i,v.fromBufferAttribute(position,i)).y)
    }
    return y
  }
  const body=b.Body
  b.Baton.scale.setScalar(.00001)
  b.Coat.rotation.z=p.roll
  body.position.y=p.height ?? 8-bottom(b.Coat)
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
  b.Cap.position.y+=p.cap
  expression(b,p.face,1)
  if(p.face===5){
    b.Tongue.scale.set(1.27,1.11,1)
    b.Tongue.position.x-=.08
    b.Tongue.rotation.z=.24
    b.Mouth.scale.set(1.12,.95,1.33)
  }
  for(const [i,s] of sides.entries()){
    b['Ear'+s].rotation.z=s*(p.face===5 ? -.12 : .035)
    const hand=b['Hand'+s],boot=b['Boot'+s]
    hand.position.copy(world(...p.hands[i]))
    hand.rotation.set(.04,s*.12,s*(p.face===5 ? -1.04 : .12))
    if(p.face===5)hand.position.y-=bottom(hand)
    limb(b['Arm'+s],vec(s,0,0),2.91,onCoat(s*2.31,6.01,0),hand.position)
    const [x,z,pitch,yaw,clearance]=p.boots[i]
    boot.position.copy(world(x*s,0,z))
    boot.rotation.set(pitch,yaw*s,p.stance ? 0 : -s*(clearance>1 ? .15 : .43),'ZYX')
    boot.position.y+=clearance-bottom(boot)
    const start=onCoat(s*1.36,3.05,0)
    const knee=vec(0,1.72,0).applyQuaternion(boot.quaternion).add(boot.position)
    if(p.stance==='stand'){
      limb(b['Leg'+s],vec(0,-1,0),1.94,start,boot.position)
    }else{
      if(p.stance==='drop')knee.set(s*1.96,1.05-body.position.y,1.63)
      limb(b['Leg'+s],vec(0,-1,0),2.26,start,knee)
      limb(b['Shin'+s],vec(0,-1,0),2.37,knee,boot.position)
    }
  }
  mesh.updateMatrixWorld(true)
  const positions=[],colors=Array.from(color.array),indices=Array.from(mesh.geometry.index.array)
  for(let i=0;i<position.count;i++){
    mesh.applyBoneTransform(i,v.fromBufferAttribute(position,i))
    positions.push(v.x,v.y,v.z)
  }
  // The last pose is a seated hold. All five contacts must be on the floor.
  const resting=p.face===5
  if(!p.stance)assert(Math.abs(bottom(b.Coat))<1e-5)
  for(const [i,s] of sides.entries()){
    assert(Math.abs(bottom(b['Boot'+s])-(resting ? 0 : p.boots[i][4]))<1e-5)
    if(resting)assert(Math.abs(bottom(b['Hand'+s]))<1e-5)
    assert.equal(b['Spiral'+s].scale.x===1,resting)
  }
  assert(positions.every((value,i)=>Number.isFinite(value) && (i%3!==1 || value>=-1e-5)))
  return {positions,colors,indices}
}

for(const [i,p] of poses.entries()){
  writeFileSync(new URL((i+1)+'.json',out),JSON.stringify(makeStill(p)))
}
