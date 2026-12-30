// Both standalone viewers and Act Lab use the same lights, shaders and motion.
import {createMappy,createGoro,createMeowky} from '../meowky-3d/renderer.js'
import {createGosenzo} from '../gosenzo-3d/renderer.js'

const factories = {mappy:createMappy, goro:createGoro, meowky:createMeowky, gosenzo:createGosenzo}

// A file viewer may forbid fetch, even for data inside the page itself.
function embedded(url) {
  return Uint8Array.from(atob(url.slice(url.indexOf(',')+1)), c => c.charCodeAt(0)).buffer
}

export function create(character, redraw) {
  const canvas = document.getElementById('model-'+character.key)
  let yaw = 0, pitch = 0, drag
  let loading, render, lastExtent, lastResolution
  // Each model owns one context. Only initialise it on the first request.
  function load() {
    if (!loading) {
      loading = factories[character.key](canvas, embedded(character.glb)).then(draw => {
        render = draw
      })
    }
    return loading
  }
  function reset() {
    yaw = pitch = 0
    drag = null
  }
  canvas.onpointerdown = e => {
    if (!e.isPrimary || e.button !== 0) return
    canvas.setPointerCapture(e.pointerId)
    drag = {x:e.clientX, y:e.clientY, yaw, pitch}
  }
  canvas.onpointermove = e => {
    if (!drag || !canvas.hasPointerCapture(e.pointerId)) return
    const {width,height} = canvas.getBoundingClientRect()
    yaw = drag.yaw + (e.clientX-drag.x)*2*Math.PI/width
    pitch = Math.max(-Math.PI/2, Math.min(Math.PI/2, drag.pitch + (e.clientY-drag.y)*Math.PI/height))
    redraw()
  }
  canvas.onlostpointercapture = () => { drag = null }
  function draw(frame, extent, resolution) {
    if (extent !== lastExtent || resolution !== lastResolution) {
      const aspect = resolution ? resolution[0]/resolution[1] : 1
      canvas.style.width = extent*aspect+'px'
      canvas.style.height = extent+'px'
      canvas.classList.toggle('pixel', !!resolution)
      lastExtent = extent
      lastResolution = resolution
    }
    render({...frame, yaw, pitch, resolution})
  }
  return {canvas, load, reset, draw, get ready(){ return !!render }}
}
