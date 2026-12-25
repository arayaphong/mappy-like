import * as T from 'three'
import { GLTFExporter } from './exporters/GLTFExporter.js'
const $ = id => document.getElementById(id)
import { renderer, scene, camera, sign, faces, rims } from './scene.js?v=4'
const key=new T.DirectionalLight(0xfff4dd,2.45)
key.castShadow=true
key.shadow.mapSize.set(2048,2048)
Object.assign(key.shadow.camera,{left:-34,right:34,bottom:-24,top:24,near:1,far:160})
key.shadow.camera.updateProjectionMatrix()
key.shadow.normalBias=.028
key.shadow.bias=-.00018
scene.add(key)
const glint=new T.PointLight(0xfff9df,300,55,2)
scene.add(glint)
const fill=new T.DirectionalLight(0x7495ff,1.1)
fill.position.set(2,-3,-1);scene.add(fill)
const inputs=Array.from(document.querySelectorAll('input'))
let height=20, running=false, lit=true, pending=false, start=0
function render(time){
  pending=false
  if(running) $('light').value=Math.round(60*Math.sin((time-start)*.0009))
  const [azimuth,power,angle]=inputs.map(input=>+input.value)
  inputs.forEach((input,i)=>input.previousElementSibling.querySelector('output').value=input.value+(i===1?'%':'°'))
  const yaw=T.MathUtils.degToRad(angle), az=T.MathUtils.degToRad(azimuth)
  camera.position.set(80*Math.sin(yaw),-12,80*Math.cos(yaw))
  camera.lookAt(0,-.35,0)
  key.position.set(48*Math.sin(az),height,48*Math.cos(az))
  glint.position.set(31*Math.sin(az),height*.32,17)
  const glow=lit?power/100:0
  faces.forEach((face,i)=>{
    face.emissiveIntensity=glow*.85
    rims[i].emissiveIntensity=glow*2.3
  })
  renderer.render(scene,camera)
  if(running) schedule()
}
function schedule(){if(!pending){pending=true;requestAnimationFrame(render)}}
new ResizeObserver(()=>{
  const w=$('stage').clientWidth,h=$('stage').clientHeight
  renderer.setPixelRatio(Math.min(2,devicePixelRatio))
  renderer.setSize(w,h,false)
  const half=30.6
  Object.assign(camera,{left:-half,right:half,top:half*h/w,bottom:-half*h/w,near:1,far:200})
  camera.updateProjectionMatrix()
  schedule()
}).observe($('stage'))
function sweep(on){
  running=on
  $('auto').setAttribute('aria-pressed',on)
  start=performance.now()-Math.asin(T.MathUtils.clamp(+$('light').value/60,-1,1))/.0009
  schedule()
}
function switchOn(on){
  lit=on
  $('shine').setAttribute('aria-pressed',on)
  $('shine').textContent=on?'ปิดไฟป้าย':'เปิดไฟป้าย'
  schedule()
}
switchOn(true)
$('shine').onclick=()=>switchOn(!lit)
$('auto').onclick=()=>sweep(!running)
$('reset').onclick=()=>{
  height=20
  inputs.forEach(input=>input.value=input.defaultValue)
  sweep(false);switchOn(true)
}
$('light').oninput=()=>sweep(false)
$('angle').oninput=schedule
$('power').oninput=()=>switchOn(true)
function move(e){
  const r=$('stage').getBoundingClientRect()
  $('light').value=150*((e.clientX-r.left)/r.width-.5)
  height=T.MathUtils.clamp(100*(.5-(e.clientY-r.top)/r.height),-50,50)
  sweep(false)
}
$('stage').onpointerdown=e=>{e.currentTarget.setPointerCapture(e.pointerId);move(e)}
$('stage').onpointermove=e=>{if(e.currentTarget.hasPointerCapture(e.pointerId))move(e)}
$('save').onclick=async()=>{
  const glb=await new GLTFExporter().parseAsync(sign,{binary:true})
  const a=document.createElement('a')
  a.href=URL.createObjectURL(new Blob([glb],{type:'model/gltf-binary'}))
  a.download='MAPPY-018.glb';a.click()
  setTimeout(()=>URL.revokeObjectURL(a.href),10000)
}
