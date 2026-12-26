import * as T from 'three'
import {GLTFExporter} from 'three/addons/exporters/GLTFExporter.js'

// GLTFExporter uses FileReader for the binary blob, even without any textures.
globalThis.FileReader=class {
  async readAsArrayBuffer(blob) {
    this.result=await blob.arrayBuffer()
    this.onloadend()
  }
}

export function exportGLB(mesh,animations) {
  return new GLTFExporter().parseAsync(mesh,{binary:true,animations})
}

// Sample the rig in game ticks, preserving the bind pose between actions.
export function bakeClips(mesh,stepMs,actions,pose,{startPosed=false}={}) {
  const joints=mesh.skeleton.bones
  const bones=Object.fromEntries(joints.map(j=>[j.name,j]))
  const properties=['position','quaternion','scale']
  const snapshot=()=>joints.map(j=>properties.map(k=>j[k].clone()))
  const rest=snapshot()
  const reset=(state=rest)=>joints.forEach((j,i)=>properties.forEach((k,p)=>j[k].copy(state[i][p])))
  // A file viewer may display the model before playing any animation.
  // Omitted tracks inherit this displayed pose, not the construction pose.
  if(startPosed) pose(bones,0,0,actions[0].ticks)
  const initial=startPosed?snapshot():rest
  const sec=t=>t*stepMs/1000
  const result=actions.map(({name,ticks:n,samples,recovery},id)=>{
    const keys=[],values=joints.map(()=>properties.map(()=>[]))
    for(let i=0;i<=samples;i++){
      const t=n*i/samples
      reset()
      pose(bones,id,t,n)
      keys.push(sec(t))
      joints.forEach((j,a)=>properties.forEach((k,p)=>values[a][p].push(...j[k])))
    }
    reset()
    const tracks=[]
    joints.forEach((j,a)=>properties.forEach((k,p)=>{
      const v=values[a][p],base=initial[a][p].toArray()
      if(v.every((x,i)=>Math.abs(x-base[i%base.length])<1e-7)) return
      const Type=k==='quaternion'?T.QuaternionKeyframeTrack:T.VectorKeyframeTrack
      const constant=v.every((x,i)=>Math.abs(x-v[i%base.length])<1e-7)
      tracks.push(new Type(j.name+'.'+k,constant?[0]:keys,constant?v.slice(0,base.length):v))
    }))
    // Visibility has no standard glTF channel. Key the root scale as STEP
    // at the same boundaries as the transparent sprite in the recovery.
    if(recovery) {
      const times=[],scales=[]
      recovery.forEach((cell,t)=>{
        if(t && cell===recovery[t-1]) return
        const scale=(cell===9 || cell===10) ? .00001 : 1
        times.push(sec(t))
        scales.push(scale,scale,scale)
      })
      tracks.push(new T.VectorKeyframeTrack('Body.scale',times,scales,T.InterpolateDiscrete))
    }
    return new T.AnimationClip(name,sec(n),tracks)
  })
  reset(initial)
  return result
}

// Test the file as loaded, including bind matrices and compressed track sets.
export async function loadRig(bytes) {
  const {GLTFLoader}=await import('three/addons/loaders/GLTFLoader.js')
  const {scene,animations}=await new GLTFLoader().parseAsync(new Uint8Array(bytes).buffer,'')
  return {scene,animations,mixer:new T.AnimationMixer(scene)}
}
