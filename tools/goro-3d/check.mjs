// Inspect the exported skin at the midpoint of each game tick.
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {readFileSync} from 'node:fs'
import {loadRig} from '../../assets/models/shared/rig.mjs'
import {vec} from '../../assets/models/shared/sculpture.mjs'
import {goroSteps} from '../../assets/models/goro/timing.mjs'
import {walkCycles,stepBeats,heelTilt} from '../../assets/models/goro/motion.mjs'

const defold=process.argv.includes('--defold')
const file=defold ? 'defold/generated/goro.glb' : 'build/web-preview/goro/goro.glb'
const {scene,animations,mixer}=await loadRig(readFileSync(file))
const {goro,stepMs}=JSON.parse(execFileSync('luajit',['tools/acts/sample.lua']))
const ticks=goroSteps(goro)
const mesh=scene.getObjectByName('Goro')
const body=scene.getObjectByName('Body'), sign=scene.getObjectByName('Sign')
const {position,skinIndex,skinWeight,color}=mesh.geometry.attributes
const signJoint=mesh.skeleton.bones.indexOf(sign)
const point=vec(), eps=.001
const bone=name=>scene.getObjectByName(name)

// Use the heavier influence at the blended rings. The final cap has
// all its weight in the second slot of the skin.
const tail=[],rightPaw=[],soles={'-1':[],1:[]}
for(let j=0;j<position.count;j++){
  const index=skinWeight.getX(j)>=.5 ? skinIndex.getX(j) : skinIndex.getY(j)
  const name=mesh.skeleton.bones[index].name
  if(name==='Hand1') rightPaw.push(j)
  if(name.startsWith('Foot')) soles[name.slice(4)].push(j)
  if(name==='Tail' || name==='Curl' || name==='Tip'){
    assert(color.getX(j)>.5 && color.getY(j)<.04 && color.getZ(j)<.04,'Goro red tail')
    tail.push(j)
  }
}
// The end must stay broad just below its highest point in the bind pose.
const tipY=Math.max(...tail.map(j=>position.getY(j)))
const cap=tail.filter(j=>position.getY(j)>tipY-.2).map(j=>position.getX(j))
assert(Math.max(...cap)-Math.min(...cap)>1.2,'Goro rounded tail tip')

// Goro plants his heels with the soles turned up to the viewer, and takes as
// many steps as the reference sprite.
// Sample each cycle independently of the sprite cells, including the wrap.
function checkSidestep(action, ticks){
  const pos=name=>bone(name).getWorldPosition(vec())
  const planted=new Map()
  const cycles=walkCycles, samples=192
  const worldY=j=>mesh.getVertexPosition(j,point).applyMatrix4(mesh.matrixWorld).y
  const openSince=new Map()
  for(let i=0;i<=cycles*samples;i++){
    const t=ticks*i/(cycles*samples)
    const beat=6*(i%samples)/samples
    action.time=action.getClip().duration*t/ticks
    mixer.update(0)
    scene.updateMatrixWorld(true)
    const left=pos('Foot-1'), right=pos('Foot1')
    const width=right.x-left.x
    const delta=pos('Hand1').y-pos('Hand-1').y
    assert(Math.abs(delta)<1.6,'G02 balance too wide at '+t)
    if(beat===0 || beat===2.75 || beat===5.75)
      assert(Math.abs(delta)<eps,'G02 level paws at '+t)
    if(beat===1.25 || beat===4.25)
      assert(Math.abs(delta)>1,'G02 missing balance at '+t)
    if(i<samples && i%4===0){
      assert(Math.min(...rightPaw.map(worldY))>Math.max(...tail.map(worldY))+.1,
        'G02 paw touches tail at '+t)
    }
    assert(width>2.7 && width<11.4,'G02 stride width at '+t)
    for(const name of ['Body','Head'])
      assert(bone(name).getWorldDirection(vec()).z>1-eps,'G02 facing at '+t)
    if(beat===0 || beat===5.75) assert(width<3.9,'G02 closed stance at '+t)
    if(beat===2.75) assert(width>10.9,'G02 open stance at '+t)
    for(const [side,foot] of [[-1,left],[1,right]]){
      const hand=bone('Hand'+side)
      const spread=side*(hand.getWorldPosition(vec()).x-body.position.x)
      assert(spread>5.8 && spread<6.6,'G02 arm reach at '+t)
      assert(hand.getWorldDirection(vec()).z<-.95,'G02 palm facing at '+t)
      const [from,to]=side<0 ? stepBeats.lead : stepBeats.trail
      const raised=beat>from+eps && beat<to-eps
      const sole=bone('Foot'+side).getWorldDirection(vec())
      // The pad normal is local +Z. Require an uninterrupted front view
      // for at least one 60 Hz display interval, not just at the peak.
      if(sole.z>=.9){
        if(!openSince.has(side)) openSince.set(side,t)
      } else if(openSince.has(side)){
        const last=t-ticks/(cycles*samples)
        assert((last-openSince.get(side))*stepMs>=1000/60,'G02 brief sole exposure at '+t)
        openSince.delete(side)
      }
      assert(Math.abs(foot.z-2)<eps,'G02 stepped in depth at '+t)
      const bottom=soles[side].reduce((y,j)=>Math.min(y,worldY(j)),Infinity)
      if(raised) assert(bottom>-eps,'G02 foot below the floor at '+t)
      else assert(Math.abs(bottom)<eps,'G02 heel off the floor at '+t)
      if(raised){
        assert(pos('Hand'+side).y>pos('Hand'+(-side)).y,'G02 hand at '+t)
        // The trailing foot lifts just before the weight crosses the middle.
        assert(side*body.position.x<.03,'G02 weight transfer at '+t)
        if(beat===1.25 || beat===4.25){
          assert(bottom>.9,'G02 low step at '+t)
          assert(side*(foot.x-body.position.x)>3.4,'G02 foot beside belly at '+t)
          assert(sole.z>1-eps,'G02 pads not facing viewer at '+t)
        }
        planted.delete(side)
      } else {
        assert(Math.abs(sole.z-Math.sin(heelTilt))<eps,'G02 sole angle at '+t)
        // Round one moves the centered actor one pixel left per tick.
        const x=foot.x-t
        if(planted.has(side)) assert(Math.abs(planted.get(side)-x)<eps,'G02 sliding at '+t)
        else planted.set(side,x)
      }
    }
  }
}

