import * as T from 'three'
import {GLTFLoader} from 'three/addons/loaders/GLTFLoader.js'

// The caller owns the timeline (milliseconds) and canvas display aspect.
// Drive a paused GLB clip directly so the two labs can seek to any instant.
export const createMeowky=(canvas,url)=>createActor(canvas,url,'meowky')
export const createGoro=(canvas,url)=>createActor(canvas,url,'goro')
export const createMappy=(canvas,url)=>createActor(canvas,url,'mappy')

// The model is a URL, or the bytes of a GLB embedded in the page.
async function createActor(canvas,model,kind){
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
  if(kind!=='meowky') Object.assign(key.shadow.camera,{left:-17,right:17,bottom:-17,top:17})
  key.shadow.camera.updateProjectionMatrix()
  key.shadow.mapSize.set(1024,1024)
  key.shadow.normalBias=.051
  key.shadow.bias=-.00024
  key.shadow.radius=3
  light(2,4,-4,0xc9dcff,3.1)
  light(6,1,2,0xffd8ed,.52)
  const renderer=new T.WebGLRenderer({canvas,alpha:true,antialias:true,preserveDrawingBuffer:true})
  renderer.shadowMap.enabled=true
  renderer.shadowMap.type=T.PCFShadowMap
  const loader=new GLTFLoader()
  const glb=await (model instanceof ArrayBuffer ? loader.parseAsync(model,'') : loader.loadAsync(model))
  const character=glb.scene
  character.traverse(n=>{if(n.isMesh)n.castShadow=n.receiveShadow=true})
  pivot.add(character)
  const mixer=new T.AnimationMixer(character)
  const actions=glb.animations.map(clip=>{
    const action=mixer.clipAction(clip)
    action.setLoop(T.LoopOnce,1)
    action.clampWhenFinished=true
    return action
  })
  let current
  return function draw({index,time,duration,right=false,yaw=0,pitch=0,resolution=null}){
    const width=resolution?.[0] ?? Math.round(canvas.clientWidth*Math.min(devicePixelRatio,2))
    const height=resolution?.[1] ?? width
    if(canvas.width!==width || canvas.height!==height) renderer.setSize(width,height,false)
    pivot.rotation.set(pitch,yaw,0,'XYZ')
    // The original G06 sign reaches eight pixels above and left of Goro.
    // The 24×24 view includes both sprites without mirroring the numbers.
    const sign=kind==='goro' && index===5
    character.position.set(sign?4:0,sign?-12:-8,0)
    character.scale.x=right && !sign?-1:1
    // Preserve the game scale at rest. Leave extra room when orbiting the rig.
    const span=kind!=='meowky'
      ? (sign?12:8)+3.1*Math.abs(Math.sin(yaw))+6.1*Math.abs(Math.sin(pitch))
      : index===3
      ? 8+3.25*Math.abs(Math.sin(yaw))+5.8*Math.abs(Math.sin(pitch))
      : 8+1.9*Math.abs(Math.sin(pitch))
    // Preserve the sprite's height and keep square pixels for 33×32.
    const aspect=resolution ? resolution[0]/resolution[1] : 1
    camera.left=-8*aspect
    camera.right=8*aspect
    camera.zoom=8/span
    camera.updateProjectionMatrix()
    const action=actions[index]
    if(action!==current){
      mixer.stopAllAction()
      action.reset().play()
      action.paused=true
      current=action
    }
    action.time=(time/duration)*action.getClip().duration
    mixer.update(0)
    renderer.render(scene,camera)
  }
}
