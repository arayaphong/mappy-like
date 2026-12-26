import {mkdirSync, writeFileSync} from 'node:fs'
import {execFileSync} from 'node:child_process'
import {fileURLToPath} from 'node:url'
import {exportGLB} from '../meowky-3d/rig.mjs'
import {model} from './model.mjs'
import {clips} from './motion.mjs'
import {mappySteps} from './timing.mjs'

process.chdir(fileURLToPath(new URL('../..',import.meta.url)))
const {stepMs,mappy}=JSON.parse(execFileSync('luajit',['tools/acts/sample.lua']))
const mesh=model()
const defold=process.argv.includes('--defold')
// Bob resamples GLB tracks at 30 Hz. Give each half-step a sample on
// import. The game drives the normalised cursor using simulation time.
const animations=clips(mesh,mappy,defold ? 2000/30 : stepMs)
const bytes=await exportGLB(mesh,animations)
if(defold){
  const ticks=mappySteps(mappy)
  const actions=animations.map((clip,i)=>({name:clip.name,ticks:ticks[i]}))
  process.stdout.write(JSON.stringify({actions,glb:Buffer.from(bytes).toString('base64')}))
}else{
  const out='build/web-preview/mappy/'
  mkdirSync(out,{recursive:true})
  writeFileSync(out+'mappy.glb',new Uint8Array(bytes))
  console.log(out+'mappy.glb',bytes.byteLength,'bytes',mesh.geometry.index.count/3,'triangles')
  console.log(animations.map(a=>[a.name,a.duration,a.tracks.length]))
}
