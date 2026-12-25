// The page selects an act and a time. Only the sprite renderer needs a sheet index.
const groups = [
  ['ท่าพื้นฐาน', [
    ['เดินซ้าย', 'เดินไปทางซ้าย · กดปุ่มเป้าเพื่อสลับระหว่างดูท่าอยู่กับที่และดูระยะเดิน'],
    ['เดินขวา', 'เดินไปทางขวา · กดปุ่มเป้าเพื่อสลับระหว่างดูท่าอยู่กับที่และดูระยะเดิน'],
    ['ลอยตัว', 'ช่วงลอยตัวลงในปล่อง ก่อนเท้าแตะแทรมโปลีน'],
    ['สับสนจนตาย', 'ต้นฉบับชะงัก หมุนตัว แล้วหยุดนิ่ง · ใช้อ้างอิงก่อนออกแบบท่ามึนงง'],
    ['ยืนหันซ้าย', 'หยุดเดินแล้วหันซ้ายค้างไว้'],
    ['ยืนหันขวา', 'ใช้ท่ายืนหันขวานี้ตอนมองโกโร่ที่ปลายด่านโบนัส']
  ]],
  ['กระโดดและแทรมโปลีน', [
    ['กระโดดลงปล่อง', 'ก้าวพ้นขอบพื้นทางซ้าย แล้วกระโดดโค้งเข้าสู่กลางปล่อง'],
    ['ย่อรับแรง', 'ช่วงเท้าแตะแทรมโปลีนจนถึงจุดที่ยุบลึกสุดและเริ่มดีดขึ้น'],
    ['พุ่งขึ้น', 'แทรมโปลีนส่งตัวขึ้นตรง ๆ ก่อนเลือกทิศทาง'],
    ['เอียงตัวเลือกทิศ', 'เลือกออกทางขวาระหว่างลอยขึ้น ก่อนถึงระดับพื้น'],
    ['กระโดดออกข้าง', 'พุ่งออกจากปล่องทางขวาไปยังพื้นชั้นถัดไป'],
    ['ลงพื้น', 'ช่วงเปลี่ยนจากท่ากระโดดเป็นท่ายืน · ต้นฉบับยังไม่มีท่างอเข่าแยก'],
    ['ชนเพดาน', 'ลอยขึ้นจนหัวชนเพดาน แล้วเปลี่ยนทิศตกลงมา'],
    ['เด้งกลับจากผนัง', 'พุ่งไปทางซ้ายชนผนัง แล้วเด้งกลับสู่กลางปล่อง']
  ]],
  ['ปฏิกิริยาพิเศษ', [
    ['ประตูกระแทก', 'บานประตูกระแทกให้กระเด็นไปทางขวา แล้วกลับมายืน'],
    ['ตกทะลุ', 'ตัวอย่างตกทะลุแทรมโปลีนที่ขาด · พื้นกับดักใช้ท่าร่วงชุดเดียวกัน'],
    ['เข้าฉากครั้งแรก', 'เดินเข้าจากขวา กระโดด เด้งขึ้น ลงพื้น แล้วหันกลับไปมอง']
  ]],
  ['ท่าใหม่ · รอออกแบบ', [
    ['หันกลับตัว'], ['เปิด / ปิดประตู'], ['ดีใจเมื่อผ่านด่าน']
  ]]
]
const acts = groups.flatMap(([,entries]) => entries).map(([name, note], i) => {
  const samples = source.acts[i]
  if (!samples && note) throw Error('Missing action ' + (i + 1))
  if (!samples) return {name}
  const xs = samples.map(p => p[1]), ys = samples.map(p => p[2])
  const x0 = Math.min(...xs), x1 = Math.max(...xs)
  const y0 = Math.min(...ys), y1 = Math.max(...ys)
  return {name, note, samples, duration:samples.length * source.stepMs,
          cx:(x0 + x1)/2, cy:(y0 + y1)/2, w:16 + x1 - x0, h:16 + y1 - y0}
})
const $ = id => document.getElementById(id)
const pad = n => String(n).padStart(2,'0')
const pressed = button => button.getAttribute('aria-pressed') === 'true'
const press = (button, state) => button.setAttribute('aria-pressed',state)
const characters = source.characters
// Isolate a pose from its displacement. Act 09 has complete rise cycles.
// Take only the impact in Act 15, before the transition back to standing.
const bases = [
  ['ยืนเฉย', [5,6], 5, 1, 'กดซ้ายหรือขวาเพื่อดูท่ายืนทั้งสองด้าน'],
  ['เดิน', [1,2], 1, 0, 'เลือก Act 01 หรือ 02 เพื่อดูระยะเดินในเกม'],
  ['ลอยตัว', [3,8,9,13,16], 9, 4, 'ท่าลอยตัวใช้ร่วมกันทั้งตอนร่วง ยุบตัว ดีดขึ้น และชนเพดาน'],
  ['กระโดดออกข้าง', [7,10,11,12,14], 7, 7, 'เลือก Act 07 เพื่อดูท่านี้ตอนกระโดดลงปล่อง'],
  ['ถูกกระแทก', [15], 15, 6, 'เลือก Act 15 เพื่อดูจังหวะกระเด็นแล้วกลับมายืน'],
  ['ตกใจจนตาย', [4], 4, 14, 'ต้นฉบับชะงัก หมุนตัว แล้วหยุดนิ่ง']
].map(([name, uses, reference, thumbnail, note], i) => {
  let samples = acts[reference-1].samples
  if (reference === 15) samples = samples.filter(([pose]) => pose === thumbnail)
  const still = samples.every(([pose]) => pose === samples[0][0])
  return {name, note, samples, still, uses, thumbnail, code:'M'+pad(i+1),
          duration:samples.length * source.stepMs}
})
const tabs = [], options = [], poses = []
let mode = 'pose', right = false
const player = $('player'), actor = $('actor')
const actual = document.querySelector('#native canvas')
const speeds = Array.from($('speeds').children)
const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)')
let character, current, index = 0, time = 0, speed = 1, lastTime = 0, animation = 0
const playable = () => !!current?.samples && !current.still
const isolated = () => mode === 'pose' && !!current
const baseFor = i => bases.findIndex(b => b.uses.includes(i+1))

