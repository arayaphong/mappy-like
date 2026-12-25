const $ = id => document.getElementById(id)
const pressed = button => button.getAttribute('aria-pressed') === 'true'
const press = (button, state) => button.setAttribute('aria-pressed',state)
const characters = source.characters
const tabs = []
let buttons = []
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

// The score sign includes the raised paw. Keep its lettering upright and
// composite it behind Goro in the same order as the game.
function paint(canvas, image, frame, sign, flip, x, y, scale) {
  if (sign) {
    sprite(canvas, image, sign.frame, false, x, y, scale)
    x -= sign.dx * scale
    y -= sign.dy * scale
  }
  sprite(canvas, image, frame, flip, x, y, scale)
}

function draw() {
  const w = actor.width, h = actor.height
  actor.getContext('2d').clearRect(0,0,w,h)
  actual.getContext('2d').clearRect(0,0,actual.width,actual.height)
  if (!character) return
  const size = actual.width
  const scale = Math.max(1, Math.min(14, Math.floor(Math.min(w-42, h-56)/size)))
  const tick = Math.floor(time/source.stepMs)
  const pose = current ? current.samples[Math.min(tick, current.samples.length-1)] : character.portrait
  const flip = !!current && !current.sign && right
  const left = Math.round((w - size*scale)/2)
  const top = Math.round((h - size*scale)/2)
  paint(actor, character.image, pose, current?.sign, flip, left, top, scale)
  paint(actual, character.image, pose, current?.sign, flip, 0, 0, 1)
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

function buildPoses(c, tab) {
  c.selected = 0
  c.buttons = c.poses.map((pose, i) => {
    pose.duration = pose.samples.length * source.stepMs
    pose.still = pose.samples.every(id => id === pose.samples[0])
    pose.size = pose.sign ? 24 : 16
    const b = document.createElement('button')
    b.className = 'pose'
    b.dataset.pose = pose.code
    b.innerHTML = '<canvas></canvas><span><b>'+pose.code+'</b>'+
      '<strong>'+pose.name+'</strong><small>'+(pose.still?'ภาพนิ่ง':'เคลื่อนไหว')+'</small></span>'
    const canvas = b.firstChild
    canvas.width = canvas.height = pose.size
    paint(canvas, c.image, pose.thumbnail, pose.sign, false, 0, 0, 1)
    b.onclick = () => select(tab, i)
    return b
  })
}

function select(tab, i = characters[tab].selected) {
  pause()
  if (character !== characters[tab]) {
    character = characters[tab]
    buttons = character.buttons
    $('poses').replaceChildren(...buttons)
    $('heading').textContent = buttons.length+' ท่าหลัก'
  }
  character.selected = index = i
  current = character.poses[index]
  actual.width = actual.height = current?.size || 16
  $('size').textContent = actual.width+' × '+actual.height+' PX'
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
  $('heading').hidden = $('poses').hidden = !current
  $('direction').hidden = !current || !!current.sign
  $('waiting').hidden = !!current
  $('waiting').textContent = 'ยังไม่ได้กำหนดท่าของ '+character.name
  buttons.forEach((b,j) => press(b,j === index))
  $('number').textContent = current?.code || 'SPRITE'
  $('name').textContent = current?.name || character.name
  $('note').textContent = current?.note || 'ภาพต้นฉบับของ '+character.name+' · เลือกแท็บ Mappy หรือ Goro เพื่อทดสอบท่า'
  $('actor').setAttribute('aria-label', $('name').textContent+' · '+$('note').textContent)
  $('controls').hidden = !playable()
  if (playable()) $('duration').textContent = (current.duration/1000).toFixed(2)+' s'
  if (playable() && !reducedMotion.matches) play(true)
  else {setPlaying(false);refresh()}
  if (player.getBoundingClientRect().bottom < 100) player.scrollIntoView({block:'start'})
}

function restore() {
  const [key,id] = location.hash.slice(1).toLowerCase().split('-')
  const tab = Math.max(0, characters.findIndex(c => c.key === key))
  const i = characters[tab].poses.findIndex(p => p.code.toLowerCase() === id)
  select(tab, Math.max(0, i))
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
    buildPoses(c,i)
  })
  for (const button of $('direction').children) button.onclick = () => {
    right = button.id === 'right'
    press($('left'), !right)
    press($('right'), right)
    draw()
  }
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
