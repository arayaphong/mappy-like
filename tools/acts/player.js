const $ = id => document.getElementById(id)
const pad = n => String(n).padStart(2,'0')
const pressed = button => button.getAttribute('aria-pressed') === 'true'
const press = (button, state) => button.setAttribute('aria-pressed',state)
const characters = source.characters
const poses = [
  ['ยืนเฉย', 1, 'กดซ้ายหรือขวาเพื่อดูท่ายืนทั้งสองด้าน'],
  ['เดิน', 0, 'ลดความเร็วเพื่อดูจังหวะก้าวเท้า'],
  ['ลอยตัว', 4, 'ใช้ท่านี้ทั้งตอนร่วงลงและเด้งขึ้นจากแทรมโปลีน'],
  ['กระโดดออกข้าง', 7, 'ตัวละครค้างท่านี้ระหว่างกระโดดออกข้าง'],
  ['ถูกกระแทก', 6, 'ท่าขณะกระเด็นหลังถูกประตูกระแทก'],
  ['ตกใจจนตาย', 14, 'ต้นฉบับชะงัก หมุนตัว แล้วหยุดนิ่ง']
].map(([name, thumbnail, note], i) => {
  const samples = source.poses[i]
  return {name, thumbnail, note, code:'M'+pad(i+1), samples,
          still:samples.every(id => id === samples[0]), duration:samples.length * source.stepMs}
})
const tabs = [], buttons = []
let right = false
const player = $('player'), actor = $('actor')
const actual = document.querySelector('#native canvas')
const speeds = Array.from($('speeds').children)
const reducedMotion = matchMedia('(prefers-reduced-motion: reduce)')
let character, current, index = 0, time = 0, speed = 1, lastTime = 0, animation = 0
const playable = () => !!current && !current.still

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
  if (!character) return
  const scale = Math.max(1, Math.min(14, Math.floor(Math.min(w-42, h-56)/16)))
  const tick = Math.floor(time/source.stepMs)
  const pose = current ? current.samples[Math.min(tick, current.samples.length-1)] : character.portrait
  const flip = !!current && right
  const left = Math.round(w/2 - 8*scale)
  const top = Math.round(h/2 - 8*scale)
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
    time %= current.duration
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

function buildPoses() {
  poses.forEach((pose, i) => {
    const b = document.createElement('button')
    b.className = 'pose'
    b.dataset.pose = pose.code
    b.innerHTML = '<canvas width="16" height="16"></canvas><span><b>'+pose.code+'</b>'+
      '<strong>'+pose.name+'</strong><small>'+(pose.still?'ภาพนิ่ง':'เคลื่อนไหว')+'</small></span>'
    sprite(b.firstChild, characters[0].image, pose.thumbnail, 0, 0, 0, 1)
    b.onclick = () => select(0, i)
    $('poses').append(b)
    buttons.push(b)
  })
  for (const button of $('direction').children) button.onclick = () => {
    right = button.id === 'right'
    press($('left'), !right)
    press($('right'), right)
    draw()
  }
}

function select(tab, i = index) {
  pause()
  character = characters[tab]
  index = i
  current = tab === 0 ? poses[index] : null
  time = 0
  document.title = character.name + (current ? ' · '+current.name : '') + ' | Act Lab'
  const hash = '#' + character.key + (current ? '-'+current.code.toLowerCase() : '')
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
  $('heading').hidden = $('poses').hidden = $('direction').hidden = !current
  $('waiting').hidden = !!current
  $('waiting').textContent = 'ยังไม่ได้กำหนดท่าของ '+character.name
  buttons.forEach((b,j) => press(b,j === index))
  $('number').textContent = current?.code || 'SPRITE'
  $('name').textContent = current?.name || character.name
  $('note').textContent = current?.note || 'ภาพต้นฉบับของ '+character.name+' · เลือกแท็บ Mappy เพื่อทดสอบท่า'
  $('actor').setAttribute('aria-label', $('name').textContent+' · '+$('note').textContent)
  $('controls').hidden = !playable()
  if (playable()) $('duration').textContent = (current.duration/1000).toFixed(2)+' s'
  if (playable() && !reducedMotion.matches) play(true)
  else {setPlaying(false);refresh()}
  if (player.getBoundingClientRect().bottom < 100) player.scrollIntoView({block:'start'})
}

function restore() {
  const [key,id] = location.hash.slice(1).toLowerCase().split('-')
  const tab = characters.findIndex(c => c.key === key)
  if (tab > 0) return select(tab)
  const i = poses.findIndex(p => p.code.toLowerCase() === id)
  select(0, tab === 0 && i >= 0 ? i : 0)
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
    button.onclick = () => select(i)
    $('tabs').append(button)
    tabs.push(button)
  })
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
  // Space on a focused pose should pause it, not activate the button again on keyup.
  document.addEventListener('keyup',e => {
    if (e.code === 'Space' && playable() && e.target.closest('.pose')) e.preventDefault()
  })
  document.addEventListener('keydown',e => {
    if (e.altKey || e.ctrlKey || e.metaKey || e.target === $('seek')) return
    if (e.code === 'Space' && playable() && !e.target.closest('a,.tools,.transport,.tab')) {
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
      const next = buttons[(index + delta + buttons.length) % buttons.length]
      next.click()
      if (e.target.closest('.pose')) next.focus()
    }
  })
  restore()
}
init()
