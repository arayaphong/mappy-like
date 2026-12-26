import {mkdirSync, writeFileSync} from 'node:fs'
import {execFileSync} from 'node:child_process'
import {fileURLToPath} from 'node:url'
import {exportGLB} from '../meowky-3d/rig.mjs'
import {model} from './model.mjs'
import {clips} from './motion.mjs'

process.chdir(fileURLToPath(new URL('../..',import.meta.url)))
const {stepMs,mappy}=JSON.parse(execFileSync('luajit',['tools/acts/sample.lua']))
const mesh=model()
const animations=clips(mesh,mappy,stepMs)
const bytes=await exportGLB(mesh,animations)
const out='build/web-preview/mappy/'
mkdirSync(out,{recursive:true})
writeFileSync(out+'mappy.glb',new Uint8Array(bytes))
console.log(out+'mappy.glb',bytes.byteLength,'bytes',mesh.geometry.index.count/3,'triangles')
console.log(animations.map(a=>[a.name,a.duration,a.tracks.length]))
