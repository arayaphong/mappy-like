'use strict'
const $ = id => document.getElementById(id)
const {ms, scenes} = JSON.parse($('frames').textContent)
const shots = [...document.querySelectorAll('canvas')]
const tabs = [...document.querySelectorAll('[data-scene]')]
const chapters = {
  walk: [[1862, 'ลงสองเท้า'], [1864, 'ยกเท้า'], [1865, 'ดูระยะไถล'], [1866, 'สลับข้าง']],
  hurry: [[1861, 'ก่อนหยุด'], [1989, 'ก่อนออกตัว'], [1990, 'เริ่มเร่ง'], [1993, 'ก้าวถัดไป']]
}
// Same region on both sides throughout both takes. The 4× floor starts at row 768.
const crop = [700, 688, 192, 96]
let take, scene, index, elapsed, last, playing, request
function enabled(id) {
  return $(id).getAttribute('aria-pressed') === 'true'
}

async function decode(recording) {
  // Each delta starts from the previous image, alternating before and after.
  const {block, width, height, changes, sheets} = recording
  const cells = new Uint32Array(width * height / (block * block))
  recording.frames = changes.map(pair => pair.map(delta => {
    for (let i = 0; i < delta.length; i += 2) cells[delta[i]] = delta[i+1]
    return cells.slice()
  }))
  recording.images = await Promise.all(sheets.map(async encoded => {
    const image = new Image()
    image.src = 'data:image/webp;base64,' + encoded
    await image.decode()
    return image
  }))
}

function draw(canvas, ids) {
  const {block, cols, width, height, images} = take
  const [x,y,w,h] = enabled('whole') ? [0,0,width,height] : crop
  if (canvas.width !== w || canvas.height !== h) {
    canvas.width = w
    canvas.height = h
  }
  const ctx = canvas.getContext('2d', {alpha:false})
  for (let r = Math.floor(y/block); r*block < y+h; ++r) {
    for (let c = Math.floor(x/block); c*block < x+w; ++c) {
      const id = ids[r*(width/block)+c]
      const image = images[Math.floor(id/(cols*cols))]
      ctx.drawImage(image, id%cols*block, Math.floor(id/cols)%cols*block, block, block,
                    c*block-x, r*block-y, block, block)
    }
  }
}

function render() {
  const step = take.steps[index]
  shots.forEach((canvas,i) => draw(canvas, take.frames[index][i]))
  let label = 'เดินปกติ'
  if (scene === 'hurry') {
    if (step >= 1990) label = step === 1990 ? 'เริ่มเร่งหลัง HURRY' : 'เดินเร็วขึ้น'
    else if (step >= 1862) label = step >= 1986 ? 'ใกล้ออกตัว' : 'ป้าย HURRY'
  } else if (step >= 1862 && step <= 1866) {
    label = step === 1866 ? 'ถ่ายน้ำหนัก' : 'ดูเท้าที่แตะพื้น'
  }
  $('act').textContent = label
  $('act').classList.toggle('key', scene === 'walk' ? step >= 1862 && step <= 1866 : step === 1990)
  $('frame').textContent = (index+1) + ' / ' + take.steps.length
  $('step').textContent = 'STEP ' + step
  $('seek').value = index
  $('seek').setAttribute('aria-valuetext', 'จังหวะ ' + step)
  for (const b of $('chapters').children) b.setAttribute('aria-current', +b.dataset.step === step)
}

function tick(now) {
  if (last != null) elapsed += (now-last) * Number($('speed').value)
  last = now
  const duration = ms*take.steps.length
  if (elapsed >= duration && !enabled('loop')) return jump(take.steps.length-1)
  elapsed %= duration
  const next = Math.floor(elapsed/ms)
  if (next !== index) {
    index = next
    render()
  }
  request = requestAnimationFrame(tick)
}

