// Inspect the exported model so missing or inherited GLB tracks are covered.
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {readFileSync} from 'node:fs'
import {loadRig} from '../meowky-3d/rig.mjs'
import {vec} from '../meowky-3d/sculpture.mjs'
import {mappySteps,deathBeats} from './timing.mjs'

const {mappy,stepMs}=JSON.parse(execFileSync('luajit',['tools/acts/sample.lua']))
const ticks=mappySteps(mappy), {spin,land,still}=deathBeats(mappy[5])
const {scene,mixer,animations}=await loadRig(readFileSync('build/web-preview/mappy/mappy.glb'))
const get=name=>scene.getObjectByName(name)
const mesh=get('Mappy'), body=get('Body'), head=get('Head')
const point=vec(), eps=.001
const close=(a,b,msg)=>assert(Math.abs(a-b)<eps,msg)
assert(mesh.isSkinnedMesh)
assert.equal(animations.length,6)
assert.equal(get('Baton').parent,get('Hand-1'))

for(const [id,clip] of animations.entries()){
  const code='M0'+(id+1)
  assert(clip.name.startsWith(code) && clip.validate())
  close(clip.duration*1000,ticks[id]*stepMs,code+' timing')
  const action=mixer.clipAction(clip).play()
  action.paused=true
  let lastPose
  const planted=new Map()
  for(let i=0;i<ticks[id];i++){
    const t=i+.5, at=code+' tick '+i
    action.time=t*stepMs/1000
    mixer.update(0)
    scene.updateMatrixWorld(true)
    let floor=Infinity,top=-Infinity
    for(let j=0;j<mesh.geometry.attributes.position.count;j++){
      mesh.getVertexPosition(j,point).applyMatrix4(mesh.matrixWorld)
      assert(Math.abs(point.x)<=8+eps,at+' width')
      floor=Math.min(floor,point.y)
      top=Math.max(top,point.y)
    }
    assert(floor>=-eps && top<=16+eps && top-floor>8,at+' bounds')
    assert.equal(get('Baton').scale.x<eps,id===2 || id===4,at+' baton')
    if(id<=1) close(floor,0,at+' ground')
    if(id>=2 && id<=4) assert(floor>eps,at+' lift')
    const facing=head.getWorldDirection(point)
    if(id===0 || id===1 || id===3) assert(facing.x<-.4,at+' left')
    if(id===2) assert(facing.z>.98,at+' front')
    if(id===4) assert(facing.z<-.98,at+' back')
    if(id===1){
      for(const s of [-1,1]){
        const foot=get('Boot'+s).getWorldPosition(point)
        const down=(t+(s<0?0:4))%8<4
        assert.equal(foot.y<1.11+eps,down,at+' alternate feet')
        if(!down) planted.delete(s)
        else if(planted.has(s)) close(foot.x-t,planted.get(s),at+' sliding boot')
        else planted.set(s,foot.x-t)
      }
    }
    if(id===5){
      // Check the direction and speed against each 45-degree sprite pose.
      const up=point.set(0,1,0).applyQuaternion(body.quaternion)
      if(i<spin-6) close(up.x,1,at+' shock')
      if(i>=spin && i<land){
        const angle=(mappy[id][i]-12)*Math.PI/4
        assert(up.x*Math.sin(angle)+up.y*Math.cos(angle)>.97,at+' spin')
      }
      if(i>=land) close(up.y,-1,at+' upside down')
      if(i>=still){
        close(floor,0,at+' landing')
        const pose=mesh.skeleton.bones.flatMap(j=>j.matrixWorld.toArray())
        lastPose??=pose
        pose.forEach((v,k)=>close(v,lastPose[k],at+' final hold'))
      }
    }
  }
  action.stop()
  console.log(clip.name,ticks[id],'ticks OK')
}
