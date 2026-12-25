import { renderer, scene, camera, sign, key, glint, faces, rims } from './scene.js'
const $=id=>document.getElementById(id)
const title=new Image()
title.src='./title.png'
await title.decode()
const back=$('back').getContext('2d')
const step=16.5, enter=32*step, settle=enter+60*step, end=settle+123*step
const scale=3.2
renderer.setSize(224,288,false)
renderer.setClearColor(0,0)
scene.background=null
Object.assign(camera,{left:-109/scale,right:115/scale,top:91/scale,bottom:-197/scale,near:1,far:150})
camera.position.z=80
camera.updateProjectionMatrix()
// World-space lighting stays fixed throughout the descent.
key.position.set(-36,-21,48)
glint.position.set(-15,-8,17)
key.shadow.mapSize.set(1024,1024)
Object.assign(key.shadow.camera,{top:48,bottom:-28,left:-38,right:38})
key.shadow.camera.updateProjectionMatrix()
faces.forEach((face,i)=>{
  face.emissiveIntensity=.49
  rims[i].emissiveIntensity=1.33
})
let elapsed=0, previous=0, playing=false, frame=0
function draw(){
  back.drawImage(title,0,0)
  back.fillStyle='black'
  back.fillRect(25,64,176,48)
  if(elapsed<settle) back.fillRect(0,184,224,72)
  const t=Math.max(0,Math.min(1,(elapsed-enter)/(settle-enter)))
  // A short acceleration and a gentle stop without overshoot.
  sign.position.y=112*(1-t*t*(3-2*t))/scale
  renderer.render(scene,camera)
  $('seek').value=elapsed/end*1000
  $('time').value=(elapsed/1000).toFixed(2)+' / '+(end/1000).toFixed(2)+' s'
}
function stop(){
  playing=false
  cancelAnimationFrame(frame)
  $('pause').textContent=elapsed>=end?'ดูช่วงเลื่อน':'เล่นต่อ'
}
function tick(now){
  if(previous) elapsed=Math.min(end,elapsed+Math.max(0,now-previous))
  previous=now
  draw()
  if(elapsed>=end) stop()
  else frame=requestAnimationFrame(tick)
}
function play(from){
  cancelAnimationFrame(frame)
  elapsed=from;previous=0;playing=true
  $('pause').textContent='หยุดชั่วคราว'
  frame=requestAnimationFrame(tick)
}
$('seek').oninput=()=>{
  elapsed=Number($('seek').value)*end/1000
  stop();draw()
}
$('again').onclick=$('screen').onclick=()=>play(0)
$('pause').onclick=()=>playing?stop():play(elapsed>=end?enter:elapsed)
document.addEventListener('visibilitychange',()=>{previous=0})
play(0)
