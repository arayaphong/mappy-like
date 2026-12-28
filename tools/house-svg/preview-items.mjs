// Build a self-contained comparison using the local rip and Defold's SVG rasterizer.
import { readFileSync, writeFileSync, mkdirSync, readdirSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
import { execFileSync } from 'node:child_process'
import { Resvg } from '@resvg/resvg-js'

process.chdir(fileURLToPath(new URL('.', import.meta.url)))
const out = '../../build/web-preview'
mkdirSync(out, { recursive: true })
const uri = (mime, buffer) => 'data:image/' + mime + ';base64,' + buffer.toString('base64')
const sheet = readFileSync('../../assets/local/reference/sprites/items.png')
if (sheet.readUInt32BE(16) !== 80 || sheet.readUInt32BE(20) !== 16) throw Error('Expected 5 items at 16×16')
const items = '../../assets/svg/items/'
const files = readdirSync(items).filter(f => f.endsWith('.svg')).sort()
if (files.length !== 5) throw Error('Expected SVG013–017')
const cards = files.map((file, i) => {
  const id = 'SVG0' + (13 + i)
  if (!file.startsWith(id + '-')) throw Error('Missing ' + id)
  const source = readFileSync(items + file)
  const title = source.toString().match(/<title>(.+?)<\/title>/)[1]
  const raster = new Resvg(source).render()
  if (raster.width !== 16 || raster.height !== 16) throw Error(file)
  const svg = uri('svg+xml', source)
  const small = uri('png', raster.asPng())
  const original = '<span class="crop"><img alt="ต้นฉบับ '+title+'" style="left:-'+i*100+'%" src="'+uri('png',sheet)+'"></span>'
  return `<article>
    <header><code>${id}</code><strong>${(i+1)*100} PTS</strong></header>
    <h2>${title}</h2>
    <div class="pair">
      <figure><figcaption>ต้นฉบับ</figcaption>${original}</figure>
      <figure><figcaption>SVG</figcaption><img class="vector" alt="${title}" src="${svg}"><img class="raster" alt="${title} 16×16" src="${small}"></figure>
    </div>
    <footer>${original}<span>→</span><img alt="${title} 16×16" src="${small}"><a download="${file}" href="${svg}">↓ SVG</a></footer>
  </article>`
})
writeFileSync(out+'/items.html', readFileSync('items.html','utf8').replace('<!-- items -->',cards.join('\n')))
const zip = out+'/items-svg.zip'
execFileSync('zip',['-qj','-FS',zip,...files.map(f=>items+f)])
