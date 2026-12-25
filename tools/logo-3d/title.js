import { PointLight } from 'three'
import { renderer, scene, camera, sign, faces, rims } from './scene.js?v=4'
const $=id=>document.getElementById(id)
const title=new Image()
title.src='./title.png'
await title.decode()
// Keep the title lettering above the moving sign and its shadow.
const hud=$('hud').getContext('2d')
hud.drawImage(title,0,0)
hud.clearRect(25,64,176,48)
const lettering=hud.getImageData(0,0,title.width,title.height)
const {data,width,height}=lettering
// Key out black except for a one-pixel outline around each glyph.
const ink=i=>data[i] || data[i+1] || data[i+2]
for(let y=0;y<height;y++){
  for(let x=0;x<width;x++){
    const i=(y*width+x)*4
    if(!ink(i) && !(x>0 && ink(i-4)) && !(x+1<width && ink(i+4))
       && !ink(i-4*width) && !ink(i+4*width)) data[i+3]=0
  }
}
let creditsVisible
const step=16.5, enter=32*step, settle=enter+60*step
const depart=settle+123*step, end=depart+90*step
const scale=3.2
renderer.setSize(224,288,false)
renderer.setClearColor(0,0)
scene.background=null
Object.assign(camera,{left:-109/scale,right:115/scale,top:91/scale,bottom:-197/scale,near:1,far:150})
camera.position.z=80
camera.updateProjectionMatrix()
// The sign comes to rest at the origin. A single fixed source just below
// and left of it projects a longer upward shadow while the sign is high.
const lamp=new PointLight(0xfff4e5, 5100)
lamp.position.set(-9,-5,46)
lamp.castShadow=true
lamp.shadow.mapSize.set(512,512)
lamp.shadow.camera.near=2
lamp.shadow.camera.far=100
lamp.shadow.camera.updateProjectionMatrix()
lamp.shadow.normalBias=.035
lamp.shadow.bias=-.00025
scene.add(lamp)
faces.forEach((face,i)=>{
  face.roughness=.42
  face.emissiveIntensity=.49
  rims[i].emissiveIntensity=1.33
})
let lastY, speed=1, elapsed=0, previous=0, playing=false, frame=0
function draw(){
  if(creditsVisible!==(elapsed>=settle)){
    creditsVisible=elapsed>=settle
    hud.putImageData(lettering,0,0)
    if(!creditsVisible) hud.clearRect(0,184,224,72)
  }
  const t=Math.max(0,Math.min(1,(elapsed-enter)/(settle-enter)))
  // Ease into motion again, then cross the lower edge at full speed.
  const u=Math.max(0,(elapsed-depart)/(end-depart))
  const exitDistance=-camera.bottom+24/scale
  sign.position.y=112*(1-t*t*(3-2*t))/scale - exitDistance*u*u*(2-u)
  if (sign.position.y!==lastY) {
    renderer.render(scene,camera)
    lastY=sign.position.y
  }
  $('seek').value=elapsed/end*1000
  $('time').value=(elapsed/1000).toFixed(2)+' / '+(end/1000).toFixed(2)+' s'
}
function stop(){
  playing=false
  cancelAnimationFrame(frame)
  $('pause').textContent=elapsed>=end?'ดูช้า ¼×':'เล่นต่อ'
}
function tick(now){
  // Slow replay stretches only the two moves, keeping the original hold.
  const rate=elapsed>=settle && elapsed<depart ? 1 : speed
  if(previous) elapsed=Math.min(end,elapsed+rate*Math.max(0,now-previous))
  previous=now
  draw()
  if(elapsed>=end) stop()
  else frame=requestAnimationFrame(tick)
}
function play(from,rate=1){
  speed=rate
  cancelAnimationFrame(frame)
  elapsed=from;previous=0;playing=true
  $('pause').textContent='หยุดชั่วคราว'
  frame=requestAnimationFrame(tick)
}
$('seek').oninput=()=>{
  speed=1
  elapsed=Number($('seek').value)*end/1000
  stop();draw()
}
$('again').onclick=$('screen').onclick=()=>play(0)
$('pause').onclick=()=>{
  if(playing) stop()
  else if(elapsed>=end) play(enter,.25)
  else play(elapsed,speed)
}
document.addEventListener('visibilitychange',()=>{previous=0})
play(0)
