import {exportActor} from '../meowky-3d/export.mjs'
import {model} from './model.mjs'
import {clips} from './motion.mjs'
import {mappySteps} from './timing.mjs'
import {proposal} from './face-lab/proposals.mjs'
import {seatedMotion} from './seated.mjs'

// Keep the approved in-game rig and placement until the new Act Lab take is accepted.
if(process.argv.includes('--defold')){
  await exportActor('mappy',model,clips,mappySteps)
}else{
  await exportActor('mappy',()=>model({features:proposal('a')}),
    (mesh,sequence,stepMs)=>clips(mesh,sequence,stepMs,seatedMotion(mesh)),mappySteps)
}
