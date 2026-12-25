import * as T from 'three'
const renderer = new T.WebGLRenderer({canvas:document.getElementById('view'), antialias:true, alpha:true})
renderer.shadowMap.enabled = true
renderer.shadowMap.type = T.PCFSoftShadowMap
const scene = new T.Scene(), camera = new T.OrthographicCamera()
const sign = new T.Group()
sign.name = 'MAPPY'
scene.add(sign)
// Closed polylines, with clockwise counters punched through every layer.
const M = [[0,0],[0,9.3],[.7,10],[3,10],[5,6.1],[7,10],[9.3,10],[10,9.3],[10,0],[7.1,0],[7.1,5.3],[5.5,2.6],[4.5,2.6],[2.9,5.3],[2.9,0]]
const A = [[0,0],[2.9,9.4],[3.7,10],[6.5,10],[7.3,9.4],[10.2,0],[7.1,0],[6.6,1.9],[3.5,1.9],[3,0]]
const P = [[0,0],[0,10],[6.3,10],[8.4,8.1],[8.4,4.8],[6.4,2.9],[3,2.9],[3,0]]
const Y = [[0,10],[3.3,10],[5,6.5],[6.7,10],[10,10],[6.5,3.8],[6.5,0],[3.5,0],[3.5,3.8]]
const triangle = [[4,4.1],[5.1,8],[6.1,4.1]]
const slot = [[3,5.3],[5,5.3],[5.6,5.9],[5.6,7],[5,7.6],[3,7.6]]
const colors = [0xff234d,0xff850d,0xffdc1a,0x0bf2a0,0x2686ff]
const faces=[], rims=[]
const metal = (color,metalness,roughness) => new T.MeshStandardMaterial({color,metalness,roughness})
const casing=metal(0x414765,.65,.29), silver=metal(0xbecdea,.65,.22), trim=metal(0x10142b,.42,.29)
const points = list => list.map(([x,y])=>new T.Vector2(x+.14*(y-5),y-5))
;[M,A,P,P,Y].forEach((outline,i)=>{
  const shape=new T.Shape(points(outline))
  const hole=[null,triangle,slot,slot,null][i]
  if(hole) shape.holes.push(new T.Path(points(hole)))
  const letter=new T.Group()
  letter.name='MAPPY'[i]+(i+1)
  letter.position.set([-25.2,-14.2,-3,6.45,15.3][i],[-.55,0,.35,.23,-.25][i],0)
  sign.add(letter)
  const face=metal(colors[i],.18,.28), rim=metal(colors[i],.15,.24)
  face.emissive.setHex(colors[i]); rim.emissive.setHex(colors[i])
  faces.push(face); rims.push(rim)
  function plate(name,z,depth,bevel,material) {
    const geo=new T.ExtrudeGeometry(shape,{depth,bevelThickness:bevel,bevelSize:bevel,bevelSegments:3})
    const mesh=new T.Mesh(geo,material)
    mesh.position.z=z
    mesh.name=name
    mesh.castShadow=mesh.receiveShadow=true
    letter.add(mesh)
  }
  plate('Housing',-1.55,1.55,.35,casing)
  plate('Light strip',-.92,.34,.39,rim)
  plate('Chrome',.12,.24,.34,silver)
  plate('Gasket',.54,.17,.20,trim)
  plate('Lens',.99,.25,.14,face)
})
scene.background=new T.Color(0x000000)
const wall=new T.Mesh(new T.PlaneGeometry(250,140),new T.ShadowMaterial({color:0x888888}))
wall.position.z=-3.25;wall.receiveShadow=true;scene.add(wall)
scene.add(new T.HemisphereLight(0xddeaff,0x9676ff,.63))
const key=new T.DirectionalLight(0xfff4dd,2.45)
key.castShadow=true
key.shadow.mapSize.set(2048,2048)
Object.assign(key.shadow.camera,{left:-34,right:34,bottom:-24,top:24,near:1,far:160})
key.shadow.camera.updateProjectionMatrix()
key.shadow.normalBias=.028
key.shadow.bias=-.00018
scene.add(key)
const glint=new T.PointLight(0xfff9df,300,55,2)
scene.add(glint)
const fill=new T.DirectionalLight(0x7495ff,1.1)
fill.position.set(2,-3,-1);scene.add(fill)
export { renderer, scene, camera, sign, key, glint, faces, rims }
