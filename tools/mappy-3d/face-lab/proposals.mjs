// Alternate sculpts for comparing silhouettes at four pixels per model unit.
import {vec} from '../../meowky-3d/sculpture.mjs'

const ink=0x181530, milk=0xfff7e7
const smooth={cols:24,rows:16,shade:.11}
const {sin,cos,PI,sqrt,max,min}=Math

function eyes({joint,oval,surface},head,s,id){
  const button=id==='b', wide=id==='c'
  const x=s*(button ? 1.44 : 1.1), y=button ? 10.68 : 10.61, z=button ? 3.04 : 3.02
  const eye=joint('Eye'+s,head,x,y,z)
  const iris=joint('Iris'+s,eye,x,y,z)
  if(button){
    oval(eye,ink,[x,y,z],[.69,1.00,.53],smooth)
    oval(iris,0xffffff,[x-.14,y+.34,z+.47],[.24,.26,.095],smooth)
    return
  }
  oval(eye,0xfffdff,[x,y,z],[1.04,1.38,.64],smooth)
  // Keep one large highlight on the pupil and preserve a visible white rim.
  function patch(dx,dy,rx,ry,offset,colour){
    surface(20,16,(u,v)=>{
      const a=dx-s*(wide ? .085 : .04)+rx*(2*u-1)*sin(PI*v)
      const b=dy-ry*cos(PI*v)
      const h=.64*sqrt(max(0,1-(a/1.04)**2-(b/1.38)**2))
      return [iris,vec(x+a,y+b,z+h+offset),colour]
    },false,true)
  }
  patch(0,wide ? -.13 : .01,wide ? .585 : .70,wide ? .82 : 1.00,.05,ink)
  patch(.05,wide ? .17 : .42,.23,.24,.09,0xffffff)
}

// A short round cap at each end leaves most of the shaft at full thickness.
function whiskers({tube},head,s,id){
  function stroke(colour,radius,path){
    tube(head,colour,path.map(([x,y,z])=>[x*s,y,z]),
      v=>radius*sqrt(min(1,13*v,13*(1-v)))*(1-.13*v),20,10)
  }
  if(id==='a'){
    stroke(0x332949,.19,[[1.62,9.39,4.08],[2.88,9.77,3.47],[4.16,10.02,2.55]])
    stroke(0x332949,.18,[[1.70,8.80,4.04],[2.88,8.66,3.47],[4.03,8.32,2.53]])
  }else if(id==='b'){
    stroke(ink,.23,[[1.68,8.98,4.06],[3.03,8.82,3.32],[4.24,9.19,2.49]])
  }else{
    for(const slope of [-1,1]){
      const path=[[2.18,9.13+slope*.31,3.67],[3.37,9.13+slope*.61,3.10],
        [4.92,9.18+slope*.96,2.57]]
      stroke(milk,.211,path)
    }
  }
}

export function proposal(id){
  return (tools,head,ear)=>{
    const {joint,oval}=tools
    const button=id==='b', wide=id==='c'
    const mouth=joint('Mouth',head,0,8.38,3.02)
    const teeth=joint('Teeth',head,0,8.39,3.08)
    oval(mouth,0x5a1835,[0,8.28,3.05],[wide ? 1.05 : .85,wide ? .73 : .6,.37],smooth)
    oval(mouth,0xff6887,[0,7.98,3.33],[wide ? .64 : .50,wide ? .31 : .23,.13],smooth)
    for(const s of [-1,1]){
      ear(s)
      eyes(tools,head,s,id)
      if(button){
        oval(head,0xff8fa7,[s*2.81,9.84,2.49],[.79,.48,.19],{...smooth,turn:[0,s*.65,0]})
      }
      oval(head,milk,[s*.92,9.10,3.16],[wide ? 1.25 : 1.51,button ? .83 : .74,1.02],
        {...smooth,power:.89,turn:[0,s*.2,0]})
      oval(teeth,0xffffff,[s*.251,8.38,3.60],[.242,button ? .43 : .315,.17],{power : .46})
      whiskers(tools,head,s,id)
    }
    oval(head,wide ? ink : button ? 0xf0553b : 0xf0751e,[0,9.47,4.12],
      [button ? .72 : .78,button ? .60 : .49,.50],{...smooth,shade : .28})
    oval(head,wide ? 0xb3bfd9 : 0xffd498,[-.2,9.68,4.56],[.19,.115,.065])
  }
}
