// Model space uses the sprite's units. Y points up, +Z is the muzzle.
// All geometry shares a skin and material. Colour is stored per vertex.
import * as T from 'three'

const {sin, cos, PI} = Math
const tau = 2 * PI
const signed = (x, n) => Math.sign(x) * Math.pow(Math.abs(x), n)
export const vec = (...a) => new T.Vector3(...a)

export function sculpture() {
  const joints = [], rest = new Map()
  const positions = [], colours = [], indices = [], skin = [], weights = []
  function joint(name, parent, x, y, z) {
    const j = new T.Bone()
    j.name = name
    const absolute = vec(x, y, z)
    rest.set(j, absolute)
    j.position.copy(absolute)
    if (parent) {
      parent.add(j)
      j.position.sub(rest.get(parent))
    }
    joints.push(j)
    return j
  }

  function vertex(bone, pos, paint, ao = 1) {
    const i = positions.length / 3
    const colour = new T.Color(paint).multiplyScalar(ao)
    positions.push(...pos)
    colours.push(...colour)
    const [a,b,f] = Array.isArray(bone) ? bone : [bone,bone,0]
    skin.push(f===1 ? 0 : joints.indexOf(a), f ? joints.indexOf(b) : 0, 0, 0)
    weights.push(1-f, f, 0, 0)
    return i
  }

  // Join rings, collapsing both poles to avoid zero-area triangles.
  function surface(cols, rows, sample, closed = true, poles = true) {
    let prev
    for (let j = 0; j <= rows; j++) {
      const pole = poles && (j === 0 || j === rows)
      const ring = Array.from({length:pole ? 1 : cols + (closed ? 0 : 1)},
        (_, i) => vertex(...sample(i/cols,j/rows)))
      if (prev) for(let i = 0; i < cols; i++) {
        const a=prev[i%prev.length], b=prev[(i+1)%prev.length]
        const c=ring[i%ring.length], d=ring[(i+1)%ring.length]
        if (a!==b) indices.push(a,b,c)
        if (c!==d) indices.push(c,b,d)
      }
      prev = ring
    }
  }

  function oval(bone, paint, center, radius, opts = {}) {
    const {turn=[0,0,0],power=1,cols=16,rows=10,shade=.14} = opts
    const q = new T.Quaternion().setFromEuler(new T.Euler(...turn))
    const origin=vec(...center)
    surface(cols,rows,(u,v)=>{
      const a = u*tau, b = (v-.5)*PI
      const r = signed(cos(b),power)
      const pos=vec(radius[0]*r*signed(sin(a),power),radius[1]*signed(sin(b),power),
        radius[2]*r*signed(cos(a),power))
      pos.applyQuaternion(q).add(origin)
      return [bone, pos, paint, 1-shade*(1-v)]
    })
  }

  // Sweep a variable-radius cross section along an arc-length sampled path.
  function tube(bind, paint, points, radius, rows=16, cols=10) {
    const curve=new T.CatmullRomCurve3(points.map(p=>vec(...p)))
    const {normals,binormals}=curve.computeFrenetFrames(rows,false)
    surface(cols,rows,(u,v)=>{
      const k=Math.round(v*rows), a=u*tau
      const r=radius(v)
      const pt=curve.getPointAt(v).addScaledVector(normals[k],r*cos(a))
        .addScaledVector(binormals[k],r*sin(a))
      return [typeof bind==='function'?bind(v):bind,pt,typeof paint==='function'?paint(v):paint]
    })
  }
  function finish(name='Meowky') {
    const g=new T.BufferGeometry()
    g.setIndex(indices)
    g.setAttribute('position',new T.Float32BufferAttribute(positions,3))
    g.setAttribute('color',new T.Float32BufferAttribute(colours,3))
    g.setAttribute('skinIndex',new T.Uint16BufferAttribute(skin,4))
    g.setAttribute('skinWeight',new T.Float32BufferAttribute(weights,4))
    g.computeVertexNormals()
    const mat=new T.MeshStandardMaterial({vertexColors:true,roughness:.64})
    mat.name=name+'Fur'
    const mesh=new T.SkinnedMesh(g,mat)
    mesh.name=name
    mesh.add(joints[0])
    mesh.updateMatrixWorld(true)
    mesh.bind(new T.Skeleton(joints))
    return mesh
  }
  return {joint,oval,tube,surface,finish}
}