function play(value) {
  cancelAnimationFrame(request)
  playing = value
  last = null
  $('icon').setAttribute('d', playing ? 'M6 4h4v16H6zM14 4h4v16h-4z' : 'M6 4v16l14-8z')
  document.querySelector('#play span').textContent = playing ? 'หยุด' : 'เล่น'
  if (playing) request = requestAnimationFrame(tick)
}

function jump(i, resume = false) {
  index = Math.max(0, Math.min(i, take.steps.length-1))
  elapsed = index*ms
  render()
  play(resume)
}

function toggle() {
  if (!playing && index === take.steps.length-1) jump(0, true)
  else play(!playing)
}

function choose(name, step) {
  scene = name
  take = scenes[name]
  $('seek').max = take.steps.length-1
  $('note').textContent = name === 'walk'
    ? 'เส้นประตรงกับจุดลงเท้าหน้าก่อนแก้ที่เฟรม 1862 ลองเลื่อนทีละเฟรมถึง 1866 แล้วดูว่าเท้าเลื่อนจากเส้นไปแค่ไหน'
    : 'ตั้งให้ป้าย HURRY ขึ้นขณะเดิน ข้ามช่วงหยุดนิ่ง 1866–1985 กด “ก่อนออกตัว” แล้วเลื่อนไปเฟรม 1990 เพื่อดูจังหวะเร่ง'
  for (const tab of tabs) tab.setAttribute('aria-pressed', tab.dataset.scene === name)
  $('chapters').replaceChildren(...chapters[name].map(([step,label]) => {
    const button = document.createElement('button')
    button.dataset.step = step
    button.textContent = label
    button.onclick = () => jump(take.steps.indexOf(step))
    return button
  }))
  const target = take.steps.indexOf(step)
  jump(Math.max(0, target), target < 0 && !matchMedia('(prefers-reduced-motion: reduce)').matches)
}

async function start() {
  await Promise.all(Object.values(scenes).map(decode))
  // In the D053 walk at 1862, the front paw touches columns 782–787.
  $('studio').style.setProperty('--line', (785-crop[0])*100/crop[2]+'%')
  $('studio').classList.add('guide')
  for (const id of ['loop','guide','whole']) $(id).onclick = () => {
    $(id).setAttribute('aria-pressed', !enabled(id))
    $('guide').disabled = enabled('whole')
    $('studio').classList.toggle('whole', enabled('whole'))
    $('studio').classList.toggle('guide', enabled('guide'))
    render()
  }
  $('save').href = location.href.split('?')[0].split('#')[0]
  $('seek').oninput = () => jump(+$('seek').value)
  $('play').onclick = toggle
  for (const canvas of shots) canvas.onclick = toggle
  $('restart').onclick = () => jump(0,true)
  $('prev').onclick = () => jump(index-1)
  $('next').onclick = () => jump(index+1)
  for (const tab of tabs) tab.onclick = () => choose(tab.dataset.scene)
  document.addEventListener('visibilitychange', () => { last = null })
  document.addEventListener('keydown', e => {
    if (e.altKey || e.ctrlKey || e.metaKey || e.target.matches('select,input')) return
    if (e.key === 'ArrowRight') jump(index+1)
    else if (e.key === 'ArrowLeft') jump(index-1)
    else if (e.key === ' ' && !e.target.matches('button')) toggle()
    else if (e.key.toLowerCase() === 'r') jump(0,true)
    else return
    e.preventDefault()
  })
  const params = new URLSearchParams(location.search)
  const step = Number(params.get('step'))
  const hurry = params.get('scene') === 'hurry' || (step >= 1986 && scenes.hurry.steps.includes(step))
  choose(hurry ? 'hurry' : 'walk', step)
  $('status').hidden = true
}
start().catch(error => {
  console.error(error)
  $('status').textContent = 'เปิดภาพบันทึกไม่ได้ กรุณาลองอีกครั้งในเบราว์เซอร์ที่รองรับ WebP'
})
