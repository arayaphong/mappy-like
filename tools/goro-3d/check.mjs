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
const bone=name=>scene.getObjectByName(name)

// The GLB takes five quick shuffles while the reference sprite takes three.
// Sample each cycle independently of the sprite cells, including the wrap.
function checkSidestep(action, ticks){
  const pos=name=>bone(name).getWorldPosition(vec())
  const planted=new Map()
  const cycles=5, samples=192
  const openSince=new Map()
  for(let i=0;i<=cycles*samples;i++){
    const t=ticks*i/(cycles*samples)
    const beat=6*(i%samples)/samples
    action.time=t*stepMs/1000
    mixer.update(0)
    scene.updateMatrixWorld(true)
    const left=pos('Foot-1'), right=pos('Foot1')
    const width=right.x-left.x
    assert(width>3 && width<8,'G02 stride width at '+t)
    for(const name of ['Body','Head'])
      assert(bone(name).getWorldDirection(vec()).z>1-eps,'G02 facing at '+t)
    if(beat===0 || beat===5.75) assert(width<3.5,'G02 closed stance at '+t)
    if(beat===2.75) assert(width>7,'G02 open stance at '+t)
    for(const [side,foot] of [[-1,left],[1,right]]){
      const raised=side<0 ? beat>0 && beat<2.5 : beat>3 && beat<5.75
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
      assert.equal(foot.y>1.09+eps,raised,'G02 foot lift at '+t)
      if(raised){
        assert(pos('Hand'+side).y>pos('Hand'+(-side)).y,'G02 hand at '+t)
        assert(side*body.position.x<0,'G02 weight transfer at '+t)
        if(beat===1.5 || beat===4){
          assert(side*(foot.x-body.position.x)>4.35,'G02 foot beside belly at '+t)
          assert(sole.z>1-eps,'G02 pads not facing viewer at '+t)
        }
        if(beat===5) assert(width<5.5 && sole.z>.2 && sole.z<.65,'G02 draw in at '+t)
        planted.delete(side)
      } else {
        assert(sole.y< -1+eps,'G02 sole off floor at '+t)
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
  assert(Math.abs(clip.duration-ticks[i]*stepMs/1000)<1e-6)
  const action=mixer.clipAction(clip).play()
  action.paused=true
  if(code==='G02') checkSidestep(action,ticks[i])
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
    assert.equal(bone('PupilWalk').scale.x>eps,code==='G02',code+' side gaze at '+t)
    assert.equal(bone('Pupil-1').scale.x>eps,code!=='G02',code+' inward gaze at '+t)
    assert(bone('Pupil1').scale.x>eps,code+' right pupil at '+t)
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
