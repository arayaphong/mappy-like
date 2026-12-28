// Run from the repository root. Export only the alternatives, never the game asset.
import {mkdirSync,writeFileSync} from 'node:fs'
import {execFileSync} from 'node:child_process'
import {model} from '../../../assets/models/mappy/model.mjs'
import {clips} from '../../../assets/models/mappy/motion.mjs'
import {exportGLB} from '../../../assets/models/shared/rig.mjs'
import {proposal} from '../../../assets/models/mappy/proposals.mjs'

const out='build/mappy-faces'
mkdirSync(out,{recursive:true})
const {mappy}=JSON.parse(execFileSync('luajit',['tools/acts/sample.lua']))
for(const id of ['a','b','c']){
  const mesh=model({features:proposal(id)})
  const bytes=await exportGLB(mesh,clips(mesh,mappy,2000/30))
  writeFileSync(out+'/'+id+'.glb',new Uint8Array(bytes))
}
