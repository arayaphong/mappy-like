// Use the 896x1152 Defold title capture behind the 704x192 SVG review layer.
import {readFileSync, writeFileSync, mkdirSync} from 'node:fs'
import {Resvg} from '@resvg/resvg-js'
const root = new URL('../../', import.meta.url)
const file = name => new URL(name, root)
const svg = readFileSync(file('tools/house-svg/SVG018-mappy.svg'))
const png = new Resvg(svg,{fitTo:{mode:'zoom',value:4}}).render()
if (png.width !== 704 || png.height !== 192) throw Error('Expected 704x192')
const backdrop = readFileSync(process.argv[2] || file('build/defold-still/defold-title-starring-600.png'))
if (backdrop.readUInt32BE(16)!==896 || backdrop.readUInt32BE(20)!==1152) throw Error('Expected 896x1152')
const uri = (bytes, mime='png') => 'data:image/'+mime+';base64,'+bytes.toString('base64')
const original = uri(readFileSync(file('assets/local/reference/ui/mappy_logo.png')))
const raster = uri(png.asPng())
const vector = uri(svg,'svg+xml')
mkdirSync(file('build/web-preview/'),{recursive:true})
writeFileSync(file('build/web-preview/logo.html'), `<!doctype html>
<html lang="th"><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>MAPPY · SVG018</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#10121b;color:#f6f5ff;font:16px system-ui,sans-serif}
main{max-width:1150px;padding:4vw 3vw;margin:auto}
header,figcaption,nav{display:flex;justify-content:space-between;align-items:center;gap:12px}
header{padding-bottom:20px;border-bottom:1px solid #32364b}a{color:#ffe179;text-decoration:none;font-weight:bold}
small,b{font:bold 13px monospace;letter-spacing:1px;color:#ffdc68}
h1{margin:4px 0 0;font-size:clamp(21px,3vw,32px)}
section{display:grid;grid-template-columns:1.8fr 1fr;gap:3vw;margin-top:22px}
figure{margin:0 0 20px}figcaption,nav{margin-bottom:9px}span{font-size:13px;color:#b5bbd6}
img{display:block;width:100%}
figure img,.stage{border-radius:10px;background:#000}
.original{image-rendering:pixelated}
.stage{position:relative;overflow:hidden}
.stage::before{content:"";position:absolute;inset:18% 0 54%;background:black}
#logo{position:absolute;top:22.222222%;left:11.160714%;width:78.571429%;background:#000}
button{font:inherit;font-size:14px;padding:7px 13px;border:0;border-radius:6px;color:white;background:#33374b;cursor:pointer}
button[aria-pressed=true]{background:#95ebdd;color:#071521}
aside{text-align:center}
@media(max-width:740px){main{padding:20px 4%}section{grid-template-columns:1fr;gap:0}aside{max-width:400px;width:100%;margin:auto}a{font-size:14px}}
</style>
<main><header><div><small>SVG018 / MAPPY</small><h1>โลโก้หน้าไตเติล</h1></div><a download="SVG018-mappy.svg" href="${vector}">↓ โหลด SVG</a></header>
<section><div>
<figure><figcaption>ต้นฉบับ <span>176 × 48</span></figcaption><img class="original" src="${original}" alt="โลโก้เดิม"></figure>
<figure><figcaption>เวกเตอร์ <span>SVG018</span></figcaption><img src="${vector}" alt="โลโก้เวกเตอร์"></figure>
<figure><figcaption>เมื่อวาดที่ 4× <span>704 × 192</span></figcaption><img src="${raster}" alt="ผลจาก resvg"></figure>
</div><aside><nav>หน้าไตเติล <div><button aria-pressed="false">ต้นฉบับ</button> <button aria-pressed="true">SVG018</button></div></nav>
<div class="stage"><img src="${uri(backdrop)}" alt="ภาพหน้าไตเติล Defold"><img id="logo" src="${raster}" alt="ตัวอย่างโลโก้"></div>
<p><span>ภาพจำลองบนฉากจริง 896 × 1152 ก่อนใส่ Scanline</span></p></aside></section></main>
<script>
const buttons=document.querySelectorAll('button')
buttons.forEach((b,i)=>b.onclick=()=>{
  const logo=document.getElementById('logo')
  logo.classList.toggle('original',!i)
  logo.src=i?'${raster}':'${original}'
  buttons.forEach(el=>el.setAttribute('aria-pressed',String(el===b)))
})
</script></html>`)
