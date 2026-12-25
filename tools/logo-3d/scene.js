import * as T from 'three'
import { sign, faces, rims } from './geometry.mjs'
const renderer = new T.WebGLRenderer({canvas:document.getElementById('view'), antialias:true, alpha:true})
renderer.shadowMap.enabled = true
renderer.shadowMap.type = T.PCFSoftShadowMap
const scene = new T.Scene(), camera = new T.OrthographicCamera()
scene.add(sign)
scene.background=new T.Color(0x000000)
const wall=new T.Mesh(new T.PlaneGeometry(250,140),new T.ShadowMaterial({color:0x888888}))
wall.position.z=-3.25;wall.receiveShadow=true;scene.add(wall)
scene.add(new T.HemisphereLight(0xddeaff,0x9676ff,.63))
export { renderer, scene, camera, sign, faces, rims }
