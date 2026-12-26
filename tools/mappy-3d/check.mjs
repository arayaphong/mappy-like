// Inspect the exported model so missing or inherited GLB tracks are covered.
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {readFileSync} from 'node:fs'
import {loadRig} from '../meowky-3d/rig.mjs'
import {vec} from '../meowky-3d/sculpture.mjs'
import {mappySteps,deathBeats} from './timing.mjs'

const {mappy,stepMs}=JSON.parse(execFileSync('luajit',['tools/acts/sample.lua']))
const ticks=mappySteps(mappy), {still}=deathBeats(mappy[5])
const defold=process.argv.includes('--defold')
const file=defold ? 'defold/generated/mappy.glb' : 'build/web-preview/mappy/mappy.glb'
const {scene,mixer,animations}=await loadRig(readFileSync(file))
const get=name=>scene.getObjectByName(name)
const mesh=get('Mappy'), body=get('Body'), head=get('Head')
const point=vec(), eps=.001
const knockoutOnly=['Jolt','Flick','Tongue',
  ...['Pinpoint','Spiral','Squint','Lid','Shin'].flatMap(name=>[name+'1',name+'-1'])]
const close=(a,b,msg)=>assert(Math.abs(a-b)<eps,msg)
assert(mesh.isSkinnedMesh)
assert.equal(animations.length,6)
assert.equal(get('Baton').parent,get('Hand-1'))

// The lowest vertex of each trouser leg in the bind pose should reach
// the ankle pivot in flight, even when the leg stretches to a full split.
const tips=new Map()
const {position,skinIndex}=mesh.geometry.attributes
const joints=mesh.skeleton.bones
const jointIndex=name=>joints.indexOf(get(name))
const hips=jointIndex('Coat')
const feet=[-1,1].map(s=>jointIndex('Boot'+s))
const palms=[-1,1].map(s=>jointIndex('Hand'+s))
for(const s of [-1,1]){
  const bone=mesh.skeleton.bones.indexOf(get('Leg'+s))
  for(let j=0;j<position.count;j++){
    if(skinIndex.getX(j)!==bone) continue
    if(!tips.has(s) || position.getY(j)<position.getY(tips.get(s))) tips.set(s,j)
  }
  assert(tips.has(s))
}

