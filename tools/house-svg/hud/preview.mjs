// Build the review page only. All artwork stays outside the game atlas.
import {execFileSync} from 'node:child_process'
import {copyFileSync, mkdirSync, readFileSync, writeFileSync} from 'node:fs'
import {fileURLToPath} from 'node:url'
import {Resvg} from '@resvg/resvg-js'

process.chdir(fileURLToPath(new URL('.', import.meta.url)))
const root = '../../..'
const out = root + '/build/web-preview/hud'
const positions = JSON.parse(execFileSync('luajit', ['tools/house-svg/hud/positions.lua'], {cwd:root}))
const symbols = [
  ['life_badge', 'ตราตำรวจ', 'ชีวิตสำรองและตัวชี้เมนู'],
  ['round_rose', 'ลูกโป่งสีแดงลูกเล็ก', 'แทน 1 รอบ'],
  ['round_five', 'ลูกโป่งสีน้ำเงิน', 'แทน 5 รอบ'],
  ['round_ten', 'ปราสาท', 'แทน 10 รอบ'],
  ['music_note', 'โน้ตดนตรี', 'คำใบ้ก่อนเริ่มด่านโบนัส'],
]
const styles = ['A', 'B', 'C']
const files = []
mkdirSync(out, {recursive:true})
const icons = symbols.map(([key, name, note], i) => {
  const id = 'SVG0' + (i+26)
  const width = i === 1 ? 8 : 16
  const original = readFileSync(root+'/assets/local/reference/ui/'+key+'.png')
  if (original.readUInt32BE(16) !== width || original.readUInt32BE(20) !== 16)
    throw Error('Unexpected size for '+key)
  writeFileSync(out+'/'+id+'.png', original)
  for (const style of styles) {
    const base = id+'-'+style
    const file = base+'.svg'
    const source = style === 'B' ? root+'/assets/svg/hud/'+file : file
    const raster = new Resvg(readFileSync(source), {font:{loadSystemFonts:false}}).render()
    if (raster.width !== width || raster.height !== 16) throw Error('Unexpected size for '+file)
    copyFileSync(source, out+'/'+file)
    writeFileSync(out+'/'+base+'.png', raster.asPng())
    files.push(source)
  }
  return {id, key, name, note, width}
})
// The game font works with resvg, but a browser can reject its OS/2 table.
for (const word of ['RESUME', 'BEFORE', 'ENDS']) {
  const color = word === 'RESUME' ? '#ffff00' : '#ffb8de'
  const text = `<svg xmlns="http://www.w3.org/2000/svg" width="${word.length*8}" height="16">
    <text y="12" font-family="Mappy Arcade" font-size="8" fill="${color}">${word}</text>
  </svg>`
  const label = new Resvg(text, {font:{loadSystemFonts:false,fontFiles:[root+'/assets/fonts/mappy.ttf']}})
  if (!(label.getBBox()?.width >= word.length*8-2)) throw Error('Unexpected font metrics for '+word)
  writeFileSync(out+'/'+word+'.png', label.render().asPng())
}
execFileSync('zip', ['-qj','-FS',out+'/SVG026-030.zip', ...files])
writeFileSync(out+'/index.html',readFileSync('index.html','utf8')
  .replace('/* DATA */',JSON.stringify({icons, styles, ...positions})))
