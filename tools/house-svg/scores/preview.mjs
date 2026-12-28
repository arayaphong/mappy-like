// Run from any directory. Publish only the comparison inside the local preview tree.
import { execFileSync } from 'node:child_process'
import { mkdirSync, readFileSync, writeFileSync, copyFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { Resvg } from '@resvg/resvg-js'

process.chdir(fileURLToPath(new URL('.', import.meta.url)))
const root = '../../..'
const out = root + '/build/web-preview/scores'
const timing = JSON.parse(execFileSync('luajit', ['tools/house-svg/scores/sample.lua'], { cwd:root }))
mkdirSync(out, { recursive:true })
const names = ['item_scores', 'multipliers', 'wave_scores']
const files = names.map((name, i) => {
  const file = 'SVG0' + (23+i) + '-' + name + '.svg'
  const original = readFileSync(root + '/assets/local/reference/sprites/' + name + '.png')
  const source = root + '/assets/svg/scores/' + file
  const svg = readFileSync(source)
  const raster = new Resvg(svg, {font:{loadSystemFonts:false}}).render()
  const cells = [5, 15, 36][i]
  if (raster.width !== cells*16 || raster.height !== 16 ||
      original.readUInt32BE(16) !== raster.width || original.readUInt32BE(20) !== 16)
    throw Error('Unexpected sheet size for ' + file)
  writeFileSync(out+'/old-'+i+'.png',original)
  writeFileSync(out+'/new-'+i+'.png',raster.asPng())
  copyFileSync(source,out+'/'+file)
  return file
})
execFileSync('zip', ['-qj','-FS',out+'/SVG023-025.zip', ...files.map(f => out + '/' + f)])
writeFileSync(out+'/index.html',readFileSync('index.html','utf8')
  .replace('/* DATA */',JSON.stringify({files,...timing})))
