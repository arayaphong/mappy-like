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
const glb = $('glb'), quality = $('quality')
const params = new URLSearchParams(location.search)
let preferModel = params.get('view') === 'glb'
let resolution = null, wantsPlayback = false
const showingModel = () => !!character?.model && glb.checked && character.model.ready
const animated = pose => !pose.still || (showingModel() && !!pose.modelSteps)
const playable = () => !!current && animated(current)

function updateLink() {
  const hash = '#' + character.key + '-' + current.code.toLowerCase()
  if (location.protocol === 'file:' || location.protocol === 'about:') {
    // An opaque file origin only allows fragment navigation.
    if (location.hash !== hash) location.hash = hash
    return
  }
  const url = new URL(location.href)
  url.hash = hash
  if (glb.checked) url.searchParams.set('view','glb')
  else url.searchParams.delete('view')
  if (glb.checked && quality.value) url.searchParams.set('size', quality.value)
  else url.searchParams.delete('size')
  if (speed !== 1) url.searchParams.set('speed',String(speed))
  else url.searchParams.delete('speed')
  if (location.href !== url.href) history.replaceState(null,'',url)
}

function updateView() {
  const model = character.model
  const active = showingModel()
  $('modelBar').hidden = !model
  $('modelHint').hidden = active
  $('modelTools').hidden = !active
  $('modelHint').textContent = model?.failed ? 'เปิด 3D ไม่ได้ ลองเปิด WebGL' :
    glb.checked ? 'กำลังโหลดโมเดล…' : 'สไปรต์ต้นฉบับ'
  actor.classList.toggle('covered', active)
  if (model) model.canvas.hidden = !active
  $('format').textContent = active ? 'GLB' : 'SPRITE'
  $('size').textContent = active && !resolution ? 'HD' :
    (active ? resolution : [actual.width,actual.height]).join(' × ')+' PX'
  $('native').lastElementChild.textContent = active ? 'สไปรต์' : '1×'
  $('note').textContent = active ? (current.code === 'MK03'
    ? 'ต้นฉบับเป็นภาพนิ่ง โมเดลขยับหูและหางระหว่างกระโดด'
    : current.note+' · ลากโมเดลเพื่อหมุน') : current.note
  character.poses.forEach((pose,i) => {
    if (pose.still && pose.modelSteps)
      buttons[i].querySelector('small').textContent = animated(pose) ? 'เคลื่อนไหว' : 'ภาพนิ่ง'
  })
  $('controls').hidden = !playable()
  if (playable()) $('duration').textContent = (current.duration/1000).toFixed(2)+' s'
  updateLink()
}

// Switching to a still sprite hides the controls and remembers the GLB time.
function switchView() {
  const model = character.model
  glb.disabled = !!model?.failed
  glb.checked = !!model && preferModel && !glb.disabled
  updateView()
  refresh()
  syncPlayback()
  if (glb.checked && !model.ready) {
    const selected = character
    model.load().catch(error => {
      console.warn('Cannot display '+selected.name, error)
      model.failed = true
    }).then(() => {
      if (selected === character && glb.checked) switchView()
    })
  }
}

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
  actual.getContext('2d').clearRect(0,0,actual.width,actual.height)
  if (!character) return
  const size = actual.width
  const scale = Math.max(1, Math.min(14, Math.floor(Math.min(w-42, h-56)/size)))
  const tick = Math.floor(time/source.stepMs)
  const pose = current.samples[Math.min(tick, current.samples.length-1)]
  const flip = !current.sign && right
  const left = Math.round((w - size*scale)/2)
  const top = Math.round((h - size*scale)/2)
  if (showingModel()) {
    character.model.draw({index, time, duration:current.duration, stepMs:source.stepMs, right:flip},
      size*scale, resolution)
    $('scale').textContent = resolution ? resolution.join(' × ') : '3D'
  } else {
    actor.getContext('2d').clearRect(0,0,w,h)
    paint(actor, character.image, pose, current.sign, flip, left, top, scale)
    $('scale').textContent = scale+'×'
  }
  paint(actual, character.image, pose, current.sign, flip, 0, 0, 1)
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

