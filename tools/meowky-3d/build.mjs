import {mkdirSync,readFileSync,writeFileSync,copyFileSync} from 'node:fs'
import {fileURLToPath} from 'node:url'
import {exportActor} from '../acts/export.mjs'
import {model} from '../../assets/models/meowky/model.mjs'
import {clips} from '../../assets/models/meowky/motion.mjs'

function prepareDefold(animations){
  // Align MK01 to Bob's 30 Hz import samples. The game still uses its
  // original 24-tick duration to drive the normalized cursor.
  const walk=animations[0]
  for(const track of walk.tracks)
    for(let i=0;i<track.times.length;i++) track.times[i]=i/30
  walk.resetDuration()
  // The game's stun clock controls blinking. Keep Bob from interpolating
  // between the hidden and visible scales of the Act Lab STEP track.
  const knockdown=animations[3]
  knockdown.tracks=knockdown.tracks.filter(track=>track.name!=='Body.scale')
}

const ticks=sequence=>sequence.map(cells=>cells.length)
const preview=await exportActor('meowky',model,clips,ticks,prepareDefold)
if(preview){
  const {out,stepMs,sequence:meowky}=preview
  const dir=fileURLToPath(new URL('./',import.meta.url))
  const sprite='data:image/png;base64,'+readFileSync('assets/local/reference/sprites/meowky.png').toString('base64')
  mkdirSync(out+'utils',{recursive:true})
  mkdirSync(out+'loaders',{recursive:true})
  const three=dir+'../../node_modules/three/'
  for(const file of ['loaders/GLTFLoader.js','utils/BufferGeometryUtils.js'])
    copyFileSync(three+'examples/jsm/'+file,out+file)
  copyFileSync(three+'build/three.module.min.js',out+'three.module.min.js')
  copyFileSync(three+'LICENSE',out+'LICENSE')
  copyFileSync(dir+'../gosenzo-3d/style.css',out+'lab.css')
  for(const file of ['preview.js','renderer.js']) copyFileSync(dir+file,out+file)
  const html=readFileSync(dir+'index.html','utf8').replace('/* DATA */',()=>JSON.stringify({stepMs,meowky,sprite}))
  writeFileSync(out+'index.html',html)
}
