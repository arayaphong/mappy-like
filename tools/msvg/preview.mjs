const pieces=[
  ['balloon_red','ลูกโป่งแดง',16,16],
  ['balloon_goro','ลูกโป่งโกโร่',32,32],
  ['bell','ระฆัง',16,16],
  ['microwave','คลื่น Power Door',16,32],
]
const $=s=>document.querySelector(s)
const captions=[
  'เชือกพลิ้วตามการลอย',
  '<a class="face" href="faces/A5b.svg"><img src="faces/A5b.svg" alt="" width="26" height="22">ดูหน้า A5b</a>',
  'ลูกกระทบแกว่งตามแรงเหวี่ยง',
  'วงคลื่นขยายพร้อมไล่สี',
]
const periods=[1.32,1.32,1.98,.198]
const images=await Promise.all(pieces.map(async ([name])=>{
  const img=new Image()
  img.src=name+'.png'
  await img.decode()
  return img
}))
function pair(w,h,art,label) {
  return `<div class="pair" style="--actual:${h}px">
  <figure><div class="stage"><canvas width="${w}" height="${h}"></canvas></div><figcaption>ต้นฉบับ</figcaption></figure>
  <figure><div class="stage">${art}</div><figcaption>${label}</figcaption></figure></div>`
}
function frame(ctx,img,i){
  const {width:w,height:h}=ctx.canvas
  ctx.clearRect(0,0,w,h)
  ctx.drawImage(img,i*w,0,w,h,0,0,w,h)
}
const animations=await Promise.all(pieces.map(async ([file,name,w,h],index)=>{
  const card=document.createElement('article')
  const path='MSVG0'+(19+index)+'-'+file+'.svg'
  const cardHost=$('.grid')
  cardHost.append(card)
  const response=await fetch(path)
  if(!response.ok)throw Error(path)
  const svg=await response.text()
  card.innerHTML=`<h2><span><code>0${19+index}</code>${name}</span><small>${w} × ${h} px</small></h2>
    ${pair(w,h,svg,'Animated SVG')}<footer>${captions[index]}<a href="${path}" download>โหลด SVG ↓</a></footer>`
  const canvas=card.querySelector('canvas'), ctx=canvas.getContext('2d')
  const sign=card.querySelector('svg')
  sign.pauseAnimations()
  let previous=-1
  return t=>{
    const count=index===3?3:2
    const n=Math.floor(t*count/periods[index])%count
    if(n!==previous) frame(ctx,images[index],n)
    previous=n
    sign.setCurrentTime(t)
  }
}))
$('.score').insertAdjacentHTML('beforeend',pair(16,16,'<img alt="1000" src="SVG021-score-1000.svg">','SVG'))
frame($('.score canvas').getContext('2d'),images[2],2)
let time=0,last=performance.now(),slow=false,playing=!matchMedia('(prefers-reduced-motion: reduce)').matches
const setPlaying=v=>{playing=v;$('#play').textContent=v?'หยุด':'เล่น';last=performance.now()}
function paint(){
  for (const move of animations) move(time/1000)
  $('output').value=(time/1000).toFixed(2)+' s'
  $('#time').value=time
}
function tick(now){
  if(playing){
    time=(time+Math.max(0,now-last)*(slow ? .25 : 1))%3960
    paint()
  }
  last=now
  requestAnimationFrame(tick)
}
$('#play').onclick=()=>setPlaying(!playing)
$('#time').oninput=e=>{setPlaying(false);time=Number(e.target.value);paint()}
function toggle(id,action){
  $(id).onclick=e=>{
    const enabled=e.target.getAttribute('aria-pressed')!=='true'
    e.target.setAttribute('aria-pressed',String(enabled))
    action(enabled,e.target)
  }
}
toggle('#scale',(v,b)=>{$('main').classList.toggle('real',v);b.textContent=v?'ดูภาพขยาย':'ดูขนาดจริง'})
toggle('#slow',v=>slow=v)
toggle('#flip',v=>document.querySelectorAll('article:last-child .stage>*').forEach(el=>el.style.transform=v?'scaleX(-1)':''))
setPlaying(playing)
paint()
requestAnimationFrame(tick)
