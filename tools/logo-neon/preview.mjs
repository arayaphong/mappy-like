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
const screen=el('canvas'), frame=document.createElement('canvas')
frame.width=W; frame.height=H
const ctx=frame.getContext('2d',{alpha:false,willReadFrequently:true})
const view=screen.getContext('2d',{alpha:false})
const scaled=view.createImageData(W*3,H*3)
const stops=[64,120,138,184,202,250,282,-6,32]
// Fixed 3x version of defold/render/screen.fp. Blend the sharp sample
// and soft interpolation in RGB before applying the vertical monitor lines.
const weights=[0,1,2].map(i=>{
  const frac=(i-1)/3
  const t=Math.abs(frac)
  const wave=1-.75*(.5+.5*(Math.sin(Math.PI/3)/(Math.PI/3))*Math.cos((i+.5)*2*Math.PI/3))
  return {shift:Math.sign(frac),blend:t*t*(3-2*t),gain:(wave*1.4)**(1/2.2)}
})
function scanlines(){
  const src=ctx.getImageData(0,0,W,H).data, dest=scaled.data
  let index=0
  for(let y=0;y<H*3;y++){
    const row=Math.floor(y/3), v=weights[y%3], next=Math.min(H-1,Math.max(0,row+v.shift))
    for(let x=0;x<W*3;x++){
      const col=Math.floor(x/3),u=weights[x%3],side=Math.min(W-1,Math.max(0,col+u.shift))
      const i=(row*W+col)*4, j=(next*W+col)*4
      const offset=(side-col)*4
      for(let c=0;c<3;c++){
        const top=src[i+c]*(1-u.blend)+src[i+c+offset]*u.blend
        const below=src[j+c]*(1-u.blend)+src[j+c+offset]*u.blend
        dest[index++]=(src[i+c]+top*(1-v.blend)+below*v.blend)*.5*u.gain
      }
      dest[index++]=255
    }
  }
  view.putImageData(scaled,0,0)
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
  ctx.drawImage(cast?starring:title,0,0)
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
  else{
    view.imageSmoothingEnabled=false
    view.drawImage(frame,0,0,screen.width,screen.height)
  }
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
