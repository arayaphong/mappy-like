import * as T from 'three'
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js'
import {makeEyes} from './shapes.js'

const $=id=>document.getElementById(id)
const group=id=>Array.from($(id).querySelectorAll('button'))
const cards=group('cards')
const names=cards.map(b=>b.textContent.trim())
const data=JSON.parse($('source').textContent)
const sheet=new Image()
sheet.src='data:image/png;base64,'+data.sprite
let pose=0, size=0, choice=0, mirror=false
const dialog=$('inspect')

function original(canvas,index) {
  const sign=index===5
  canvas.width=canvas.height=sign?24:16
  const ctx=canvas.getContext('2d')
  const stamp=(frame,x,y)=>ctx.drawImage(sheet,16*frame,0,16,16,x,y,16,16)
  if(sign){
    stamp(data.sign.frame,0,0)
    stamp(data.frames[index],-data.sign.dx,-data.sign.dy)
  }else{
    if(index===1 && mirror){ctx.translate(16,0);ctx.scale(-1,1)}
    stamp(data.frames[index],0,0)
  }
}

function enlarge(i){
  choice=(i+cards.length)%cards.length
  const screen=$('detail'), src=cards[choice].querySelector('canvas')
  screen.width=src.width
  screen.height=src.height
  screen.getContext('2d').drawImage(src,0,0)
  $('caption').textContent=names[choice]
  if(!dialog.open) dialog.showModal()
}
function select(id,value){
  for(const b of group(id)) b.setAttribute('aria-pressed',Number(b.value)===value)
}

async function init(){
  const bytes=Uint8Array.from(atob(data.model),c=>c.charCodeAt(0))
  const [{scene:cat,animations}]=await Promise.all([
    new GLTFLoader().parseAsync(bytes.buffer,''),sheet.decode()
  ])
  const body=cat.getObjectByName('Goro')
  const head=cat.getObjectByName('Head')
  // Use the same head and expression in the close-up. Exclude the props,
  // paws and tail so that they never intrude at the edges of the frame.
  const geo=body.geometry, full=geo.index
  const facial=[]
  for(let k=0;k<full.count;k+=3){
    const bone=body.skeleton.bones[geo.attributes.skinIndex.getX(full.getX(k))]
    if(/^(Head|Mouth|Ear)/.test(bone.name)) facial.push(full.getX(k),full.getX(k+1),full.getX(k+2))
  }
  const portrait=new T.Uint16BufferAttribute(facial,1)
  const mixer=new T.AnimationMixer(cat)
  const eyes=[false,true].map(walk=>cards.map((_,i)=>{
    const parts=new T.Mesh(makeEyes(i,walk),body.material)
    parts.position.y=-6.72
    parts.visible=false
    head.add(parts)
    return parts
  }))
  const scene=new T.Scene()
  scene.add(cat,new T.HemisphereLight(0xfff8fd,0xffdeee,1.36))
  for(const [x,y,z,color,intensity] of [[-15,25,19,0xfff5e7,2.04],[2,4,-4,0xc9dcff,3.1],[6,1,2,0xffd8ed,.52]]){
    const light=new T.DirectionalLight(color,intensity)
    light.position.set(x,y,z)
    scene.add(light)
  }
  const camera=new T.OrthographicCamera()
  const renderer=new T.WebGLRenderer({alpha:true,antialias:true,preserveDrawingBuffer:true})
  function draw(){
    const walk=pose===1, sign=pose===5, face=size===0
    select('poses',pose)
    select('sizes',size)
    $('facing').hidden=!walk
    $('facing').textContent=mirror?'← หันซ้าย':'หันขวา →'
    geo.setIndex(face?portrait:full)
    $('description').textContent=walk?'ตอนเดิน ตาดำทั้งสองข้างมองไปทางที่เดิน':'ตาดำทั้งสองข้างอยู่ชิดหัวตาใกล้จมูก'
    original($('reference'),pose)
    mixer.stopAllAction()
    const action=mixer.clipAction(animations[pose]).reset().play()
    action.paused=true
    mixer.update(0)
    cat.scale.x=walk && mirror?-1:1
    const width=[640,576,33,16][size],height=[512,576,32,16][size]
    const span=face?5.53:sign?12:8
    Object.assign(camera,{left:-span*width/height,right:span*width/height,
      top:span,bottom:-span,near:.1,far:90})
    camera.position.set(!face && sign?-4:0,face?10.56:span,34)
    camera.updateProjectionMatrix()
    renderer.setSize(width,height,false)
    document.body.classList.toggle('pixels',size>=2)
    for(const [i,card] of cards.entries()){
      const eye=eyes[Number(walk)][i]
      const canvas=card.querySelector('canvas')
      canvas.width=width
      canvas.height=height
      eye.visible=true
      renderer.render(scene,camera)
      canvas.getContext('2d').drawImage(renderer.domElement,0,0)
      eye.visible=false
    }
  }
  for(const b of group('poses')){
    original(b.querySelector('canvas'),Number(b.value))
    b.onclick=()=>{pose=Number(b.value);draw()}
  }
  for(const b of group('sizes')) b.onclick=()=>{size=Number(b.value);draw()}
  $('facing').onclick=()=>{mirror=!mirror;draw()}
  cards.forEach((b,i)=>b.onclick=()=>enlarge(i))
  $('back').onclick=()=>enlarge(choice-1)
  $('next').onclick=()=>enlarge(choice+1)
  $('close').onclick=()=>dialog.close()
  dialog.onclick=e=>{if(e.target===dialog)dialog.close()}
  dialog.onkeydown=e=>{
    if(e.key==='ArrowRight') enlarge(choice+1)
    if(e.key==='ArrowLeft') enlarge(choice-1)
  }
  draw()
  $('loading').hidden=true
  $('cards').hidden=false
}
init().catch(error=>{
  $('loading').textContent='เปิดตัวอย่าง 3D ไม่ได้ กรุณาเปิด WebGL แล้วโหลดอีกครั้ง'
  console.error(error)
})
