'use strict'
const byId = id => document.getElementById(id)
const data = JSON.parse(byId('frames').textContent)
const {width, height, block, cols, track, ms, first} = data
const count = track.length
const clamp = (x, max) => Math.max(0, Math.min(x, max))

// The encoder visits both takes of a step in sequence. Copy the small cell
// index after each delta so that scrubbing never requires decoding earlier frames.
const cells = new Uint32Array(width * height / (block * block))
const frames = data.changes.map(pair => pair.map(delta => {
  for (let i = 0; i < delta.length; i += 2) cells[delta[i]] = delta[i+1]
  return cells.slice()
}))

// Match screen.fp at the recording resolution. Block boundaries are always
// multiples of four, so a column has the same phase everywhere it is reused.
function monitorSheet(image) {
  const canvas = document.createElement('canvas')
  canvas.width = image.width
  canvas.height = image.height
  const ctx = canvas.getContext('2d', {willReadFrequently: true})
  ctx.drawImage(image, 0, 0)
  const pixels = ctx.getImageData(0, 0, canvas.width, canvas.height)
  const wave = Math.sin(Math.PI/4) / (Math.PI/4)
  const tables = Array.from({length: 4}, (_, x) => {
    const line = 1 - .375 * (1 + wave * Math.cos(Math.PI * (x + .5) / 2))
    const gain = (line * 1.4) ** (1 / 2.2)
    return Uint8ClampedArray.from({length: 256}, (_, n) => n * gain)
  })
  const rgb = pixels.data
  for (let i = 0; i < rgb.length; i += 4) {
    const table = tables[(i / 4) % 4]
    for (let c = i; c < i+3; c++) rgb[c] = table[rgb[c]]
  }
  ctx.putImageData(pixels, 0, 0)
  return canvas
}

function draw(canvas, sheets, ids, x, y, w, h) {
  if (canvas.width !== w || canvas.height !== h) {
    canvas.width = w
    canvas.height = h
  }
  const ctx = canvas.getContext('2d', {alpha: false})
  for (let row = Math.floor(y/block); row * block < y+h; ++row) {
    for (let col = Math.floor(x/block); col * block < x+w; ++col) {
      const id = ids[row * (width / block) + col]
      const sheet = sheets[Math.floor(id / (cols * cols))]
      ctx.drawImage(sheet, id % cols * block, Math.floor(id/cols) % cols * block, block, block,
                    col * block - x, row * block - y, block, block)
    }
  }
}

