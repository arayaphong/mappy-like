import {exportActor} from '../meowky-3d/export.mjs'
import {model} from './model.mjs'
import {clips} from './motion.mjs'
import {mappySteps} from './timing.mjs'

await exportActor('mappy',model,clips,mappySteps)
