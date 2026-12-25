const $=id=>document.getElementById(id)
const tau=Math.PI*2, deg=Math.PI/180
const coin=$('coin'), ref=$('original').getContext('2d')
const sheet=new Image()
sheet.src=source.sprite
let render, act=0, speed=1, dir=1, pixel=false, playing=false, elapsed=0, last=0, raf=0
let yaw=0,pitch=0,drag=null
const spinMs=source.stepMs*16
const notes=[
  'เหรียญหมุนรอบแกนตั้ง ครึ่งรอบใช้เวลา '+(spinMs/2)+' มิลลิวินาที',
  'เหรียญพลิกรอบแกนนอน จากมุมเอียงไปจนเห็นขอบบางในปล่อง',
  'ตอนกระโดด เหรียญเอียงค้าง 45° ลองเลื่อนแถบเพื่อหมุนดูด้านข้าง'
]
const manual=()=>act===2
function toggle(id,i){
  Array.from($(id).children).forEach((b,j)=>b.setAttribute('aria-pressed',i===j))
}
function group(id,change){
  Array.from($(id).children).forEach((b,i)=>b.onclick=()=>{
    toggle(id,i)
    change(i)
    draw()
  })
}
function draw(){
  if(!render) return
  // Both faces are upright. In eight simulation steps the opposite face
  // arrives. Ease through the two foreshortened sprite poses at 60 and 120°.
  const phase=tau*elapsed/spinMs
  let turn=0,roll=0
  if(act===0) turn=-dir*(phase+15*deg*Math.sin(2*phase))
  if(act===1){
    turn=dir*deg*(75-15*Math.cos(2*phase))
    roll=dir*90*deg
  }
  if(act===2) roll=dir*45*deg
  render(turn+yaw,roll,pitch,pixel,dir)
  const sequence=source.gosenzo[act]
  const index=Math.floor((elapsed%spinMs)/source.stepMs)
  ref.clearRect(0,0,16,16)
  ref.save()
  if(dir<0){ref.translate(16,0);ref.scale(-1,1)}
  ref.drawImage(sheet,sequence[index]*16,0,16,16,0,0,16,16)
  ref.restore()
  const part=manual()?(yaw+Math.PI)/tau:elapsed/spinMs
  const slider=$('seek')
  slider.value=Math.round(1000*part)
  slider.style.setProperty('--at',part*100+'%')
  const time=manual()?Math.round(yaw/deg)+'°':Math.round(elapsed)+' / '+spinMs+' ms'
  $('time').textContent=time
  slider.setAttribute('aria-valuetext',time)
}
function frame(now){
  elapsed=(elapsed+Math.max(0,now-last)*speed)%spinMs
  last=now
  draw()
  if(playing) raf=requestAnimationFrame(frame)
}
function run(on){
  cancelAnimationFrame(raf)
  playing=on && !manual()
  $('play').querySelector('span').textContent=manual()?'ภาพนิ่ง':playing?'หยุด':'เล่น'
  $('play').querySelector('path').setAttribute('d',playing?'M5 4h5v16H5ZM14 4h5v16h-5Z':'M6 3l15 9-15 9Z')
  if(playing){
    yaw=pitch=0
    last=performance.now()
    raf=requestAnimationFrame(frame)
  }
}
function select(i){
  const resume=playing
  act=i
  yaw=pitch=elapsed=0
  $('note').textContent=notes[i]
  $('lab').href='../acts/#gosenzo-gs0'+(act+1)
  $('seek').setAttribute('aria-label',manual()?'มุมหมุนเหรียญ':'เลื่อนเวลา')
  for(const b of document.querySelectorAll('#speed button,#play')) b.disabled=manual()
  history.replaceState(null,'','#gs0'+(i+1))
  toggle('acts',i)
  run(resume)
  draw()
}
function restore(){
  const match=location.hash.match(/^#gs0([1-3])$/i)
  select(match?Number(match[1])-1:0)
  // Leave the rim visible when first opening the page.
  if(!match){elapsed=13;draw()}
}
async function init(){
  const [paint]=await Promise.all([renderer(coin,'gosenzo.glb'),sheet.decode()])
  render=paint
  group('acts',select)
  group('speed',i=>{speed=[.25,.5,1][i]})
  group('direction',i=>{dir=i?-1:1;yaw=pitch=0})
  group('quality',i=>{pixel=!!i;coin.classList.toggle('pixel',pixel)})
  $('play').onclick=()=>run(!playing)
  $('reset').onclick=()=>{
    run(false)
    yaw=pitch=elapsed=0
    draw()
  }
  $('seek').oninput=e=>{
    run(false)
    const part=Number(e.target.value)/1000
    pitch=0
    yaw=manual()?tau*(part-.5):0
    if(!manual()) elapsed=spinMs*part
    draw()
  }
  coin.onpointerdown=e=>{
    if(!e.isPrimary || e.button!==0) return
    coin.setPointerCapture(e.pointerId)
    run(false)
    drag={x:e.clientX,y:e.clientY,yaw,pitch}
  }
  coin.onpointermove=e=>{
    if(!drag || !coin.hasPointerCapture(e.pointerId)) return
    const factor=Math.PI/coin.clientWidth
    yaw=drag.yaw+(e.clientX-drag.x)*factor
    yaw=Math.atan2(Math.sin(yaw),Math.cos(yaw))
    pitch=Math.max(-Math.PI/2,Math.min(Math.PI/2,drag.pitch+(e.clientY-drag.y)*factor))
    draw()
  }
  coin.onlostpointercapture=()=>{drag=null}
  document.addEventListener('keydown',e=>{
    if(e.code==='Space' && !e.repeat && !e.target.closest('button,a,input')){
      e.preventDefault()
      $('play').click()
    }
  })
  document.addEventListener('visibilitychange',()=>{last=performance.now()})
  window.addEventListener('hashchange',restore)
  new ResizeObserver(draw).observe(coin)
  restore()
}
init().catch(error=>{$('error').hidden=false;console.error(error)})
