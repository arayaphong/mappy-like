// Inspect the exported skin, including interpolation between animation keys.
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {readFileSync} from 'node:fs'
import {AnimationMixer,Vector3} from 'three'
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js'
import {tailRadius} from './model.mjs'

const bytes=readFileSync('build/web-preview/meowky/meowky.glb')
const {scene,animations}=await new GLTFLoader().parseAsync(new Uint8Array(bytes).buffer,'')
const {meowky,stepMs}=JSON.parse(execFileSync('luajit',['tools/acts/sample.lua']))
const mesh=scene.getObjectByName('Meowky')
const {position,skinIndex,skinWeight}=mesh.geometry.attributes
const joints=mesh.skeleton.bones
const names=Array.from({length:position.count},(_,i)=>{
  const joint=skinWeight.getX(i)>=.5 ? skinIndex.getX(i) : skinIndex.getY(i)
  return joints[joint].name
})
const body=scene.getObjectByName('Body')
const mixer=new AnimationMixer(scene)
const clip=animations.find(a=>a.name==='MK04 Knockdown')
const action=mixer.clipAction(clip).play()
action.paused=true
const point=new Vector3(),epsilon=.001
const tail=new Set(['Tail','Curl','Tip'])
assert(Math.abs(clip.duration-meowky[3].length*stepMs/1000)<1e-6)
let visible=0
for(const [tick,cell] of meowky[3].entries()){
  action.time=(tick+.5)*stepMs/1000
  mixer.update(0)
  const hidden=body.scale.x<.001
  assert.equal(hidden,cell===9 || cell===10,'MK04 visibility at tick '+tick)
  if(hidden) continue
  visible++
  scene.updateMatrixWorld(true)
  const contact=new Set(['Body','Head',...tail])
  for(let i=0;i<names.length;i++){
    mesh.getVertexPosition(i,point).applyMatrix4(mesh.matrixWorld)
    const name=names[i]
    assert(point.y>=-epsilon,'Below floor at tick '+tick+' on '+name)
    if(point.y<=epsilon) contact.delete(name)
    if(tail.has(name)) assert(point.y<=2*tailRadius+epsilon,'Tail lifted at tick '+tick)
  }
  assert.equal(contact.size,0,'Missing floor contact at tick '+tick+' on '+[...contact])
}
assert(visible>0)
console.log('MK04 floor contact OK for all',visible,'visible ticks')
