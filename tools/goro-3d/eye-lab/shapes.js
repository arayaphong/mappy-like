import {sculpture,vec} from '../../meowky-3d/sculpture.mjs'

// Coordinates follow the Goro skull. Signed u runs left to right across
// each white. Every design has two pupil positions, converging or walking.
const {sqrt,max,min,PI,sin}=Math
const circle=u=>sqrt(max(0,1-u*u))
const designs=[
  {cx:1.98,rx:1.53,depth:.16,iris:[.68,.39,11.44,.78],glint:.072,
    contour(u){
      const h=.59*max(0,1-u**6)**.37
      return [11.52-h,11.52+h]
    }},
  {cx:1.96,rx:1.55,depth:.30,iris:[.54,.39,11.43,.79],glint:.115,
    contour(u){
      const h=.93*circle(u)
      return [11.62-h,11.62+h]
    }},
  {cx:1.96,rx:1.57,depth:.24,iris:[.56,.40,11.55,.91],glint:.084,
    contour(u,s){
      const h=circle(u), lid=11.96+.61*u*s
      return [lid-1.09*h,lid+.12*h]
    }},
  {cx:1.66,rx:1.36,depth:.40,iris:[.46,.48,11.69,1.00],glint:.146,
    contour(u){
      const h=1.33*circle(u)
      return [11.99-h,11.99+h]
    }}
]

// The dark part is bounded by the eyelids, even on the slanted design.
// Both layers hug the same convex surface.
export function makeEyes(style,walk) {
  const {joint,surface,oval,finish}=sculpture()
  const root=joint('Head',null,0,0,0)
  const {cx,rx,depth,iris,glint,contour}=designs[style]
  for(const s of [-1,1]){
    const point=(u,y,lift=0)=>{
      const x=s*cx+rx*u
      const h=(y-10.19)/4.02
      const [low,high]=contour(u,s)
      const v=(y-low)/max(.001,high-low)
      const z=4.03*sqrt(max(0,1-h*h-(x/(5.25*(1-.14*h)))**2))
      return vec(x,y,z+.052+depth*sqrt(max(0,(1-u*u)*sin(PI*v)))+lift)
    }
    surface(50,18,(a,v)=>{
      const u=(2*a-1)*.9998
      const [low,high]=contour(u,s)
      return [root,point(u,low+(high-low)*v),0xfffaff,.87+.13*v]
    },false,false)
    const [offset,radius,cy,ry]=iris
    const center=walk?-offset:-offset*s
    const start=max(-.997,center-radius), end=min(.997,center+radius)
    surface(38,16,(a,v)=>{
      const u=start+(end-start)*(.001+.998*a)
      const [low,high]=contour(u,s)
      const half=ry*circle((u-center)/radius)
      const bottom=max(low,cy-half), top=min(high,cy+half)
      return [root,point(u,bottom+max(.0001,top-bottom)*v,.032),0x1b1020,.79+.21*v]
    },false,false)
    const gx=center-.105
    const [lo,hi]=contour(gx,s)
    const gy=min(cy+.33,hi-glint-.048)
    const spot=point(gx,max(lo+glint,gy),.069)
    oval(root,0xfffdff,spot.toArray(),[glint,glint,glint*.66],{cols:12,rows:8,shade:0})
  }
  return finish('Study').geometry
}
