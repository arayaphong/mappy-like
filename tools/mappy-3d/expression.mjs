// Extra facial geometry stays inside the head outside the knockout clip.
// All shapes are part of the same exported skin and follow head rotation.
const {PI,sin,cos,sqrt,max}=Math
const ink=0x141530
const small={cols:12,rows:8,shade:.06}
const hidden=.00001

export function addExpressions(tools,head){
  const {joint,oval,tube,surface}=tools
  const extras=[]
  function part(name,parent,x,y,z){
    const bone=joint(name,parent,x,y,z)
    extras.push(bone)
    return bone
  }
  for(const s of [-1,1]){
    const eye=head.getObjectByName('Eye'+s)
    const cx=s*1.10, cy=10.61, cz=3.02
    const pupil=part('Pinpoint'+s,eye,cx,cy,cz)
    oval(pupil,ink,[cx,cy-.04,cz+.64],[.205,.23,.068],small)

    // Wind the dark stroke along the curved eyeball, leaving white between turns.
    const coil=part('Spiral'+s,eye,cx,cy,cz)
    const path=[]
    for(let i=0;i<=50;i++){
      const t=i/50, a=PI*(.47+3.29*t), r=.065+.793*t
      const x=sin(a)*r, y=cos(a)*r*1.21
      path.push([cx+x,cy+y,cz+.64*sqrt(1-(x/1.04)**2-(y/1.38)**2)+.036])
    }
    tube(coil,ink,path,v=>.124*max(0,sin(PI*v))**.09,88,10)
    for(const point of [path[0],path.at(-1)]) oval(coil,ink,point,[.098,.098,.094],small)

    // Closed eye strokes sit directly on the fur when the whites retract.
    const shut=part('Squint'+s,head,cx,cy,cz-.4)
    for(const slope of [-1,1]){
      const curve=[]
      for(let i=0;i<=8;i++){
        const f=i/8, x=cx+s*(1.48*f-.57)
        const y=cy-.04+slope*(.65*f+.16*sin(PI*f))
        const h=(y-10.18)/3.25
        const z=3.31*sqrt(1-h*h-(x/(4.1*(1-.15*h)))**2)
        curve.push([x,y,z+.05])
      }
      tube(shut,ink,curve,v=>.128*max(0,sin(PI*v))**.18,16,8)
    }

    const lid=part('Lid'+s,eye,cx,cy,cz)
    // A sloping upper eyelid covers the iris as the last kick loses energy.
    surface(12,30,(u,v)=>{
      const x=2*v-1, edge=sqrt(max(0,1-x*x))
      const low=.48*PI+.20*s*x
      const a=low*u
      return [lid,[cx+1.09*x,cy+1.45*edge*cos(a),cz+.78*edge*sin(a)],0xa9acc8,.99-.22*u]
    },false,true)
  }
  const tongue=part('Tongue',head,0,8.22,3.03)
  oval(tongue,0xff6087,[.16,7.89,3.66],[.35,.49,.16],{turn:[-.18,.13,.17],cols:20,rows:12})
  return extras
}

export function expression(b,pose,gasp){
  const shock=pose===0, struggle=pose>=1 && pose<=3, tired=pose===4, faint=pose===5
  for(const s of [-1,1]){
    b['Eye'+s].scale.set(1,1+.03*shock,1).multiplyScalar(struggle ? hidden : 1)
    b['Iris'+s].scale.setScalar(tired ? 1 : hidden)
    b['Pinpoint'+s].scale.setScalar(shock ? 1 : hidden)
    b['Squint'+s].scale.setScalar(struggle ? 1 : hidden)
    b['Lid'+s].scale.setScalar(tired ? 1 : hidden)
    b['Spiral'+s].scale.setScalar(faint ? 1 : hidden)
  }
  b.Teeth.scale.setScalar(struggle && gasp>.48 ? 1 : hidden)
  b.Tongue.scale.setScalar(faint ? 1 : hidden)
  if(shock) b.Mouth.scale.set(.57,1.10,1.26)
  else if(struggle) b.Mouth.scale.set(.90+.53*gasp,.32+1.37*gasp,1.37)
  else b.Mouth.scale.set(.87,.88,1.35)
}
