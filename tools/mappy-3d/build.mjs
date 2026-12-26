import {exportActor} from '../meowky-3d/export.mjs'
import {model} from './model.mjs'
import {clips} from './motion.mjs'
import {mappySteps} from './timing.mjs'
import {proposal} from './face-lab/proposals.mjs'

await exportActor('mappy',()=>model({features:proposal('a')}),clips,mappySteps)