function sprite(canvas, image, pose, flip, x, y, scale) {
  const ctx = canvas.getContext('2d')
  ctx.imageSmoothingEnabled = false
  ctx.save()
  ctx.translate(x + (flip ? 16 * scale : 0), y)
  if (flip) ctx.scale(-1,1)
  ctx.drawImage(image, pose * 16, 0, 16, 16, 0, 0, 16 * scale, 16 * scale)
  ctx.restore()
}

function draw() {
  const w = actor.width, h = actor.height
  actor.getContext('2d').clearRect(0,0,w,h)
  actual.getContext('2d').clearRect(0,0,16,16)
  if (!character || (current && !current.samples)) return
  const fixed = !current || isolated() || pressed($('follow'))
  const scale = Math.max(1, Math.min(14, Math.floor(Math.min(
    (w-42)/(fixed?16:current.w), (h-56)/(fixed?16:current.h)
  ))))
  const sample = current ? current.samples[Math.min(current.samples.length - 1, Math.floor(time/source.stepMs))] :
    [character.portrait,0,0,0]
  const [pose, x, y, originalFlip] = sample
  const flip = isolated() ? right : originalFlip
  const left = Math.round(w/2 + ((fixed?0:x-current.cx)-8)*scale)
  const top = Math.round(h/2 + ((fixed?0:y-current.cy)-8)*scale)
  sprite(actor, character.image, pose, flip, left, top, scale)
  sprite(actual, character.image, pose, flip, 0, 0, 1)
  $('scale').textContent = scale+'×'
}

function refresh() {
  if (playable()) {
    const pos = Math.min(time/current.duration, 1)
    $('seek').value = Math.round(pos * 1000)
    $('seek').style.setProperty('--at', pos * 100 + '%')
    $('now').textContent = (pos * current.duration / 1000).toFixed(2)+' s'
    $('seek').setAttribute('aria-valuetext', $('now').textContent)
  }
  draw()
}

function frame(now) {
  time += Math.max(0, now - lastTime) * speed
  lastTime = now
  if (time >= current.duration) {
    if (!pressed($('loop'))) {
      time = current.duration
      pause()
      refresh()
      return
    }
    // A short rest separates replays of quick one-off movements.
    const period = current.duration + (!isolated() && (index >= 6 || index === 2) ? 260 * speed : 0)
    time %= period
  }
  refresh()
  animation = requestAnimationFrame(frame)
}

function setPlaying(on) {
  player.classList.toggle('playing', on)
  $('status').textContent = on?'กำลังเล่น':current?.still?'ภาพนิ่ง':playable()?'หยุดอยู่':'ภาพอ้างอิง'
  $('play').title = on?'หยุดชั่วคราว':'เล่น'
  $('play').setAttribute('aria-label',$('play').title)
}
function pause() {
  cancelAnimationFrame(animation)
  animation = 0
  setPlaying(false)
}
function play(restart = false) {
  if (!playable()) return
  if (restart || time >= current.duration) time = 0
  refresh()
  lastTime = performance.now()
  setPlaying(true)
  if (!animation) animation = requestAnimationFrame(frame)
}

