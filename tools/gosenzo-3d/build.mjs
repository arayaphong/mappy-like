// Run npm ci at the repository root first. The comparison page also needs make rip-reference-assets.
import {readFileSync,writeFileSync,mkdirSync} from 'node:fs'
import {execFileSync} from 'node:child_process'
import {fileURLToPath} from 'node:url'
import {positions,normals,uv,indices,texture} from '../../assets/models/gosenzo/coin.mjs'

const views=[], accessors=[], blocks=[]
let offset=0
function add(bytes){
  const idx=views.length
  views.push({buffer:0,byteOffset:offset,byteLength:bytes.length})
  const padding=Buffer.alloc((4-bytes.length%4)%4)
  blocks.push(bytes,padding)
  offset+=bytes.length+padding.length
  return idx
}
function attribute(values,type,n){
  const isIndex=type==='SCALAR'
  const data=isIndex?new Uint16Array(values):new Float32Array(values)
  const a={bufferView:add(Buffer.from(data.buffer)),type,count:data.length/n,componentType:isIndex?5123:5126}
  if(values===positions) {
    a.min=[Infinity,Infinity,Infinity]
    a.max=[-Infinity,-Infinity,-Infinity]
    data.forEach((v,i)=>{
      const j=i%3
      a.min[j]=Math.min(v,a.min[j])
      a.max[j]=Math.max(v,a.max[j])
    })
  }
  return accessors.push(a)-1
}
if(positions.length/3>65535) throw Error('Mesh exceeds uint16 range')
const attributes={POSITION:attribute(positions,'VEC3',3),NORMAL:attribute(normals,'VEC3',3),TEXCOORD_0:attribute(uv,'VEC2',2)}
const primitive={attributes,indices:attribute(indices,'SCALAR',1),material:0}
const image=add(texture)
const gltf={
  asset:{version:'2.0',generator:'Mappy Model Lab'},scene:0,scenes:[{nodes:[0]}],
  nodes:[{mesh:0,name:'Gosenzo'}],meshes:[{primitives:[primitive]}],
  materials:[{name:'Gold and jade enamel',pbrMetallicRoughness:{
    baseColorTexture:{index:0},metallicFactor:.32,roughnessFactor:.34}}],
  textures:[{source:0}],images:[{bufferView:image,mimeType:'image/png'}],
  buffers:[{byteLength:offset}],bufferViews:views,accessors
}
function chunk(data,tag,padding=0){
  const pad=Buffer.alloc((4-data.length%4)%4,padding)
  const header=Buffer.alloc(8)
  header.writeUInt32LE(data.length+pad.length)
  header.write(tag,4)
  return Buffer.concat([header,data,pad])
}
const json=chunk(Buffer.from(JSON.stringify(gltf)),'JSON',32)
const bin=chunk(Buffer.concat(blocks),'BIN\0')
const header=Buffer.alloc(12)
header.write('glTF')
header.writeUInt32LE(2,4)
header.writeUInt32LE(12+json.length+bin.length,8)
const model=Buffer.concat([header,json,bin])
if(process.argv.includes('--defold')){
  // The Defold material binds the same enamel as a separate texture.
  process.stdout.write(JSON.stringify({glb:model.toString('base64'),png:texture.toString('base64')}))
}else{
  process.chdir(fileURLToPath(new URL('../..',import.meta.url)))
  const out='build/web-preview/gosenzo/'
  mkdirSync(out,{recursive:true})
  writeFileSync(out+'gosenzo.glb',model)
  const {stepMs,gosenzo}=JSON.parse(execFileSync('luajit',['tools/acts/sample.lua'],{encoding:'utf8'}))
  const sprite=readFileSync('assets/local/reference/sprites/gosenzo.png').toString('base64')
  const data={stepMs,gosenzo,sprite:'data:image/png;base64,'+sprite}
  const read=name=>readFileSync('tools/gosenzo-3d/'+name,'utf8')
  const html=read('index.html').replace('/* STYLE */',()=>read('style.css'))
    .replace('/* DATA */',()=>JSON.stringify(data))
    .replace('/* RENDERER */',()=>read('renderer.js'))
    .replace('/* PREVIEW */',()=>read('preview.js'))
  writeFileSync(out+'index.html',html)
  console.log(out,'triangles',indices.length/3,'GLB bytes',model.length)
}
