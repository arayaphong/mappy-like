// The preview reads the same single-mesh GLB offered for download.
// Like the door shader, rotate the points and normals in the vertex stage.
const vertex = `
attribute vec3 position, normal;
attribute vec2 texcoord;
uniform vec3 angles;
uniform vec2 zoom;
varying vec3 n, p, local;
varying vec2 uv;
mat2 spin(float a) {
  float c=cos(a), s=sin(a);
  return mat2(c,s,-s,c);
}
vec3 turn(vec3 v) {
  v.xz=spin(-angles.x)*v.xz;
  v.xy=spin(angles.y)*v.xy;
  v.yz=spin(angles.z)*v.yz;
  return v;
}
void main() {
  n=turn(normal);
  p=turn(position);
  local=position;
  uv=texcoord;
  gl_Position=vec4(zoom*p.xy,-p.z*0.8,1.0);
}`
const fragment = `
precision highp float;
varying vec3 n, p, local;
varying vec2 uv;
float strip(float x, float center, float width) {
  float a=(x-center)/width;
  return exp(-a*a);
}
uniform sampler2D enamel;
uniform float direction, bias;
void main() {
  vec3 N=normalize(n);
  vec3 V=vec3(0.,0.,1.);
  vec3 L=normalize(vec3(-.55,.7,1.));
  vec3 R=reflect(-V,N);
  // Mirror the gaze with the sprite, leaving the brass swatches in place.
  vec2 coord=uv;
  if (direction<0. && uv.x>.05) coord.x=1.-coord.x;
  vec3 ink=texture2D(enamel,coord,bias).rgb;
  float lambert=max(dot(N,L),0.);
  float rim=pow(1.-clamp(N.z,0.,1.),3.);
  float f=R.x-.28*R.y+.25*p.x+.08*p.y;
  float box=strip(f,-.62,.23)+.7*strip(f,.83,.13);
  vec3 color;
  if (uv.x<.05) {
    // Reflections of the softboxes and narrow overhead strip on the brass.
    float t=R.y+.27*R.x+.2*p.y;
    float light=.53+.39*lambert+.13*R.y+.36*box+.34*strip(t,.46,.25)
                -.29*strip(t,-.49,.15)+.27*strip(t,-.87,.14);
    float high=strip(t,.53,.11)+.65*strip(f,-.73,.072)+.42*strip(f,.8,.06);
    if (abs(local.z)<.063 && length(local.xy)>.962) {
      float flute=cos(96.*atan(local.y,local.x));
      light+=.14*flute-.05;
      high+=.18*max(flute,0.);
    }
    color=ink*light+vec3(1.,.92,.62)*(.39*high+.1*rim);
  } else {
    float gloss=pow(max(dot(N,normalize(L+V)),0.),55.);
    float sheen=strip(f+.32*p.y,-.80,.115);
    color=ink*(.79+.26*lambert)+vec3(.91,1.,1.)*(.16*gloss+.06*sheen+.09*rim);
  }
  gl_FragColor=vec4(color,1.);
}`

async function download(url) {
  const response=await fetch(url)
  if (!response.ok) throw Error('Model unavailable')
  return response.arrayBuffer()
}

