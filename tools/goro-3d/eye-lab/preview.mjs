// Isolated study. Strip the current eye triangles from an in-memory copy,
// leaving the downloadable GLB, the balloon and Act Lab completely alone.
import {createRequire} from 'node:module'
import {mkdirSync,readFileSync,writeFileSync} from 'node:fs'
import {execFileSync} from 'node:child_process'
import {fileURLToPath} from 'node:url'
import {model} from '../../../assets/models/goro/model.mjs'
import {clips} from '../../../assets/models/goro/motion.mjs'
import {exportGLB} from '../../../assets/models/shared/rig.mjs'

const {buildSync}=createRequire(new URL('../../acts/package.json',import.meta.url))('esbuild')
const file=path=>fileURLToPath(new URL(path,import.meta.url))
process.chdir(file('../../../'))
const {goro,stepMs,goroSign}=JSON.parse(execFileSync('luajit',['tools/acts/sample.lua']))
const mesh=model()
const {index,attributes}=mesh.geometry
const retained=[]
for(let k=0;k<index.count;k+=3) {
  const first=index.getX(k)
  const joint=mesh.skeleton.bones[attributes.skinIndex.getX(first)]
  if(!/^(Eye|Pupil)/.test(joint.name)) retained.push(first,index.getX(k+1),index.getX(k+2))
}
mesh.geometry.setIndex(retained)
const animations=clips(mesh,goro,stepMs)
const data={
  model:Buffer.from(await exportGLB(mesh,animations)).toString('base64'),
  sprite:readFileSync('assets/local/reference/sprites/goro.png').toString('base64'),
  frames:goro.map(frames=>frames[0]),sign:goroSign
}
const code=buildSync({
  entryPoints:[file('viewer.js')],
  bundle:true,write:false,minify:true,target:'es2020',format:'iife',
  banner:{js:'/*!\n'+readFileSync(file('../../../node_modules/three/LICENSE'),'utf8')+'*/'}
}).outputFiles[0].text
const html=readFileSync(file('index.html'),'utf8')
  .replace('/* DATA */',()=>JSON.stringify(data)).replace('/* VIEWER */',()=>code)
const out='build/web-preview/goro-eyes/'
mkdirSync(out,{recursive:true})
writeFileSync(out+'index.html',html)
console.log(out+'index.html')
