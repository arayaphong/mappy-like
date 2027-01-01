// Bake the game's 3D characters into one sheet and write Skill Lab as a single page.
import {execFileSync} from 'node:child_process'
import {mkdirSync, readFileSync, writeFileSync} from 'node:fs'
import {createRequire} from 'node:module'
import {fileURLToPath} from 'node:url'
import {images} from './icons.mjs'

process.chdir(fileURLToPath(new URL('../..', import.meta.url)))
const require = createRequire(import.meta.url)
const {buildSync} = createRequire(new URL('../acts/package.json', import.meta.url))('esbuild')
const {chromium} = require('playwright')

// Each cell shows 24 x 16 game units. [character, clip of the model, cells, loops]
const W = 192, H = 128, COLS = 12
const clips = {
  'mappy-idle':['mappy',0,1], 'mappy-walk':['mappy',1,12], 'mappy-float':['mappy',2,6], 'mappy-leap':['mappy',3,1],
  'meowky-walk':['meowky',0,12], 'meowky-float':['meowky',1,6], 'meowky-leap':['meowky',2,1], 'meowky-hit':['meowky',3,1],
  'goro-walk':['goro',1,12], 'goro-float':['goro',2,6], 'goro-leap':['goro',3,1], 'goro-hit':['goro',4,1],
}
const cells = {}, jobs = []
for (const [name, [who, index, count]] of Object.entries(clips)) {
  cells[name] = [jobs.length, count]
  for (let i = 0; i < count; i++) jobs.push({who, index, time:i, duration:count})
}
const glbs = {}
for (const who of ['mappy','meowky','goro']) {
  execFileSync(process.execPath, ['tools/'+who+'-3d/build.mjs'], {stdio:'ignore'})
  glbs[who] = readFileSync(`build/web-preview/${who}/${who}.glb`).toString('base64')
}
const code = buildSync({entryPoints:['tools/meowky-3d/renderer.js'], bundle:true, write:false, format:'iife', globalName:'Actors', target:'es2020'}).outputFiles[0].text
const browser = await chromium.launch()
const page = await browser.newPage()
await page.setContent('<body></body>')
await page.addScriptTag({content:code})
const sheet = await page.evaluate(async ({glbs, jobs, W, H, COLS}) => {
  const out = document.createElement('canvas')
  out.width = W*COLS; out.height = H*Math.ceil(jobs.length/COLS)
  const make = {mappy:Actors.createMappy, goro:Actors.createGoro, meowky:Actors.createMeowky}, draw = {}
  for (const who in glbs) {
    const canvas = document.createElement('canvas'), bytes = Uint8Array.from(atob(glbs[who]), c => c.charCodeAt(0))
    draw[who] = {canvas, render:await make[who](canvas, bytes.buffer)}
  }
  jobs.forEach((job, i) => {
    draw[job.who].render({...job, resolution:[W, H]})
    out.getContext('2d').drawImage(draw[job.who].canvas, i % COLS*W, Math.floor(i/COLS)*H)
  })
  return out.toDataURL('image/webp', .9)
}, {glbs, jobs, W, H, COLS})
await browser.close()

const item = name => 'data:image/svg+xml;base64,' + readFileSync('assets/svg/'+name).toString('base64')
const data = {sheet, cells, W, H, COLS, images:{...images, radio:item('items/SVG013-radio.svg'), life:item('hud/SVG026-B.svg')}}
const out = 'build/web-preview/skills'
mkdirSync(out, {recursive:true})
if (process.argv[2] === 'sheet') writeFileSync(out+'/sheet.webp', Buffer.from(sheet.split(',')[1], 'base64'))
writeFileSync(out+'/index.html', readFileSync('tools/skill-lab/index.html', 'utf8').replace('/* DATA */null', () => JSON.stringify(data)))
console.log(out+'/index.html')