for(const [id,clip] of animations.entries()){
  const code='M0'+(id+1)
  assert(clip.name.startsWith(code) && clip.validate())
  // Bob sees two 30 Hz samples per game step. Sample by normalised time
  // like the renderer, then check the actual kick cadence in game time.
  const timePerTick=defold ? 2000/30 : stepMs
  close(clip.duration*1000,ticks[id]*timePerTick,code+' timing')
  const action=mixer.clipAction(clip).play()
  action.paused=true
  let lastPose, previousKick=0
  const kicks=[]
  const planted=new Map()
  const seated=id===5 && !defold
  const bottom=new Float64Array(joints.length)
  for(let i=0;i<ticks[id];i+=seated ? .25 : 1){
    const t=seated ? i : i+.5, at=code+' tick '+t
    action.time=clip.duration*(t/ticks[id])
    mixer.update(0)
    scene.updateMatrixWorld(true)
    if(seated)bottom.fill(Infinity)
    let floor=Infinity,top=-Infinity
    for(let j=0;j<mesh.geometry.attributes.position.count;j++){
      mesh.getVertexPosition(j,point).applyMatrix4(mesh.matrixWorld)
      assert(Math.abs(point.x)<=8+eps,at+' width')
      if(seated){
        const bone=skinIndex.getX(j)
        bottom[bone]=Math.min(bottom[bone],point.y)
      }
      floor=Math.min(floor,point.y)
      top=Math.max(top,point.y)
    }
    assert(floor>=-eps && top<=16+eps && top-floor>8,at+' bounds')
    assert.equal(get('Baton').scale.x<eps,id===2 || id===4 || id===5,at+' baton')
    if(id<5){
      for(const name of knockoutOnly) assert(get(name).scale.x<eps,at+' leaked '+name)
    }
    if(id<=1) close(floor,0,at+' ground')
    if(id>=2 && id<=4){
      assert(floor>eps,at+' lift')
      for(const s of [-1,1]){
        const boot=get('Boot'+s), leg=get('Leg'+s)
        const cuff=point.set(0,1,0).applyQuaternion(boot.quaternion)
        const shin=leg.position.clone().sub(boot.position).normalize()
        assert(cuff.angleTo(shin)<.005,at+' boot '+s+' cuff alignment')
        const tip=mesh.getVertexPosition(tips.get(s),point).applyMatrix4(mesh.matrixWorld)
        assert(tip.distanceTo(boot.getWorldPosition(vec()))<.01,at+' boot '+s+' leg depth')
      }
    }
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
    if(seated){
      assert(facing.z>.93,at+' facing front')
      if(t<=25)for(const foot of feet)close(bottom[foot],0,at+' standing')
      if(t>=41){
        // A different vertex of the rounded seat can touch down between two
        // rotation keys. Allow 0.01 of a 4x pixel between keys during kicks.
        const interpolated=t%0.5!==0 && t<still-2
        assert(Math.abs(bottom[hips])<(interpolated ? .01/4 : eps),at+' seated')
      }
      if(t>=41 && t<=160){
        const [left,right]=feet.map(idx=>bottom[idx])
        close(Math.min(left,right),0,at+' supporting boot')
        const kick=left>1.5 ? -1 : right>1.5 ? 1 : 0
        // The first kick rises from the landing at a different rate.
        // Measure the actual peak rather than the threshold crossing.
        if(kick && kick!==previousKick){
          const last=kicks.at(-1)
          assert.equal(kick,last ? -last.side : -1,at+' alternate kicks')
          kicks.push({side:kick,time:t,height:Math.max(left,right)})
        }else if(kick && Math.max(left,right)>kicks.at(-1).height){
          Object.assign(kicks.at(-1),{time:t,height:Math.max(left,right)})
        }
        previousKick=kick
      }
      for(const s of [-1,1]){
        if(t<37)assert(get('Pinpoint'+s).scale.x>.99,at+' startled pupil')
        if(t>=41 && t<167)assert(get('Squint'+s).scale.x>.99,at+' squeezed eyes')
        if(t>=176 && t<still-1)assert(get('Lid'+s).scale.x>.99,at+' drooping eyelid')
        if(get('Spiral'+s).scale.x>eps)assert(t>still-.5,at+' spirals before rest')
      }
      if(t>=still-2){
        for(const idx of [...feet,...palms])close(bottom[idx],0,at+' resting '+joints[idx].name)
      }
    }else if(id===5){
      assert(floor>=3-eps,at+' below floor after placement')
      if(i>=still) assert(floor<3.5,at+' floating at rest')
      // Body-local +Z is height above the back. The head stays at screen right.
      const up=point.set(0,1,0).applyQuaternion(body.quaternion)
      assert(up.x>.8 && Math.abs(up.y)<.35,at+' head direction')
      assert(point.set(0,0,1).applyQuaternion(body.quaternion).y>.85,at+' belly up')
      const near=get('Boot1').position.z, far=get('Boot-1').position.z
      assert(Math.min(near,far)<4,at+' both legs kicking')
      const kick=near>4 ? 1 : far>4 ? -1 : 0
      if(kick && kick!==previousKick){
        const last=kicks.at(-1)
        assert.equal(kick,last ? -last.side : 1,at+' alternate kicks')
        if(last) close((t-last.time)*stepMs,99,at+' kick interval at 1x (ms)')
        kicks.push({side:kick,time:t})
      }
      previousKick=kick
      for(const s of [-1,1]){
        if(i<32) assert(get('Pinpoint'+s).scale.x>.99,at+' startled pupil')
        if(i>=35 && i<149) assert(get('Squint'+s).scale.x>.99,at+' squeezed eyes')
        if(i>=38 && i<149 && (i-38)%6===0) assert(get('Shin'+s).position.z>2,at+' bent knee')
        if(i>=170 && i<187) assert(get('Lid'+s).scale.x>.99,at+' drooping eyelid')
        if(i>=still)assert(get('Hand'+s).position.z<-1 && get('Boot'+s).position.z<-1,at+' relaxed limbs')
      }
    }
    if(id===5 && i>=still){
      for(const s of [-1,1])assert(get('Spiral'+s).scale.x>.99 && get('Eye'+s).scale.x>.99,at+' spiral eyes')
      assert(get('Tongue').scale.x>.99,at+' tongue out')
      const pose=joints.flatMap(j=>j.matrixWorld.toArray())
      lastPose??=pose
      pose.forEach((v,k)=>close(v,lastPose[k],at+' final hold'))
    }
  }
  if(id===5) assert.equal(kicks.length,20,'ten pairs of alternating kicks')
  if(seated){
    for(const [i,kick] of kicks.entries())close(kick.time*stepMs,759+i*99,'kick '+i+' peak at 1x (ms)')
  }
  action.stop()
  console.log(clip.name,ticks[id],'ticks OK')
}
