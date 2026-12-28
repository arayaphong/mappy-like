import {exportActor} from '../acts/export.mjs'
import {model} from '../../assets/models/goro/model.mjs'
import {clips} from '../../assets/models/goro/motion.mjs'
import {goroSteps} from '../../assets/models/goro/timing.mjs'

function prepareDefold(animations){
  const [,walk,,,recovery]=animations
  // G02 has ten samples per tick. Put every key on Bob's 30 Hz grid
  // so the rapid paw rotations survive resampling at full resolution.
  for(const track of walk.tracks)
    for(let i=0;i<track.times.length;i++) track.times[i]=i/30
  walk.resetDuration()
  // G05 visibility follows the live sprite's transparent slot. Resampling
  // the preview's STEP track could shrink the cat between visible ticks.
  recovery.tracks=recovery.tracks.filter(track=>track.name!=='Body.scale')
}

await exportActor('goro',model,clips,goroSteps,prepareDefold)
