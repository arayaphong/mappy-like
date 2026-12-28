// Export the same rig to Act Lab or stream a self-contained asset to sync-assets.py.
import {mkdirSync,writeFileSync} from 'node:fs'
import {execFileSync} from 'node:child_process'
import {fileURLToPath} from 'node:url'
import {exportGLB} from '../../assets/models/shared/rig.mjs'

export async function exportActor(name,model,clips,steps,prepareDefold){
  process.chdir(fileURLToPath(new URL('../..',import.meta.url)))
  const {stepMs,[name]:sequence}=JSON.parse(execFileSync('luajit',['tools/acts/sample.lua']))
  const defold=process.argv.includes('--defold')
  const mesh=model({defold})
  // Bob resamples at 30 Hz. Give each half-step an import sample. The
  // renderer still drives the normalised cursor using simulation time.
  const animations=clips(mesh,sequence,defold ? 2000/30 : stepMs)
  if(defold) prepareDefold?.(animations)
  const bytes=await exportGLB(mesh,animations)
  if(defold){
    const ticks=steps(sequence)
    const actions=animations.map((clip,i)=>({name:clip.name,ticks:ticks[i]}))
    process.stdout.write(JSON.stringify({actions,glb:Buffer.from(bytes).toString('base64')}))
  }else{
    const out='build/web-preview/'+name+'/'
    mkdirSync(out,{recursive:true})
    writeFileSync(out+name+'.glb',new Uint8Array(bytes))
    console.log(out+name+'.glb',bytes.byteLength,'bytes',mesh.geometry.index.count/3,'triangles')
    console.log(animations.map(a=>[a.name,a.duration,a.tracks.length]))
    return {out,stepMs,sequence}
  }
}
