// Inspect the exported skin, including interpolation between animation keys.
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {readFileSync} from 'node:fs'
import {Vector3} from 'three'
import {loadRig} from './rig.mjs'
import {tailRadius} from './model.mjs'

const defold=process.argv.includes('--defold')
const file=defold ? 'defold/generated/meowky.glb' : 'build/web-preview/meowky/meowky.glb'
const {scene,animations,mixer}=await loadRig(readFileSync(file))
const {meowky,stepMs}=JSON.parse(execFileSync('luajit',['tools/acts/sample.lua']))
const mesh=scene.getObjectByName('Meowky')
assert(mesh.isSkinnedMesh && mesh.material.name==='MeowkyFur')
const {position,skinIndex,skinWeight}=mesh.geometry.attributes
const joints=mesh.skeleton.bones
const names=Array.from({length:position.count},(_,i)=>{
  const joint=skinWeight.getX(i)>=.5 ? skinIndex.getX(i) : skinIndex.getY(i)
  return joints[joint].name
})
const body=scene.getObjectByName('Body')
const point=new Vector3(),epsilon=.001
const tail=new Set(['Tail','Curl','Tip'])
const secondsPerTick=defold ? 2/30 : stepMs/1000
assert.deepEqual(animations.map(a=>a.name),['MK01 Walk','MK02 Float','MK03 Leap','MK04 Knockdown'])
for(const [id,clip] of animations.entries()){
  const cells=meowky[id],down=id===3
  assert(clip.validate() && Math.abs(clip.duration-cells.length*secondsPerTick)<1e-6,clip.name+' timing')
  assert.equal(clip.tracks.some(t=>t.name==='Body.scale'),down && !defold,clip.name+' visibility track')
  const action=mixer.clipAction(clip).play()
  action.paused=true
  let visible=0
  for(const [tick,cell] of cells.entries()){
    action.time=(tick+.5)*secondsPerTick
    mixer.update(0)
    const hidden=body.scale.x<epsilon
    assert.equal(hidden,!defold && (cell===9 || cell===10),clip.name+' visibility at tick '+tick)
    if(hidden) continue
    visible++
    scene.updateMatrixWorld(true)
    const contact=down && new Set(['Body','Head',...tail])
    for(let i=0;i<names.length;i++){
      mesh.getVertexPosition(i,point).applyMatrix4(mesh.matrixWorld)
      assert(Math.abs(point.x)<=8+epsilon && point.y>=-epsilon && point.y<=16+epsilon,
        clip.name+' outside 16x16 at tick '+tick+' on '+names[i])
      if(!down) continue
      if(point.y<=epsilon) contact.delete(names[i])
      if(tail.has(names[i])) assert(point.y<=2*tailRadius+epsilon,'Tail lifted at tick '+tick)
    }
    if(down) assert.equal(contact.size,0,'Missing floor contact at tick '+tick+' on '+[...contact])
  }
  action.stop()
  assert(visible>0)
  console.log(clip.name,visible,'visible of',cells.length,'ticks OK')
}
