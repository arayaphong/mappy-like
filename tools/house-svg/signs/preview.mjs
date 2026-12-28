// Render the six sign studies and place them over reference frames from Defold.
import { execFileSync } from 'node:child_process'
import { copyFileSync, mkdirSync, readFileSync, writeFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { Resvg } from '@resvg/resvg-js'

process.chdir(fileURLToPath(new URL('.', import.meta.url)))
const root = '../../..'
const out = root + '/build/web-preview/signs'
mkdirSync(out, {recursive:true})
const files = []
for (const [id, name, width] of [['SVG032','game_over',32], ['SVG033','hurry',96]]) {
  const original = readFileSync(root+'/assets/local/reference/ui/'+name+'.png')
  if (original.readUInt32BE(16)!==width || original.readUInt32BE(20)!==16) throw Error('Check '+name)
  writeFileSync(out+'/'+id+'.png', original)
  for (const type of ['A','B','C']) {
    const base = id+'-'+type
    const file = base+'.svg'
    const source = base === 'SVG032-A' || base === 'SVG033-B' ? root+'/assets/svg/signs/'+file : file
    const rendered = new Resvg(readFileSync(source), {font:{loadSystemFonts:false}}).render()
    if (rendered.width!==width || rendered.height!==16) throw Error('Invalid size for '+file)
    if (width===96) {
      const rgba = rendered.pixels
      for (let y=0;y<16;y++) for (let x=0;x<32;x++) {
        const i = (y*96+x)*4+3
        if (rgba[i]!==rgba[i+128] || rgba[i]!==rgba[i+256]) throw Error('HURRY masks differ in '+file)
      }
    }
    copyFileSync(source,out+'/'+file)
    writeFileSync(out+'/'+base+'.png',rendered.asPng())
    files.push(source)
  }
}
// Use the frozen playfield one step before the banner enters.
for (const [name,step] of [['reset',3400], ['hurry',1039]]) {
  const args = name==='reset' ? [] : ['--case',name]
  execFileSync('python3',['tools/defold/still-diff.py',...args,'--steps',String(step),
    '--out','build/sign-stills'], {cwd:root,stdio:'inherit'})
  copyFileSync(root+'/build/sign-stills/defold-'+name+'-'+step+'.png',out+'/'+name+'.png')
}
execFileSync('zip',['-qj','-FS',out+'/SVG032-033.zip',...files])
copyFileSync('index.html',out+'/index.html')
