// Build a portable reference page from the local sprite rips and the Defold Lua actors.
import { execFileSync } from 'node:child_process'
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import assert from 'node:assert/strict'
import {buildSync} from 'esbuild'
import {mappySteps} from '../../assets/models/mappy/timing.mjs'
import {goroSteps} from '../../assets/models/goro/timing.mjs'

process.chdir(fileURLToPath(new URL('../..', import.meta.url)))
const read = file => readFileSync('tools/acts/' + file, 'utf8')
const clips = JSON.parse(execFileSync('luajit', ['tools/acts/sample.lua'], {encoding: 'utf8'}))
assert(clips.stepMs > 0)
assert.deepEqual(clips.goroSign, {frame:11, dx:-8, dy:-8})

const library = {
  mappy: [
    ['ยืนเฉย', 1, 'กดซ้ายหรือขวาเพื่อดูท่ายืนทั้งสองด้าน'],
    ['เดิน', 0, 'ลดความเร็วเพื่อดูจังหวะก้าวเท้า'],
    ['ลอยตัว', 4, 'ใช้ท่านี้ทั้งตอนร่วงลงและเด้งขึ้นจากแทรมโปลีน'],
    ['กระโดดออกข้าง', 7, 'สไปรต์ต้นฉบับค้างท่านี้ระหว่างกระโดดออกข้าง'],
    ['ถูกกระแทก', 6, 'ท่าขณะกระเด็นหลังถูกประตูกระแทก'],
    ['ตกใจจนตาย', 14, 'หน้า A ยืนช็อก ทรุดนั่งดิ้นสลับขา แล้วนั่งนิ่งตาขด สไปรต์เดิมหมุนตัว']
  ],
  goro: [
    ['นั่งพัก', 8, 'โกโร่นั่งท่านี้ตอนซ่อนหลังของสะสมและตอนรอในด่านโบนัส'],
    ['เดิน', 0, 'โมเดลก้าวสั้น 5 รอบ สไปรต์เดิม 3 รอบ ลองดูที่ 0.25×'],
    ['ลอยตัว', 4, 'ใช้ทั้งตอนตกลงปล่องและตอนพุ่งขึ้นไปเก็บลูกโป่ง'],
    ['กระโดดออกข้าง', 7, 'ใช้ท่านี้ตอนกระโดดเข้าและออกจากปล่อง รวมถึงฉากแนะนำตัว'],
    ['โดนประตูชน', 6, 'โกโร่มึนอยู่ประมาณ 3 วินาที แล้วกะพริบก่อนฟื้น'],
    ['ตกใจชูป้าย', 10, 'เมื่อ Mappy เก็บของที่โกโร่ซ่อนอยู่ โกโร่จะชูป้าย 1,000 คะแนน', clips.goroSign]
  ],
  meowky: [
    ['เดิน', 0, 'เหมียวกี้สลับเท้าสองท่า เวลาหยุดจะค้างภาพเดินไว้'],
    ['ลอยตัว', 4, 'ใช้ทั้งตอนตกลงปล่องและตอนเด้งขึ้นจากแทรมโปลีน'],
    ['กระโดดออกข้าง', 7, 'ใช้ตอนกระโดดเข้าและออกจากปล่อง รวมถึงฉากแนะนำตัว'],
    ['โดนกระแทก', 6, 'โดนประตูชนแล้วนอนหงายประมาณ 3 วินาที ก่อนกะพริบและฟื้น']
  ],
  gosenzo: [
    ['หมุนตามพื้น', 0, 'เหรียญหมุนรอบแกนตั้งขณะไล่ตาม Mappy บนพื้น'],
    ['พลิกกลางอากาศ', 4, 'เหรียญพลิกสลับด้านกว้างกับขอบบางตอนตกและเด้งขึ้นในปล่อง'],
    ['กระโดดออกข้าง', 7, 'เหรียญเอียงค้างขณะกระโดดเข้าและออกจากปล่อง']
  ]
}

// A single still sprite may have an entire animation in the rig. Keep the
// recorded samples intact so switching back always shows the original pose.
const animationSteps = {
  mappy:mappySteps(clips.mappy),
  goro:goroSteps(clips.goro),
  meowky:clips.meowky.map(samples => samples.length)
}
const characters = [
  ['Mappy', 20, 7, 'M'], ['Goro', 13, 8, 'G'], ['Meowky', 11, 7, 'MK'], ['Gosenzo', 8, 0, 'GS']
].map(([name, count, portrait, prefix]) => {
  const key = name.toLowerCase()
  const png = readFileSync('assets/local/reference/sprites/' + key + '.png')
  assert(png.readUInt32BE(16) === count * 16 && png.readUInt32BE(20) === 16, 'Check ' + key)
  const entries = library[key]
  assert(entries.length > 0 && entries.length === clips[key].length, 'Check pose count for '+name)
  const poses = entries.map(([label, thumbnail, note, sign], i) => {
    const samples = clips[key][i]
    const code = prefix + String(i+1).padStart(2,'0')
    assert(samples.length && samples.includes(thumbnail), 'Check thumbnail for '+code)
    for (const frame of samples) assert(Number.isInteger(frame) && frame >= 0 && frame < count)
    const modelSteps = animationSteps[key]?.[i]
    return {name:label, code, thumbnail, note, samples, sign, modelSteps}
  })
  return {name, key, portrait, poses, url:'data:image/png;base64,' + png.toString('base64')}
})

// Embed the exact GLB used by each renderer, also available for download.
for (const c of characters) {
  execFileSync(process.execPath, ['tools/'+c.key+'-3d/build.mjs'], {stdio:'inherit'})
  const glb = readFileSync('build/web-preview/'+c.key+'/'+c.key+'.glb')
  c.glb = 'data:model/gltf-binary;base64,'+glb.toString('base64')
}
const renderers = buildSync({
  entryPoints:['tools/acts/models.js'], bundle:true, write:false,
  format:'iife', globalName:'ActModels', minify:true, target:'es2020',
  banner:{js:'/*!\n'+read('../../node_modules/three/LICENSE')+'*/'}
})
const html = read('index.html')
  .replace('/* MODELS */', () => renderers.outputFiles[0].text)
  .replace('/* STYLE */', () => read('style.css'))
  .replace('/* DATA */', () => JSON.stringify({characters, stepMs:clips.stepMs}))
  .replace('/* PLAYER */', () => read('player.js'))
const out = 'build/web-preview/acts'
mkdirSync(out, {recursive:true})
writeFileSync(out + '/index.html', html)
console.log(out + '/index.html')