function buildOptions() {
  for (const [heading, entries] of groups) {
    const block = document.createElement('div')
    const label = document.createElement('h3')
    label.textContent = heading
    const buttons = document.createElement('div')
    buttons.className = 'options'
    block.append(label,buttons)
    for (const [name] of entries) {
      const i = options.length
      const button = document.createElement('button')
      button.className = acts[i].samples?'act':'act new'
      button.dataset.act = pad(i+1)
      const number = document.createElement('b')
      number.textContent = pad(i+1)
      button.append(number,name)
      button.onclick = () => select(0, i)
      buttons.append(button)
      options.push(button)
    }
    $('groups').append(block)
  }
}

function buildPoses() {
  bases.forEach((base, i) => {
    const b = document.createElement('button')
    b.className = 'pose'
    b.dataset.pose = base.code
    b.innerHTML = '<canvas width="16" height="16"></canvas><span><b>'+base.code+'</b>'+
      '<strong>'+base.name+'</strong><small>'+(base.still?'ภาพนิ่ง':'เคลื่อนไหว')+'</small></span>'
    sprite(b.firstChild, characters[0].image, base.thumbnail, 0, 0, 0, 1)
    b.onclick = () => select(0, i, 'pose')
    $('poses').append(b)
    poses.push(b)
    for (const id of base.uses) {
      const example = document.createElement('button')
      example.className = 'example'
      example.dataset.base = i
      example.dataset.ref = pad(id)
      example.innerHTML = '<b>'+pad(id)+'</b>'+acts[id-1].name
      example.onclick = () => select(0, id-1, 'example')
      $('examples').append(example)
    }
  })
  $('entry').onclick = () => select(0, 16)
  $('main-poses').onclick = () => {
    if (mode !== 'pose') select(0, Math.max(0,baseFor(index)), 'pose')
  }
  $('all-acts').onclick = () => {
    if (mode !== 'all') select(0, isolated() ? current.uses[0]-1 : index)
  }
  for (const button of $('direction').children) button.onclick = () => {
    right = button.id === 'right'
    press($('left'), !right)
    press($('right'), right)
    draw()
  }
}

function showLibrary(mappy) {
  const grouped = mappy && mode !== 'all'
  $('modes').hidden = !mappy
  press($('main-poses'),grouped)
  press($('all-acts'),!grouped)
  $('core').hidden = !grouped
  $('heading').hidden = grouped
  $('groups').hidden = !mappy || grouped
  $('waiting').hidden = mappy
  $('waiting').textContent = 'ยังไม่ได้กำหนดท่าของ '+character.name
  $('total').textContent = mappy ? '17 ท่าเดิม · 3 ท่าใหม่' : '0 ท่า'
  options.forEach((b,j) => press(b, mappy && !grouped && j === index))
  if (!grouped) return
  const selected = isolated() ? index : baseFor(index)
  poses.forEach((b,j) => press(b,selected === j))
  $('uses').textContent = 'ตัวอย่างในเกมที่ใช้ '+bases[selected].code
  for (const b of $('examples').children) {
    b.hidden = Number(b.dataset.base) !== selected
    press(b,mode === 'example' && Number(b.dataset.ref) === index+1)
  }
}

function select(tab, i, view = 'all') {
  pause()
  character = characters[tab]
  const mappy = tab === 0
  if (mappy) {
    index = i
    mode = view
  }
  current = mappy ? (mode === 'pose' ? bases : acts)[index] : null
  time = 0
  document.title = character.name + (current ? ' · '+current.name : '') + ' | Act Lab'
  const code = isolated() ? current.code.toLowerCase() : (mode === 'example' ? 'act' : '') + pad(index+1)
  const hash = '#' + character.key + (mappy?'-'+code:'')
  if (location.hash !== hash) {
    // Downloaded copies can run in browsers with an opaque file origin.
    if (location.protocol === 'file:') location.hash = hash
    else history.replaceState(null,'',hash)
  }
  tabs.forEach((button,j) => {
    button.setAttribute('aria-selected',tab === j)
    button.tabIndex = tab === j ? 0 : -1
  })
  $('lab').setAttribute('aria-labelledby',tabs[tab].id)
  showLibrary(mappy)
  $('number').textContent = current?.code || (mappy ? 'ACT '+pad(index+1) : 'SPRITE')
  $('name').textContent = current?.name || character.name
  $('note').textContent = mappy ? (current.note || 'ท่าใหม่ · เว้นจอว่างไว้จนกว่าจะออกแบบภาพเคลื่อนไหว') :
    'ภาพต้นฉบับของ '+character.name+' · เลือกแท็บ Mappy เพื่อทดสอบท่า'
  const blank = mappy && !current.samples
  $('stage').classList.toggle('empty',blank)
  $('direction').hidden = !isolated()
  $('follow').hidden = isolated()
  $('controls').hidden = !!current?.still
  $('actor').setAttribute('aria-label', $('name').textContent+' · '+$('note').textContent)
  for (const b of $('controls').querySelectorAll('button,input')) b.disabled = !playable()
  $('grid').disabled = blank
  $('follow').disabled = !playable()
  press($('follow'),mappy && mode === 'all' && index < 2)
  $('duration').textContent = playable() ? (current.duration/1000).toFixed(2)+' s':'—'
  $('now').textContent = '—'
  $('seek').value = 0
  $('seek').style.setProperty('--at','0%')
  $('seek').removeAttribute('aria-valuetext')
  if (playable() && !reducedMotion.matches) play(true)
  else {setPlaying(false);refresh()}
  if (player.getBoundingClientRect().bottom < 100) player.scrollIntoView({block:'start'})
}

