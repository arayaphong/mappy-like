// Inspect the exported skin, including interpolation between animation keys.
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {readFileSync} from 'node:fs'
import {Vector3} from 'three'
import {loadRig} from '../../assets/models/shared/rig.mjs'
import {tailRadius} from '../../assets/models/meowky/model.mjs'
import {walkSamples,walkStride} from '../../assets/models/meowky/motion.mjs'

const defold=process.argv.includes('--defold')
const file=defold ? 'defold/generated/meowky.glb' : 'build/web-preview/meowky/meowky.glb'
const {scene,animations,mixer}=await loadRig(readFileSync(file))
const {meowky,stepMs}=JSON.parse(execFileSync('luajit',['tools/acts/sample.lua']))
const mesh=scene.getObjectByName('Meowky')
assert(mesh.isSkinnedMesh && mesh.material.name==='MeowkyFur')
const {position,skinIndex,skinWeight}=mesh.geometry.attributes
const joints=mesh.skeleton.bones
for(const joint of joints) assert.deepEqual(joint.scale.toArray(),[1,1,1],joint.name+' bind scale')
assert.equal(mesh.userData.design,'A','Wrong Meowky model for target')
for(const name of ['Eye-1','Eye1','Gaze-1','Gaze1','Mouth']){
  assert.equal(joints.some(j=>j.name===name),false,'Unexpected face rig for '+name)
}
const names=Array.from({length:position.count},(_,i)=>{
  const joint=skinWeight.getX(i)>=.5 ? skinIndex.getX(i) : skinIndex.getY(i)
  return joints[joint].name
})
const body=scene.getObjectByName('Body')
const point=new Vector3(),epsilon=.001
const tail=new Set(['Tail','Curl','Tip'])
const tailHeight=2*tailRadius

// Inspect both soles on the imported keys and halfway between them. A
// planted foot stays fixed on the moving floor while the other lifts.
function checkWalk(action,ticks,secondsPerTick) {
  const feet=[-1,1].map(side=>{
    const name='Foot'+side
    const vertices=names.flatMap((joint,i)=>joint===name ? [i] : [])
    return {joint:scene.getObjectByName(name),vertices,offset:side<0 ? 0 : walkStride/2}
  })
  for(let i=0;i<ticks*walkSamples*2;i++){
    const t=i/(walkSamples*2)
    action.time=t*secondsPerTick
    mixer.update(0)
    scene.updateMatrixWorld(true)
    for(const foot of feet){
      const at=foot.joint.name+' at '+t
      let bottom=Infinity
      for(const j of foot.vertices){
        mesh.getVertexPosition(j,point).applyMatrix4(mesh.matrixWorld)
        bottom=Math.min(bottom,point.y)
      }
      const phase=(t+foot.offset)%walkStride
      if(phase<=walkStride/2){
        assert(Math.abs(bottom)<epsilon,'MK01 missing floor contact on '+at)
        const planted=foot.joint.getWorldPosition(point).x-.875*t
        if(foot.planted!==undefined) assert(Math.abs(foot.planted-planted)<epsilon,'MK01 sliding '+at)
        foot.planted=planted
      }else{
        assert(bottom>epsilon,'MK01 missing lift on '+at)
        foot.planted=undefined
      }
    }
  }
}

assert.deepEqual(animations.map(a=>a.name),['MK01 Walk','MK02 Float','MK03 Leap','MK04 Knockdown'])
for(const [id,clip] of animations.entries()){
  const cells=meowky[id],down=id===3
  const secondsPerTick=defold ? (id===0 ? walkSamples : 2)/30 : stepMs/1000
  assert(clip.validate() && Math.abs(clip.duration-cells.length*secondsPerTick)<1e-6,clip.name+' timing')
  // Only the lab's discrete blink may hide the entire model. The visible
  // character must keep its bind scale all the way through the impact.
  assert.deepEqual(clip.tracks.filter(t=>t.name.endsWith('.scale')).map(t=>t.name),
    down && !defold ? ['Body.scale'] : [],clip.name+' unexpected scaling')
  const action=mixer.clipAction(clip).play()
  action.paused=true
  if(id===0) checkWalk(action,cells.length,secondsPerTick)
  let visible=0
  for(const [tick,cell] of cells.entries()){
    action.time=(tick+.5)*secondsPerTick
    mixer.update(0)
    const hidden=body.scale.x<epsilon
    assert.equal(hidden,!defold && (cell===9 || cell===10),clip.name+' visibility at tick '+tick)
    if(hidden) continue
    assert.deepEqual(body.scale.toArray(),[1,1,1],clip.name+' visible scale at tick '+tick)
    visible++
    scene.updateMatrixWorld(true)
    const contact=down && new Set(['Body','Head',...tail])
    let farFootBottom=Infinity,nearFootTop=-Infinity
    for(let i=0;i<names.length;i++){
      mesh.getVertexPosition(i,point).applyMatrix4(mesh.matrixWorld)
      assert(Math.abs(point.x)<=8+epsilon && point.y>=-epsilon && point.y<=16+epsilon,
        clip.name+' outside 16x16 at tick '+tick+' on '+names[i])
      if(!down) continue
      if(point.y<=epsilon) contact.delete(names[i])
      if(tail.has(names[i])) assert(point.y<=tailHeight+epsilon,'Tail lifted at tick '+tick)
      if(names[i]==='Foot-1') farFootBottom=Math.min(farFootBottom,point.y)
      if(names[i]==='Foot1') nearFootTop=Math.max(nearFootTop,point.y)
    }
    if(down){
      assert.equal(contact.size,0,'Missing floor contact at tick '+tick+' on '+[...contact])
      assert(nearFootTop>0 && farFootBottom<16 && farFootBottom>nearFootTop,
        'MK04 feet should be visible at different heights at tick '+tick)
    }
  }
  action.stop()
  assert(visible>0)
  console.log(clip.name,visible,'visible of',cells.length,'ticks OK')
}
