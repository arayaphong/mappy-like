// Six individual stills, with the camera on +Z. No game clips are baked here.
import assert from 'node:assert/strict'
import {mkdirSync,writeFileSync} from 'node:fs'
import {model} from '../../../assets/models/mappy/model.mjs'
import {seatedRig,poses} from '../../../assets/models/mappy/seated.mjs'
import {proposal} from '../../../assets/models/mappy/proposals.mjs'
import {vec} from '../../../assets/models/shared/sculpture.mjs'

const out=new URL('../../../build/m06-stills/',import.meta.url)
mkdirSync(out,{recursive:true})
const sides=[-1,1]
function makeStill(p){
  const mesh=model({features:proposal('a')})
  const bones=mesh.skeleton.bones
  const b=Object.fromEntries(bones.map(j=>[j.name,j]))
  const {position,color}=mesh.geometry.attributes
  const {apply,bottom}=seatedRig(mesh)
  const v=vec()
  apply(b,p)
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
