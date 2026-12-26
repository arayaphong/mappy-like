import * as T from 'three'
import {GLTFLoader} from './loaders/GLTFLoader.js'

const $=id=>document.getElementById(id)
const source=JSON.parse($('data').textContent)
const canvas=$('model'), ref=$('original').getContext('2d'), sheet=new Image()
sheet.src=source.sprite
const notes=[
  'เดินสลับขาแล้วแกว่งแขนกับหางตามจังหวะก้าว ลองที่ 1× เพื่อดูความเร็วในเกม',
  'หันหน้าตรง กางแขนขาตามจังหวะลอยขึ้นและตกลงในปล่อง',
  'สไปรต์เดิมค้างท่าเดียว โมเดลทดลองขยับหูและหางเล็กน้อยระหว่างกระโดด',
  'นอนหงายหลังโดนประตูชน กระดิกเท้าและขยับหางแนบพื้น'
]
const scene=new T.Scene(),pivot=new T.Group()
const camera=new T.OrthographicCamera(-8,8,8,-8,.1,100)
camera.position.set(0,0,32)
scene.add(pivot)
scene.add(new T.HemisphereLight(0xfff8fd,0xffdeee,1.36))
function light(x,y,z,color,intensity){
  const l=new T.DirectionalLight(color,intensity)
  l.position.set(x,y,z)
  scene.add(l)
  return l
}
const key=light(-15,25,19,0xfff5e7,2.04)
key.castShadow=true
Object.assign(key.shadow.camera,{left:-10,right:10,bottom:-10,top:10,near:10,far:60})
key.shadow.camera.updateProjectionMatrix()
key.shadow.mapSize.set(1024,1024)
key.shadow.normalBias=.051
key.shadow.bias=-.00024
key.shadow.radius=3
light(2,4,-4,0xc9dcff,3.1)
light(6,1,2,0xffd8ed,.52)
let renderer, character, mixer, actions, active=0
let elapsed=0, speed=.25, playing=false, request=0, last=0
let yaw=0, pitch=0, right=false, resolution, drag
const duration=()=>source.stepMs*source.meowky[active].length
const slider=$('seek')
function draw(){
  const part=elapsed/duration()
  const sequence=source.meowky[active]
  const cell=sequence[Math.min(sequence.length-1,Math.floor(elapsed/source.stepMs))]
  ref.clearRect(0,0,16,16)
  ref.save()
  if(right){ref.translate(16,0);ref.scale(-1,1)}
  ref.drawImage(sheet,cell*16,0,16,16,0,0,16,16)
  ref.restore()
  const width=resolution?.[0] ?? Math.round(canvas.clientWidth*Math.min(devicePixelRatio,2))
  const height=resolution?.[1] ?? width
  if(canvas.width!==width || canvas.height!==height) renderer.setSize(width,height,false)
  pivot.rotation.set(pitch,yaw,0,'XYZ')
  character.scale.x=right?-1:1
  // Preserve the game scale at rest. Leave extra room when orbiting the rig.
  const span=active===3
    ? 8+3.25*Math.abs(Math.sin(yaw))+5.8*Math.abs(Math.sin(pitch))
    : 8+1.9*Math.abs(Math.sin(pitch))
  camera.zoom=8/span
  camera.updateProjectionMatrix()
  const action=actions[active]
  action.time=part*action.getClip().duration
  mixer.update(0)
  renderer.render(scene,camera)
  slider.value=Math.round(1000*part)
  slider.style.setProperty('--at',part*100+'%')
  const time=(elapsed/1000).toFixed(2)+' / '+(duration()/1000).toFixed(2)+' s'
  $('time').textContent=time
  slider.setAttribute('aria-valuetext',time)
}
function frame(now){
  elapsed=(elapsed+Math.max(0,now-last)*speed)%duration()
  last=now
  draw()
  request=requestAnimationFrame(frame)
}
function run(on){
  playing=on
  cancelAnimationFrame(request)
  $('play').querySelector('span').textContent=playing?'หยุด':'เล่น'
  $('play').querySelector('path').setAttribute('d',playing?'M5 4h5v16H5ZM14 4h5v16h-5Z':'M6 3l15 9-15 9Z')
  if(on){last=performance.now();request=requestAnimationFrame(frame)}
}
function buttons(id){return [...$(id).querySelectorAll('button')]}
function pressed(id,i){
  buttons(id).forEach((b,j)=>b.setAttribute('aria-pressed',i===j))
}
function setQuality(value){
  resolution=value ? value.split('x').map(Number) : null
  // The lab uses square canvases. Expand both the view and its display
  // horizontally to keep square pixels and the same sprite height at 33×32.
  const aspect=resolution ? resolution[0]/resolution[1] : 1
  camera.left=-8*aspect
  camera.right=8*aspect
  canvas.style.setProperty('--pixel-aspect',aspect)
  canvas.classList.toggle('pixel',!!resolution)
}
function select(i){
  pressed('acts',i)
  active=i
  elapsed=yaw=pitch=0
  mixer.stopAllAction()
  actions[i].reset().play()
  actions[i].paused=true
  $('note').textContent=notes[i]
  $('lab').href='../acts/#meowky-mk0'+(i+1)
  history.replaceState(null,'','#mk0'+(i+1))
  last=performance.now()
  draw()
}
function restore(){
  const match=location.hash.match(/^#mk0([1-4])$/i)
  select(match?Number(match[1])-1:0)
}
async function init(){
  renderer=new T.WebGLRenderer({canvas,alpha:true,antialias:true,preserveDrawingBuffer:true})
  renderer.shadowMap.enabled=true
  renderer.shadowMap.type=T.PCFShadowMap
  const [glb]=await Promise.all([new GLTFLoader().loadAsync('meowky.glb'),sheet.decode()])
  character=glb.scene
  character.traverse(n=>{if(n.isMesh)n.castShadow=n.receiveShadow=true})
  character.position.y=-8
  pivot.add(character)
  mixer=new T.AnimationMixer(character)
  actions=glb.animations.map(clip=>{
    const action=mixer.clipAction(clip)
    action.setLoop(T.LoopOnce,1)
    action.clampWhenFinished=true
    return action
  })
  buttons('acts').forEach((b,i)=>b.onclick=()=>select(i))
  const size=new URLSearchParams(location.search).get('size')
  const quality=buttons('quality').findIndex(b=>b.value===size)
  if(quality>0){
    pressed('quality',quality)
    setQuality(size)
  }
  for(const id of ['speed','direction','quality']){
    buttons(id).forEach((b,i)=>b.onclick=()=>{
      pressed(id,i)
      if(id==='speed')speed=[.25,.5,1][i]
      if(id==='direction')right=!!i
      if(id==='quality'){
        setQuality(b.value)
        const url=new URL(location.href)
        if(b.value)url.searchParams.set('size',b.value)
        else url.searchParams.delete('size')
        history.replaceState(null,'',url)
      }
      draw()
    })
  }
  $('play').onclick=()=>run(!playing)
  $('reset').onclick=()=>{yaw=pitch=0;draw()}
  slider.oninput=()=>{run(false);elapsed=duration()*Number(slider.value)/1000;draw()}
  canvas.onpointerdown=e=>{
    if(!e.isPrimary||e.button!==0)return
    canvas.setPointerCapture(e.pointerId)
    drag={x:e.clientX,y:e.clientY,yaw,pitch}
  }
  canvas.onpointermove=e=>{
    if(!drag||!canvas.hasPointerCapture(e.pointerId))return
    const {width,height}=canvas.getBoundingClientRect()
    yaw=drag.yaw+(e.clientX-drag.x)*2*Math.PI/width
    pitch=T.MathUtils.clamp(drag.pitch+(e.clientY-drag.y)*Math.PI/height,-Math.PI/2,Math.PI/2)
    draw()
  }
  canvas.onlostpointercapture=()=>{drag=null}
  document.addEventListener('keydown',e=>{
    if(e.code==='Space'&&!e.repeat&&!e.target.closest('button,a,input')){
      e.preventDefault()
      run(!playing)
    }
  })
  document.addEventListener('visibilitychange',()=>{last=performance.now()})
  window.addEventListener('hashchange',restore)
  new ResizeObserver(draw).observe(canvas)
  restore()
  document.body.dataset.ready='true'
}
init().catch(e=>{$('error').hidden=false;console.error(e)})
