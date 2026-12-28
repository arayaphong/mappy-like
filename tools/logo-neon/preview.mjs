const el = s => document.querySelector(s)
const names = { a:'ตู้เกมคลาสสิก', b:'ลูกโป่งสีหวาน', c:'หลอดแก้วดัด', d:'หน้าปกการ์ตูน' }
const keys = Object.keys(names)
const setting = k => keys.includes(k) ? k : 'a'
let selected = setting(location.hash.slice(1)), cast = false
const file = (k,lit) => k + (lit ? '' : '-plain') + '.svg'
const title = new Image(), starring = new Image(), logos = {}
title.src='title.png'
starring.src='cast.png'
const buttons = keys.map(k=>{
  const btn=document.createElement('button')
  btn.className='option'
  btn.innerHTML='<span class="ink"><img alt="MAPPY"></span><span class="bar"><span class="row"><span class="key">'+k.toUpperCase()+'</span><strong>'+names[k]+'</strong></span><span class="tick"></span></span>'
  for(const lit of [true,false]){
    const path=file(k,lit)
    logos[path]=new Image()
    logos[path].src=path
  }
  const quick=document.createElement('button')
  quick.textContent=k.toUpperCase()
  quick.setAttribute('aria-label',k.toUpperCase()+' '+names[k])
  quick.onclick=()=>choose(k)
  el('#quick').append(quick)
  btn.onclick=()=>{
    choose(k)
    if(matchMedia('(max-width:830px)').matches)el('#game').scrollIntoView({block:'start'})
  }
  el('.grid').append(btn)
  return btn
})
const shortcuts=document.querySelectorAll('#quick button')
const W=224, H=288
const screen=el('canvas')
const ctx=screen.getContext('2d',{alpha:false,willReadFrequently:true})
const scale=screen.width/W
ctx.scale(scale,scale)
const stops=[64,120,138,184,202,250,282,-6,32]
// At native resolution both samples of screen.fp hit the texel centre.
// Apply its brightness curve once per logical column, including the halo.
const gain=Array.from({length:scale},(_,i)=>{
  const half=Math.PI/scale
  const wave=1-.75*(.5+.5*(Math.sin(half)/half)*Math.cos((i+.5)*2*half))
  return (wave*1.4)**(1/2.2)
})
function scanlines(){
  const image=ctx.getImageData(0,0,screen.width,screen.height)
  const data=image.data
  for(let i=0;i<data.length;i+=4){
    const factor=gain[(i/4)%scale]
    data[i]*=factor
    data[i+1]*=factor
    data[i+2]*=factor
  }
  ctx.putImageData(image,0,0)
}
let loaded=false
function render(){
  const lit=el('#lit').checked, url=file(selected,lit)
  buttons.forEach((btn,i)=>{
    const src=file(keys[i],lit)
    const pic=btn.querySelector('img')
    if(pic.getAttribute('src')!==src)pic.src=src
    btn.setAttribute('aria-pressed',String(selected===keys[i]))
    shortcuts[i].setAttribute('aria-pressed',String(selected===keys[i]))
  })
  const caption=selected.toUpperCase()+' · '+names[selected]
  el('#current').textContent=el('#caption').textContent=caption
  el('#download').href=url
  el('#download').download='Mappy-'+url
  el('dialog img').src=url
  el('#slide').hidden=!cast
  el('#title').setAttribute('aria-pressed',String(!cast))
  el('#cast').setAttribute('aria-pressed',String(cast))
  if(!loaded)return
  const step=Number(el('#cue').value), top=cast ? stops[step] : 64
  el('#pos').textContent=(step+1)+' / '+stops.length
  ctx.drawImage(cast?starring:title,0,0,W,H)
  ctx.save()
  ctx.fillStyle='#000'
  if(!cast)ctx.fillRect(0,52,W,80)
  else if(top>=64)ctx.fillRect(0,top,W,Math.max(0,278-top))
  ctx.beginPath()
  const start=cast?Math.max(34,top):52
  const end=cast && top<64 ? 90 : 278
  ctx.rect(0,start,W,Math.max(0,end-start));ctx.clip()
  ctx.imageSmoothingQuality='high'
  if(top<278)ctx.drawImage(logos[url],-3,top-9,W,72)
  ctx.restore()
  if(el('#lines').checked)scanlines()
}
function choose(k){
  selected=k
  history.replaceState(null,'','#'+k)
  render()
}
el('#title').onclick=()=>{cast=false;render()}
el('#cast').onclick=()=>{cast=true;render()}
for(const selector of ['#cue','#lines','#lit'])el(selector).oninput=render
el('#zoom').onclick=()=>el('dialog').showModal()
el('.close').onclick=()=>el('dialog').close()
document.addEventListener('keydown',e=>{
  if(!e.altKey&&!e.metaKey&&!e.ctrlKey&&keys.includes(e.key.toLowerCase()))choose(e.key.toLowerCase())
})
render()
await Promise.all([title,starring,...Object.values(logos)].map(img=>img.decode()))
loaded=true
render()