async function start() {
  const sheets = await Promise.all(data.sheets.map(async encoded => {
    const image = new Image()
    image.src = 'data:image/webp;base64,' + encoded
    await image.decode()
    return image
  }))
  const params = new URLSearchParams(location.search)
  if (data.mappy) {
    document.querySelector('[data-view=zoom]').textContent = 'ขยายแมปปี้'
    document.querySelector('.meta span').textContent = 'กดชื่อจังหวะเพื่อหยุดดู · แตะภาพเพื่อเล่นต่อ'
  }
  const views = [...document.querySelectorAll('[data-view]')]
  const chapters = [...document.querySelectorAll('[data-step]')]
  const old = document.querySelector('#old canvas')
  const fixed = document.querySelector('#new canvas')
  const seek = byId('seek')
  const duration = ms * count
  if (data.walk) byId('speed').value = '.5'
  seek.max = count-1
  byId('end').textContent = (duration/1000).toFixed(2) + ' s'
  byId('save').href = location.href.split('?')[0].split('#')[0]
  let mode = 'pair', filtered, monitor = false, loop = true
  let frame = 0, elapsed = 0, last, playing = false, request
  function render() {
    const [x, y, act, phase] = track[frame]
    const [before, after] = frames[frame]
    const source = monitor ? filtered : sheets
    if (mode === 'whole') {
      draw(fixed, source, after, 0, 0, width, height)
    } else {
      // Use the 16x16 game slot, never the visible outline of a pose.
      const left = clamp(4*(x+8) - 80, width-160)
      const top = clamp(4*(y+8) - 48, height-96)
      if (mode === 'pair') draw(old, source, before, left, top, 160, 96)
      draw(fixed, source, after, left, top, 160, 96)
    }
    if (data.mappy) {
      const pose = phase < 26 ? 'ยืนช็อก' : phase < 41 ? 'ทรุดนั่ง' : phase < 167 ? 'นั่งดิ้น' :
                   phase < 206 ? 'หมดแรง' : 'ตาขด'
      byId('act').textContent = act === 6 ? 'M06 · ' + pose : act === 2 ? 'M02 · เดิน' : 'M01 · ยืน'
    } else {
      const down = phase >= 9 ? 'กะพริบ' : first+frame < 1740 ? 'โดนชน' : 'นอนหงาย'
      byId('act').textContent = 'MK0' + act + ' · ' + ['', 'เดิน', 'ลอยตัว', 'กระโดด', down][act]
    }
    byId('time').textContent = (frame * ms / 1000).toFixed(2)
    byId('frame').textContent = String(frame+1).padStart(3,'0') + ' / ' + count
    seek.value = frame
    seek.style.setProperty('--pct', 100 * frame / (count-1) + '%')
    for (const button of chapters) button.setAttribute('aria-current', +button.dataset.step === frame+first)
  }
  function tick(now) {
    if (last != null) elapsed += (now - last) * Number(byId('speed').value)
    last = now
    if (elapsed >= duration && !loop) return jump(count-1)
    elapsed %= duration
    const index = Math.floor(elapsed/ms)
    if (index !== frame) {
      frame = index
      render()
    }
    request = requestAnimationFrame(tick)
  }
  function play(value) {
    cancelAnimationFrame(request)
    playing = value
    last = null
    byId('icon').setAttribute('d', playing ? 'M6 4h4v16H6zM14 4h4v16h-4z' : 'M6 4v16l14-8z')
    document.querySelector('#play span').textContent = playing ? 'หยุด' : 'เล่น'
    if (playing) request = requestAnimationFrame(tick)
  }
  function jump(index, resume = false) {
    frame = clamp(index, count-1)
    elapsed = frame * ms
    render()
    play(resume)
  }
  function toggle() {
    if (!playing && frame === count-1) jump(0, true)
    else play(!playing)
  }
  function changeView(view) {
    mode = view
    byId('studio').dataset.mode = view
    for (const button of views) button.setAttribute('aria-pressed', button.dataset.view === view)
    render()
  }
  for (const button of views) button.onclick = () => changeView(button.dataset.view)
  for (const button of chapters) button.onclick = () => jump(+button.dataset.step - first)
  byId('play').onclick = old.onclick = fixed.onclick = toggle
  byId('restart').onclick = () => jump(0, true)
  byId('prev').onclick = () => jump(frame-1)
  byId('next').onclick = () => jump(frame+1)
  byId('loop').onclick = () => {
    loop = !loop
    byId('loop').setAttribute('aria-pressed', loop)
  }
  byId('monitor').onclick = () => {
    if (!filtered) filtered = sheets.map(monitorSheet)
    monitor = !monitor
    byId('monitor').setAttribute('aria-pressed', monitor)
    render()
  }
  seek.oninput = () => jump(+seek.value)
  document.addEventListener('visibilitychange', () => { last = null })
  document.addEventListener('keydown', e => {
    if (e.altKey || e.ctrlKey || e.metaKey || e.target.matches('select,input')) return
    if (e.key === 'ArrowRight') jump(frame+1)
    else if (e.key === 'ArrowLeft') jump(frame-1)
    else if (e.key === ' ' && !e.target.matches('button')) toggle()
    else if (e.key.toLowerCase() === 'r') jump(0, true)
    else return
    e.preventDefault()
  })
  const view = params.get('view') || (data.mappy ? 'zoom' : 'pair')
  if (views.some(button => button.dataset.view === view)) changeView(view)
  const step = Number(params.get('step'))
  if (Number.isInteger(step) && step >= first && step < first+count) jump(step-first)
  else jump(0, !matchMedia('(prefers-reduced-motion: reduce)').matches)
  byId('status').hidden = true
}
start().catch(error => {
  console.error(error)
  byId('status').textContent = 'เปิดภาพบันทึกไม่ได้ กรุณาลองเปิดไฟล์อีกครั้งในเบราว์เซอร์ที่รองรับ WebP'
})
