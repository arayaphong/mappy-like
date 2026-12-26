// Inspect the exported skin at the midpoint of each game tick.
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {readFileSync} from 'node:fs'
import {loadRig} from '../meowky-3d/rig.mjs'
import {vec} from '../meowky-3d/sculpture.mjs'
import {goroSteps} from './timing.mjs'

const {scene,animations,mixer}=await loadRig(readFileSync('build/web-preview/goro/goro.glb'))
const {goro,stepMs}=JSON.parse(execFileSync('luajit',['tools/acts/sample.lua']))
const ticks=goroSteps(goro)
const mesh=scene.getObjectByName('Goro')
const body=scene.getObjectByName('Body'), sign=scene.getObjectByName('Sign')
const {position,skinIndex}=mesh.geometry.attributes
const signJoint=mesh.skeleton.bones.indexOf(sign)
const point=vec(), eps=.001
assert.equal(animations.length,6)
assert(mesh.isSkinnedMesh && signJoint>=0 && sign.scale.x<eps)
for(const [i,clip] of animations.entries()){
  const code='G0'+(i+1)
  const board=code==='G06'
  assert(clip.name.startsWith(code) && clip.validate())
  assert(Math.abs(clip.duration-ticks[i]*stepMs/1000)<1e-6)
  const action=mixer.clipAction(clip).play()
  action.paused=true
  let visible=0
  for(let t=0;t<ticks[i];t++){
    action.time=(t+.5)*stepMs/1000
    mixer.update(0)
    const hidden=body.scale.x<eps
    assert.equal(hidden,code==='G05' && goro[i][t]===9,code+' blink at '+t)
    assert.equal(sign.scale.x>eps,board,code+' sign at '+t)
    if(hidden) continue
    visible++
    scene.updateMatrixWorld(true)
    let bottom=Infinity,top=-Infinity
    for(let j=0;j<position.count;j++){
      if(!board && skinIndex.getX(j)===signJoint) continue
      mesh.getVertexPosition(j,point).applyMatrix4(mesh.matrixWorld)
      assert(point.x>=(board?-16:-8)-eps && point.x<=8+eps,code+' width at '+t)
      bottom=Math.min(bottom,point.y)
      top=Math.max(top,point.y)
    }
    assert(bottom>=-eps && top<=(board?24:16)+eps,code+' height at '+t)
    assert.equal(bottom>eps,code==='G03' || code==='G04',code+' floor contact at '+t)
    if(board) assert(top>20,'Missing raised sign')
  }
  action.stop()
  console.log(clip.name,visible,'visible of',ticks[i],'ticks OK')
}
