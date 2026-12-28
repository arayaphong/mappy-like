import { PointLight } from 'three'
import { renderer, scene, camera, sign, faces, rims } from './scene.js?v=4'
const $=id=>document.getElementById(id)
const title=new Image()
title.src='./title.png'
await title.decode()
// Keep the title lettering above the moving sign and its shadow.
const hud=$('hud').getContext('2d')
// Keep marker positions, masks and light coordinates in logical game units.
const W=224,H=288
hud.scale(hud.canvas.width/W,hud.canvas.height/H)
hud.drawImage(title,0,0,W,H)
hud.clearRect(0,52,W,80)
const lettering=hud.getImageData(0,0,hud.canvas.width,hud.canvas.height)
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
renderer.setSize(width,height,false)
renderer.setClearColor(0,0)
scene.background=null
Object.assign(camera,{left:-109/scale,right:115/scale,top:91/scale,bottom:-197/scale,near:1,far:150})
camera.position.z=80
camera.updateProjectionMatrix()
// The light stays at a fixed depth in world space while the sign moves.
const lamp=new PointLight(0xfff4e5, 5100)
const defaultLight={x:65,y:150} // Logical coordinates from top left
lamp.position.z=46
lamp.castShadow=true
lamp.shadow.mapSize.set(512,512)
lamp.shadow.camera.near=2
lamp.shadow.camera.far=150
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
    if(!creditsVisible) hud.clearRect(0,184,W,72)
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
const screen=$('screen'), marker=$('marker')
function showMarker(visible){
  marker.toggleAttribute('hidden',!visible)
  $('toggle').textContent=visible?'ซ่อนจุดไฟ':'แสดงจุดไฟ'
}
function placeLight(x,y){
  const u=x/W, v=y/H
  lamp.position.x=camera.left+u*(camera.right-camera.left)
  lamp.position.y=camera.top-v*(camera.top-camera.bottom)
  marker.style.left=u*100+'%'
  marker.style.top=v*100+'%'
  $('coords').value='X '+Math.min(W-1,Math.floor(x))+'   Y '+Math.min(H-1,Math.floor(y))
  showMarker(true)
  // Restore the resting pose for editing when the sign has left the screen.
  if(elapsed>=end){
    elapsed=settle
    speed=1
    stop()
  }
  lastY=undefined
  draw()
}
function positionFromPointer(e){
  const rect=screen.getBoundingClientRect()
  const u=Math.max(0,Math.min(1,(e.clientX-rect.left)/rect.width))
  const v=Math.max(0,Math.min(1,(e.clientY-rect.top)/rect.height))
  placeLight(u*W,v*H)
}
screen.onpointerdown=e=>{
  if(!e.isPrimary || e.button!==0) return
  screen.setPointerCapture(e.pointerId)
  positionFromPointer(e)
}
screen.onpointermove=e=>{
  if(screen.hasPointerCapture(e.pointerId)) positionFromPointer(e)
}
$('toggle').onclick=()=>showMarker(marker.hasAttribute('hidden'))
$('reset').onclick=()=>placeLight(defaultLight.x,defaultLight.y)
$('again').onclick=()=>play(0)
$('pause').onclick=()=>{
  if(playing) stop()
  else if(elapsed>=end) play(enter,.25)
  else play(elapsed,speed)
}
document.addEventListener('visibilitychange',()=>{previous=0})
placeLight(defaultLight.x,defaultLight.y)
play(0)