// The model is a URL, or the bytes of a GLB embedded in the page.
export async function createGosenzo(canvas, model) {
  const gl=canvas.getContext('webgl',{alpha:true,antialias:true,preserveDrawingBuffer:true})
  if (!gl) throw Error('WebGL unavailable')
  const data=model instanceof ArrayBuffer ? model : await download(model)
  const length=new DataView(data).getUint32(12,true)
  const gltf=JSON.parse(new TextDecoder().decode(new Uint8Array(data,20,length)))
  function view(i) {
    const v=gltf.bufferViews[i]
    return new Uint8Array(data,28+length+v.byteOffset,v.byteLength)
  }
  const primitive=gltf.meshes[0].primitives[0]
  const program=gl.createProgram()
  for (const [type,source] of [[gl.VERTEX_SHADER,vertex],[gl.FRAGMENT_SHADER,fragment]]) {
    const shader=gl.createShader(type)
    gl.shaderSource(shader,source)
    gl.compileShader(shader)
    if(!gl.getShaderParameter(shader,gl.COMPILE_STATUS)) throw Error(gl.getShaderInfoLog(shader))
    gl.attachShader(program,shader)
  }
  gl.linkProgram(program)
  if (!gl.getProgramParameter(program,gl.LINK_STATUS)) throw Error(gl.getProgramInfoLog(program))
  gl.useProgram(program)
  for (const [key,name,size] of [['POSITION','position',3],['NORMAL','normal',3],['TEXCOORD_0','texcoord',2]]) {
    const attribute=gltf.accessors[primitive.attributes[key]]
    gl.bindBuffer(gl.ARRAY_BUFFER,gl.createBuffer())
    gl.bufferData(gl.ARRAY_BUFFER,view(attribute.bufferView),gl.STATIC_DRAW)
    const loc=gl.getAttribLocation(program,name)
    gl.enableVertexAttribArray(loc)
    gl.vertexAttribPointer(loc,size,gl.FLOAT,false,0,0)
  }
  const elements=gltf.accessors[primitive.indices]
  gl.bindBuffer(gl.ELEMENT_ARRAY_BUFFER,gl.createBuffer())
  gl.bufferData(gl.ELEMENT_ARRAY_BUFFER,view(elements.bufferView),gl.STATIC_DRAW)
  const image=gltf.images[0]
  const png=new Blob([view(image.bufferView)],{type:image.mimeType})
  const img=new Image()
  img.src=URL.createObjectURL(png)
  try {await img.decode()} finally {URL.revokeObjectURL(img.src)}
  gl.bindTexture(gl.TEXTURE_2D,gl.createTexture())
  gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA,gl.RGBA,gl.UNSIGNED_BYTE,img)
  gl.generateMipmap(gl.TEXTURE_2D)
  gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR_MIPMAP_LINEAR)
  gl.enable(gl.DEPTH_TEST)
  gl.enable(gl.CULL_FACE)
  const angles=gl.getUniformLocation(program,'angles')
  const zoom=gl.getUniformLocation(program,'zoom')
  const bias=gl.getUniformLocation(program,'bias')
  const direction=gl.getUniformLocation(program,'direction')
  const deg=Math.PI/180
  return ({index,time,stepMs=16.5,right,yaw=0,pitch=0,resolution=null})=>{
    // Both faces are upright. In eight simulation steps the opposite face
    // arrives. Ease through the two foreshortened sprite poses at 60 and 120°.
    const dir=right?-1:1
    // A full spin takes 16 ticks, even when the sampled clip lasts longer.
    const phase=Math.PI*2*time/(stepMs*16)
    let turn=0,roll=0
    if(index===0) turn=-dir*(phase+15*deg*Math.sin(2*phase))
    if(index===1){
      turn=dir*deg*(75-15*Math.cos(2*phase))
      roll=dir*90*deg
    }
    if(index===2) roll=dir*45*deg

    const width=resolution?.[0]??Math.max(1,Math.min(1024,Math.round(canvas.clientWidth*Math.min(devicePixelRatio,2))))
    const height=resolution?.[1]??width
    if(width!==canvas.width) canvas.width=width
    if(height!==canvas.height) canvas.height=height
    gl.viewport(0,0,width,height)
    gl.clear(gl.COLOR_BUFFER_BIT | gl.DEPTH_BUFFER_BIT)
    gl.uniform3f(angles,turn+yaw,roll,pitch)
    // Equal world-space diameter on both axes, including the 33×32 target.
    const diameter=Math.min(width,height)*(resolution?1:.985)
    gl.uniform2f(zoom,diameter/width,diameter/height)
    // Keep the small features readable under severe texture minification.
    gl.uniform1f(bias,resolution?-2:0)
    gl.uniform1f(direction,dir)
    gl.drawElements(gl.TRIANGLES,elements.count,gl.UNSIGNED_SHORT,0)
  }
}
