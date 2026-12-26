import * as T from 'three'
import {createMeowky} from './renderer.js?v=face-a'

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
let drawModel, active=0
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
  drawModel({index:active,time:elapsed,duration:duration(),right,yaw,pitch,resolution})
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
  canvas.style.setProperty('--pixel-aspect',aspect)
  canvas.classList.toggle('pixel',!!resolution)
}
function updateLabLink(){
  const size=resolution ? '&size='+resolution.join('x') : ''
  $('lab').href='../acts/?view=glb'+size+'#meowky-mk0'+(active+1)
}
function select(i){
  pressed('acts',i)
  active=i
  elapsed=yaw=pitch=0
  $('note').textContent=notes[i]
  updateLabLink()
  history.replaceState(null,'','#mk0'+(i+1))
  last=performance.now()
  draw()
}
function restore(){
  const match=location.hash.match(/^#mk0([1-4])$/i)
  select(match?Number(match[1])-1:0)
}
async function init(){
  const [model]=await Promise.all([createMeowky(canvas,$('saveModel').href),sheet.decode()])
  drawModel=model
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
        updateLabLink()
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