assert.equal(animations.length,6)
assert(mesh.isSkinnedMesh && signJoint>=0 && sign.scale.x<eps)
for(const [i,clip] of animations.entries()){
  const code='G0'+(i+1)
  const board=code==='G06'
  assert(clip.name.startsWith(code) && clip.validate())
  const secondsPerTick=defold ? (code==='G02'?10:2)/30 : stepMs/1000
  assert(Math.abs(clip.duration-ticks[i]*secondsPerTick)<1e-6,code+' timing')
  if(defold && code==='G02'){
    for(const track of clip.tracks){
      if(track.times.length===1) continue
      assert.equal(track.times.length,10*ticks[i]+1,track.name+' sample count')
      track.times.forEach((time,k)=>assert(Math.abs(time-k/30)<1e-6,track.name+' import grid'))
    }
  }
  if(code==='G05') assert.equal(clip.tracks.some(t=>t.name==='Body.scale'),!defold,'G05 visibility')
  const action=mixer.clipAction(clip).play()
  action.paused=true
  if(code==='G02') checkSidestep(action,ticks[i])
  let visible=0
  for(let t=0;t<ticks[i];t++){
    action.time=clip.duration*(t+.5)/ticks[i]
    mixer.update(0)
    const hidden=body.scale.x<eps
    assert.equal(hidden,!defold && code==='G05' && goro[i][t]===9,code+' blink at '+t)
    assert.equal(sign.scale.x>eps,board,code+' sign at '+t)
    if(hidden) continue
    visible++
    scene.updateMatrixWorld(true)
    if(code==='G04'){
      // Local +Z is the sole. The trailing foot points out and back.
      const rear=bone('Foot1').getWorldDirection(vec())
      assert(rear.x>.6 && rear.z<-.6,'G04 rear sole facing at '+t)
      assert(bone('Foot-1').getWorldDirection(vec()).z>.95,'G04 lead sole facing at '+t)
    }
    if(code==='G05'){
      assert(body.getWorldDirection(vec()).z<-.95,'G05 back facing at '+t)
      for(const side of [-1,1])
        assert(bone('Hand'+side).getWorldDirection(vec()).z>.95,'G05 back of hand '+side+' at '+t)
    }
    assert.equal(bone('PupilWalk').scale.x>eps,code==='G02',code+' side gaze at '+t)
    assert.equal(bone('Pupil-1').scale.x>eps,code!=='G02',code+' inward gaze at '+t)
    assert(bone('Pupil1').scale.x>eps,code+' right pupil at '+t)
    const signCenter=sign.getWorldPosition(vec())
    let bottom=Infinity,top=-Infinity
    for(let j=0;j<position.count;j++){
      mesh.getVertexPosition(j,point).applyMatrix4(mesh.matrixWorld)
      if(!board && skinIndex.getX(j)===signJoint){
        assert(point.distanceTo(signCenter)<eps,code+' leaked sign at '+t)
        continue
      }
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
