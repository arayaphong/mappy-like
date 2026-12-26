import {mkdirSync, readFileSync,writeFileSync,copyFileSync} from 'node:fs'
import {execFileSync} from 'node:child_process'
import {fileURLToPath} from 'node:url'
import {GLTFExporter} from 'three/addons/exporters/GLTFExporter.js'
import {model} from './model.mjs'
import {clips} from './motion.mjs'

// GLTFExporter uses FileReader for the binary blob, even without any textures.
globalThis.FileReader=class {
  async readAsArrayBuffer(blob) {
    this.result=await blob.arrayBuffer()
    this.onloadend()
  }
}
const dir=fileURLToPath(new URL('./',import.meta.url))
process.chdir(dir+'../..')
const out='build/web-preview/meowky/'
const {stepMs,meowky}=JSON.parse(execFileSync('luajit',['tools/acts/sample.lua'],{encoding:'utf8'}))
const sprite='data:image/png;base64,'+readFileSync('assets/sprites/meowky.png').toString('base64')
const mesh=model()
const animations=clips(mesh,meowky,stepMs)
const bytes=await new GLTFExporter().parseAsync(mesh,{binary:true,animations})
mkdirSync(out+'utils',{recursive:true})
mkdirSync(out+'loaders',{recursive:true})
writeFileSync(out+'meowky.glb',new Uint8Array(bytes))
console.log(out+'meowky.glb',bytes.byteLength,'bytes',mesh.geometry.index.count/3,'triangles')
console.log(animations.map(a=>[a.name,a.duration,a.tracks.length]))
const three=dir+'node_modules/three/'
for(const file of ['loaders/GLTFLoader.js','utils/BufferGeometryUtils.js'])
  copyFileSync(three+'examples/jsm/'+file,out+file)
copyFileSync(three+'build/three.module.min.js',out+'three.module.min.js')
copyFileSync(three+'LICENSE',out+'LICENSE')
copyFileSync(dir+'../gosenzo-3d/style.css',out+'lab.css')
for(const file of ['preview.js','renderer.js']) copyFileSync(dir+file,out+file)
const html=readFileSync(dir+'index.html','utf8').replace('/* DATA */',()=>JSON.stringify({stepMs,meowky,sprite}))
writeFileSync(out+'index.html',html)
