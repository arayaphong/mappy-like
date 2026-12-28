import {exportActor} from '../acts/export.mjs'
import {model} from '../../assets/models/mappy/model.mjs'
import {clips} from '../../assets/models/mappy/motion.mjs'
import {mappySteps} from '../../assets/models/mappy/timing.mjs'
import {proposal} from '../../assets/models/mappy/proposals.mjs'

await exportActor('mappy',()=>model({features:proposal('a')}),clips,mappySteps)
