// The coin icons of the three skills for the page, from the art of the game.
import {icon, symbols} from '../../assets/svg/skills.mjs'

const svg = body => 'data:image/svg+xml;base64,' + Buffer.from(`<svg xmlns="http://www.w3.org/2000/svg" width="256" height="256" viewBox="-8 -8 16 16">${body}</svg>`).toString('base64')
export const images = Object.fromEntries(['bomb','run','luck'].flatMap(key =>
  [[key, svg(icon(key))], [key+'-rest', svg(icon(key, true))], [key+'-sign', svg(symbols[key])]]))
