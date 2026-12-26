import {vec} from '../meowky-3d/sculpture.mjs'

// Signed u runs left to right across each white, in the Goro skull's coordinates.
const {sqrt,max,min,PI,sin}=Math
export const circle=u=>sqrt(max(0,1-u*u))
export const eyeA={
  cx:1.98,rx:1.53,depth:.16,iris:[.68,.39,11.44,.78],glint:.072,
  contour(u){
    const h=.59*max(0,1-u**6)**.37
    return [11.52-h,11.52+h]
  }
}

// The dark part is bounded by the eyelids. Both layers hug the same
// convex surface, even when a second pupil is made for the walk cycle.
export function sculptEye({surface,oval},design,s,eye) {
  const {cx,rx,depth,iris,glint,contour}=design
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
    return [eye,point(u,low+(high-low)*v),0xfffaff,.87+.13*v]
  },false,false)
  return function pupil(bone,walk) {
    const [offset,radius,cy,ry]=iris
    const center=walk?-offset:-offset*s
    const start=max(-.997,center-radius), end=min(.997,center+radius)
    surface(38,16,(a,v)=>{
      const u=start+(end-start)*(.001+.998*a)
      const [low,high]=contour(u,s)
      const half=ry*circle((u-center)/radius)
      const bottom=max(low,cy-half), top=min(high,cy+half)
      return [bone,point(u,bottom+max(.0001,top-bottom)*v,.032),0x1b1020,.79+.21*v]
    },false,false)
    const gx=center-.105
    const [lo,hi]=contour(gx,s)
    const gy=min(cy+.33,hi-glint-.048)
    const spot=point(gx,max(lo+glint,gy),.069)
    oval(bone,0xfffdff,spot.toArray(),[glint,glint,glint*.66],{cols:12,rows:8,shade:0})
  }
}