function restore() {
  const [key,id] = location.hash.slice(1).toLowerCase().split('-')
  const tab = characters.findIndex(c => c.key === key)
  if (tab > 0) return select(tab,index,mode)
  if (tab === 0 && /^m0[1-6]$/.test(id)) return select(0, Number(id.slice(1))-1, 'pose')
  if (tab === 0 && /^act\d{2}$/.test(id)) {
    const i = Number(id.slice(3))-1
    if (baseFor(i) >= 0) return select(0, i, 'example')
  }
  if (tab === 0 && acts[Number(id)-1]) return select(0, Number(id)-1)
  select(0,0,'pose')
}

async function init() {
  if (location.protocol === 'file:') $('save').hidden = true
  await Promise.all(characters.map(c => {
    c.image = new Image()
    c.image.src = c.url
    return c.image.decode()
  }))
  characters.forEach((c,i) => {
    const button = document.createElement('button')
    button.id = 'tab-'+c.key
    button.className = 'tab'
    button.setAttribute('role','tab')
    button.setAttribute('aria-controls','lab')
    const icon = document.createElement('canvas')
    icon.width = icon.height = 16
    sprite(icon,c.image,c.portrait,0,0,0,1)
    const label = document.createElement('strong')
    label.textContent = c.name
    button.append(icon,label)
    button.onclick = () => select(i,index,mode)
    $('tabs').append(button)
    tabs.push(button)
  })
  buildOptions()
  buildPoses()
  new ResizeObserver(() => {
    actor.width = actor.clientWidth
    actor.height = actor.clientHeight
    draw()
  }).observe(actor)
  document.addEventListener('visibilitychange', () => { lastTime = performance.now() })
  reducedMotion.addEventListener('change', () => { if (reducedMotion.matches) pause() })
  window.addEventListener('hashchange',restore)
  $('grid').onclick = () => press($('grid'),$('stage').classList.toggle('grid'))
  $('follow').onclick = () => {press($('follow'),!pressed($('follow')));draw()}
  $('play').onclick = () => animation ? pause() : play()
  $('restart').onclick = () => play(true)
  $('loop').onclick = () => press($('loop'),!pressed($('loop')))
  for (const b of speeds) b.onclick = () => {
    speed = Number(b.dataset.speed)
    speeds.forEach(other => press(other,other === b))
  }
  $('seek').oninput = () => {
    pause()
    time = Number($('seek').value) * current.duration / 1000
    refresh()
  }
  // Space on a focused act should pause it, not activate the button again on keyup.
  document.addEventListener('keyup',e => {
    if (e.code === 'Space' && playable() && e.target.closest('.act,.pose,.example')) e.preventDefault()
  })
  document.addEventListener('keydown',e => {
    if (e.altKey || e.ctrlKey || e.metaKey || e.target === $('seek')) return
    if (e.code === 'Space' && playable() && !e.target.closest('a,.tools,.transport,.tab,#modes')) {
      e.preventDefault()
      if (!e.repeat) $('play').click()
    }
    if (!['ArrowLeft','ArrowRight'].includes(e.key)) return
    e.preventDefault()
    const delta = e.key === 'ArrowRight' ? 1 : -1
    if (e.target.closest('.tab')) {
      const i = (tabs.indexOf(e.target.closest('.tab')) + delta + tabs.length) % tabs.length
      tabs[i].focus()
      tabs[i].click()
    } else if (current) {
      const buttons = mode === 'all' ? options : poses
      const from = mode === 'example' ? baseFor(index) : index
      const next = buttons[(from + delta + buttons.length) % buttons.length]
      next.click()
      if (e.target.closest('.act,.pose,.example')) next.focus()
    }
  })
  restore()
}
init()
