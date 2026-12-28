// The prop rotates as a unit. All dimensions are in sprite units.
export function sculptSign({joint,surface}, root,small) {
  // In the 224x288 picture a zero is only three pixels wide. Centre its
  // opening on a pixel, leave a full column between digits and limit lateral
  // drift during the wobble by pivoting slightly higher along the staff.
  const x=-6.9, y=small?19.5:19.45, z=1.5
  const sign=joint('Sign',root,x,small?13:9,z)
  const {cos,sin,PI}=Math
  const ink=0x27162b

  // Travel counterclockwise around a rounded rectangle, with straight sides.
  function roundRect(i,rx,ry,r) {
    const q=Math.floor(i/7), a=(q+i%7/6)*PI/2
    return [(q===0||q===3 ? rx-r : r-rx)+r*cos(a),
      (q<2 ? ry-r : r-ry)+r*sin(a)]
  }

  // The first and last rings collapse to the centre of the two end caps.
  function plate(cols,outline,center,back,front,bevel,paint) {
    const b=bevel
    const rings=[[back,2*b,.75],[back,2*b,.75],[back,b,.75],
      [back+.29*b,.29*b,.83],[back+b,0,.91],[front-b,0,.91],
      [front-.29*b,.29*b,.97],[front,b,1],[front,2*b,1],[front,2*b,1]]
    surface(cols,rings.length-1,(u,v)=>{
      const [depth,inset,shade]=rings[Math.round(v*(rings.length-1))]
      const [dx,dy]=v===0||v===1 ? center : outline(Math.round(u*cols),inset)
      return [sign,[x+dx,y+dy,z+depth],paint,shade]
    })
  }
  // The original blue offset is the edge of a second lacquered panel.
  function panel(dx,dy,back,front,color) {
    plate(28,(i,d)=>{
      const [a,b]=roundRect(i,(small?7.65:7.25)-d,3.2-d,.61-d)
      return [dx+a,dy+b]
    },[dx,dy],back,front,.12,color)
  }
  panel(.54,-.54,-.42,-.02,0x2162ee)
  panel(0,0,-.07,.41,0xffb34e)

  // Raised numerals, with a real opening through each zero. A short fillet
  // turns from the outside of the stroke across its face and into the hole.
  const stroke=[[0,.37],[0,.485],[.025,.544],[.085,.57],
    [.84,.57],[.90,.544],[.925,.485],[.925,.37],[0,.37]]
  const zeros=small?[-2.60,1.40,5.40]:[-2.18,1.40,4.98]
  for(const cx of zeros) {
    surface(28,stroke.length-1,(u,v)=>{
      const [d,depth]=stroke[Math.round(v*(stroke.length-1))]
      const [a,b]=roundRect(Math.round(u*28),1.49-d,(small?2.49:2.32)-d,
        small?Math.max(.04,.58-d):1.29-d)
      return [sign,[x+cx+a,y+b,z+depth],ink]
    },true,false)
  }
  // The one has a short slanted flag. Its cap fans meet inside the flag.
  const one=small?-5.60:-5.04
  const flag=(i,d)=>[
    [.49-d,2.14-d],[.43-d,2.27-d],[.30-d,2.32-d],
    [-.30+d*.5,2.32-d],[-1.29+d,1.56-d*.44],[-1.34+d,1.43-d*.44],
    [-1.34+d,.85+d],[-1.25+d,.77+d],[-1.1+d,.81+d],
    [-.49+d,1.25+d],[-.49+d,-2.14+d],[-.44+d,-2.26+d],
    [-.30+d,-2.32+d],[.30-d,-2.32+d],[.43-d,-2.26+d],[.49-d,-2.14+d]
  ][i]
  plate(16,(i,d)=>{
    const [a,b]=flag(i,d)
    return [one+a,b]
  },[one,1.84],.37,.57,.064,ink)

  // Straight varnished staff, leaning back just enough to sit in the two
  // ferrules on the reverse of the board. Both ferrules enter the blue panel.
  function lathe(rings,paint) {
    surface(16,rings.length-1,(u,v)=>{
      const [h,r,shade]=rings[Math.round(v*(rings.length-1))]
      return [sign,[x+r*sin(u*2*PI),h,z-(h-9)*.060+r*cos(u*2*PI)],paint,shade]
    })
  }
  lathe([[8.24,0,.7],[8.24,.24,.7],[8.28,.32,.8],[8.36,.36,.85],
    [9.6,.36,.88],[10.2,.36,1],[15.1,.36,1],[15.8,.36,.79],
    [21.31,.36,.9],[21.4,.31,.96],[21.44,.21,1],[21.44,0,1]],0xc87824)
  for(const h of [16.54,20.87]) {
    lathe([[h-.29,0,.65],[h-.29,.39,.72],[h-.23,.46,.89],[h-.14,.48,1],
      [h+.14,.48,1],[h+.23,.46,1],[h+.29,.39,1],[h+.29,0,1]],0xffb34e)
  }
  return sign
}
