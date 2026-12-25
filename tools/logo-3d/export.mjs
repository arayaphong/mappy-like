// Run after npm ci in tools/logo-3d. The normal Defold build uses the committed GLB.
import {mkdirSync,writeFileSync} from 'node:fs'
import {mergeGeometries,mergeVertices} from 'three/addons/utils/BufferGeometryUtils.js'
import {sign,faces,rims} from './geometry.mjs'

// Bake all transforms and collapse the 25 parts into one indexed primitive.
// TEXCOORD_0.x encodes the material slot plus 0.5. The constant V survives a flip.
const parts=[]
sign.updateMatrixWorld()
sign.traverse(part=>{
  if(!part.isMesh) return
  const slot={Housing:0,Chrome:1,Gasket:2}[part.name]
  const face=faces.indexOf(part.material), rim=rims.indexOf(part.material)
  const id=face>=0 ? 3+face : rim>=0 ? 8+rim : slot
  if(id===undefined) throw Error('Unknown sign plate: '+part.name)
  const geometry=part.geometry.clone().applyMatrix4(part.matrixWorld)
  const uv=geometry.getAttribute('uv')
  for(let i=0;i<uv.count;i++) uv.setXY(i,id+.5,.5)
  parts.push(geometry)
})
const mesh=mergeVertices(mergeGeometries(parts),1e-7)
if(!(mesh.index.array instanceof Uint16Array)) throw Error('Expected 16-bit sign indices')

// Emit the same short GLB layout as defold/doors, without browser APIs or textures.
const bufferViews=[],accessors=[],chunks=[]
let byteLength=0
function accessor(attribute,type) {
  const {array,count,itemSize}=attribute
  const index=accessors.length
  const min=Array(itemSize).fill(Infinity), max=Array(itemSize).fill(-Infinity)
  for(let i=0;i<array.length;i++){
    const k=i%itemSize
    min[k]=Math.min(min[k],array[i])
    max[k]=Math.max(max[k],array[i])
  }
  accessors.push({bufferView:index,componentType:array instanceof Uint16Array ? 5123 : 5126,type,count,min,max})
  bufferViews.push({buffer:0,byteOffset:byteLength,byteLength:array.byteLength})
  chunks.push(Buffer.from(array.buffer,array.byteOffset,array.byteLength))
  byteLength+=array.byteLength
  return index
}
const attributes={
  POSITION:accessor(mesh.getAttribute('position'),'VEC3'),
  NORMAL:accessor(mesh.getAttribute('normal'),'VEC3'),
  TEXCOORD_0:accessor(mesh.getAttribute('uv'),'VEC2')
}
const indices=accessor(mesh.index,'SCALAR')
const gltf={
  asset:{version:'2.0'},scene:0,scenes:[{nodes:[0]}],nodes:[{mesh:0}],
  meshes:[{primitives:[{attributes,indices,material:0}]}],materials:[{name:'sign'}],
  buffers:[{byteLength}],bufferViews,accessors
}
function chunk(data,tag,padding=0){
  const pad=Buffer.alloc((4-data.length%4)%4,padding)
  const header=Buffer.alloc(8)
  header.writeUInt32LE(data.length+pad.length)
  header.write(tag,4)
  return Buffer.concat([header,data,pad])
}
const json=chunk(Buffer.from(JSON.stringify(gltf)),'JSON',32)
const bin=chunk(Buffer.concat(chunks),'BIN\0')
const header=Buffer.alloc(12)
header.write('glTF')
header.writeUInt32LE(2,4)
header.writeUInt32LE(12+json.length+bin.length,8)
const out=new URL('../../build/logo-3d/',import.meta.url)
mkdirSync(out,{recursive:true})
writeFileSync(new URL('sign.glb',out),Buffer.concat([header,json,bin]))
console.log('sign.glb:',mesh.attributes.position.count,'vertices,',mesh.index.count/3,'triangles')
