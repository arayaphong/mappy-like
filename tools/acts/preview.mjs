// Build a portable reference page from the local sprite rips and the Defold Lua actors.
import { execFileSync } from 'node:child_process'
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import assert from 'node:assert/strict'

process.chdir(fileURLToPath(new URL('../..', import.meta.url)))
const read = file => readFileSync('tools/acts/' + file, 'utf8')
const clips = JSON.parse(execFileSync('luajit', ['tools/acts/sample.lua'], {encoding: 'utf8'}))
assert(clips.stepMs > 0 && clips.acts.length === 17)
for (const [i, samples] of clips.acts.entries()) {
  assert(samples.length > 0, 'Empty act ' + (i + 1))
  for (const [pose, x, y, flip] of samples) {
    assert(Number.isInteger(pose) && pose >= 0 && pose < 20)
    assert(Number.isFinite(x) && Number.isFinite(y))
    assert(flip === 0 || flip === 1)
  }
}

const characters = [
  ['Mappy', 20, 7], ['Goro', 13, 8], ['Meowky', 11, 7], ['Gosenzo', 8, 0]
].map(([name, count, portrait]) => {
  const key = name.toLowerCase()
  const png = readFileSync('assets/sprites/' + key + '.png')
  assert(png.readUInt32BE(16) === count * 16 && png.readUInt32BE(20) === 16, 'Check ' + key)
  return {name, key, portrait, url:'data:image/png;base64,' + png.toString('base64')}
})

const html = read('index.html')
  .replace('/* STYLE */', () => read('style.css'))
  .replace('/* DATA */', () => JSON.stringify({characters, ...clips}))
  .replace('/* PLAYER */', () => read('player.js'))
const out = 'build/web-preview/acts'
mkdirSync(out, {recursive:true})
writeFileSync(out + '/index.html', html)
console.log(out + '/index.html')
