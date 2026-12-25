import * as T from 'three'
import { GLTFExporter } from './exporters/GLTFExporter.js'
const $ = id => document.getElementById(id)
const renderer = new T.WebGLRenderer({canvas:$('view'), antialias:true})
renderer.shadowMap.enabled = true
renderer.shadowMap.type = T.PCFSoftShadowMap
const scene = new T.Scene(), camera = new T.OrthographicCamera()
const sign = new T.Group()
sign.name = 'MAPPY'
scene.add(sign)
// Closed polylines, with clockwise counters punched through every layer.
const M = [[0,0],[0,9.3],[.7,10],[3,10],[5,6.1],[7,10],[9.3,10],[10,9.3],[10,0],[7.1,0],[7.1,5.3],[5.5,2.6],[4.5,2.6],[2.9,5.3],[2.9,0]]
const A = [[0,0],[2.9,9.4],[3.7,10],[6.5,10],[7.3,9.4],[10.2,0],[7.1,0],[6.6,1.9],[3.5,1.9],[3,0]]
const P = [[0,0],[0,10],[6.3,10],[8.4,8.1],[8.4,4.8],[6.4,2.9],[3,2.9],[3,0]]
const Y = [[0,10],[3.3,10],[5,6.5],[6.7,10],[10,10],[6.5,3.8],[6.5,0],[3.5,0],[3.5,3.8]]
const triangle = [[4,4.1],[5.1,8],[6.1,4.1]]
const slot = [[3,5.3],[5,5.3],[5.6,5.9],[5.6,7],[5,7.6],[3,7.6]]
const colors = [0xff234d,0xff850d,0xffdc1a,0x0bf2a0,0x2686ff]
const faces=[], rims=[], lamps=[]
const metal = (color,metalness,roughness) => new T.MeshStandardMaterial({color,metalness,roughness})
const casing=metal(0x414765,.65,.29), silver=metal(0xbecdea,.65,.22), trim=metal(0x10142b,.42,.29)
const points = list => list.map(([x,y])=>new T.Vector2(x+.14*(y-5),y-5))
;[M,A,P,P,Y].forEach((outline,i)=>{
  const shape=new T.Shape(points(outline))
  const hole=[null,triangle,slot,slot,null][i]
  if(hole) shape.holes.push(new T.Path(points(hole)))
  const letter=new T.Group()
  letter.name='MAPPY'[i]+(i+1)
  letter.position.set([-25.2,-14.2,-3,6.45,15.3][i],[-.55,0,.35,.23,-.25][i],0)
  sign.add(letter)
  const face=metal(colors[i],.18,.28), rim=metal(colors[i],.15,.24)
  face.emissive.setHex(colors[i]); rim.emissive.setHex(colors[i])
  faces.push(face); rims.push(rim)
  function plate(name,z,depth,bevel,material) {
    const geo=new T.ExtrudeGeometry(shape,{depth,bevelThickness:bevel,bevelSize:bevel,bevelSegments:3})
    const mesh=new T.Mesh(geo,material)
    mesh.position.z=z
    mesh.name=name
    mesh.castShadow=mesh.receiveShadow=true
    letter.add(mesh)
  }
  plate('Housing',-1.55,1.55,.35,casing)
  plate('Light strip',-.92,.34,.39,rim)
  plate('Chrome',.12,.24,.34,silver)
  plate('Gasket',.54,.17,.20,trim)
  plate('Lens',.99,.25,.14,face)
  // Local light on the wall behind each glowing letter.
  const lamp=new T.PointLight(colors[i],0,11,2)
  lamp.position.set(letter.position.x+4.5,0,-2.1)
  lamps.push(lamp);scene.add(lamp)
})
const wall=new T.Mesh(new T.PlaneGeometry(250,140),metal(0x212846,.08,.8))
wall.position.z=-4.4;wall.receiveShadow=true;scene.add(wall)
scene.add(new T.HemisphereLight(0xddeaff,0x9676ff,.63))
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
const halo=$('halo'), ctx=halo.getContext('2d')
let height=29, running=false, lit=true, pending=false, start=0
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
    lamps[i].intensity=glow*165
  })
  renderer.render(scene,camera)
  halo.style.opacity=glow*.78
  if(glow) ctx.drawImage(renderer.domElement,0,0,halo.width,halo.height)
  if(running) schedule()
}
function schedule(){if(!pending){pending=true;requestAnimationFrame(render)}}
new ResizeObserver(()=>{
  const w=$('stage').clientWidth,h=$('stage').clientHeight
  renderer.setPixelRatio(Math.min(2,devicePixelRatio))
  renderer.setSize(w,h,false)
  halo.width=Math.round(w/2);halo.height=Math.round(h/2)
  const half=29.8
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
  height=29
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