function syncPlayback() {
  // Preserve the requested time through the first GLB load and draw.
  const loading = glb.checked && !showingModel()
  const on = wantsPlayback && playable() && !loading
  if (on && !animation) {
    lastTime = performance.now()
    animation = requestAnimationFrame(frame)
  } else if (!on && animation) {
    cancelAnimationFrame(animation)
    animation = 0
  }
  player.classList.toggle('playing', on)
  $('status').textContent = loading?'กำลังโหลด':on?'กำลังเล่น':playable()?'หยุดอยู่':'ภาพนิ่ง'
  $('play').title = on?'หยุดชั่วคราว':'เล่น'
  $('play').setAttribute('aria-label',$('play').title)
}
function pause() {
  wantsPlayback = false
  syncPlayback()
}
function play(restart = false) {
  if (!playable()) return
  if (restart || time >= current.duration) time = 0
  refresh()
  wantsPlayback = true
  syncPlayback()
}

function buildPoses(c, tab) {
  c.selected = 0
  c.buttons = c.poses.map((pose, i) => {
    pose.duration = (pose.modelSteps ?? pose.samples.length) * source.stepMs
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
    if (character?.model) character.model.canvas.hidden = true
    character = characters[tab]
    buttons = character.buttons
    const link = $('saveModel')
    if (character.glb) {
      link.href = character.glb
      link.download = character.key+'.glb'
      link.title = 'ดาวน์โหลดโมเดล '+character.name+' (GLB)'
      link.setAttribute('aria-label',link.title)
    } else link.removeAttribute('href')
    $('poses').replaceChildren(...buttons)
    $('heading').textContent = buttons.length+' ท่าหลัก'
  }
  character.selected = index = i
  current = character.poses[index]
  actual.width = actual.height = current.size
  character.model?.reset()
  wantsPlayback = !reducedMotion.matches
  time = 0
  document.title = character.name + ' · ' + current.name + ' | Act Lab'
  tabs.forEach((button,j) => {
    button.setAttribute('aria-selected',tab === j)
    button.tabIndex = tab === j ? 0 : -1
  })
  $('lab').setAttribute('aria-labelledby',tabs[tab].id)
  $('direction').hidden = !!current.sign
  buttons.forEach((b,j) => press(b,j === index))
  $('number').textContent = current.code
  $('name').textContent = current.name
  actor.setAttribute('aria-label', current.name+' · '+current.note)
  switchView()
  if (player.getBoundingClientRect().bottom < 100) player.scrollIntoView({block:'start'})
}

function restore() {
  const [key,id] = location.hash.slice(1).toLowerCase().split('-')
  const tab = Math.max(0, characters.findIndex(c => c.key === key))
  const i = characters[tab].poses.findIndex(p => p.code.toLowerCase() === id)
  if (character !== characters[tab] || index !== i) select(tab, Math.max(0, i))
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
    if (c.glb) {
      c.model = ActModels.create(c, draw)
      button.classList.add('has-model')
    }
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
  if (Array.from(quality.options).some(o => o.value === params.get('size'))) quality.value = params.get('size')
  const setResolution = () => {
    resolution = quality.value ? quality.value.split('x').map(Number) : null
  }
  setResolution()
  glb.onchange = () => {
    preferModel = glb.checked
    switchView()
  }
  quality.onchange = () => {setResolution(); updateView(); draw()}
  $('resetView').onclick = () => {character.model.reset(); draw()}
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
  function setSpeed(b) {
    speed = Number(b.dataset.speed)
    speeds.forEach(other => press(other,other === b))
  }
  const initialSpeed = speeds.find(b => b.dataset.speed === params.get('speed'))
  if (initialSpeed) setSpeed(initialSpeed)
  for (const b of speeds) b.onclick = () => {
    setSpeed(b)
    updateLink()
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
    if (e.altKey || e.ctrlKey || e.metaKey || e.target.closest('input, select, #modelBar')) return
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
