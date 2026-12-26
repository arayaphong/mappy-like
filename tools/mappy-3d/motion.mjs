import {vec} from '../meowky-3d/sculpture.mjs'
import {bakeClips} from '../meowky-3d/rig.mjs'
import {mappySteps,deathBeats} from './timing.mjs'

const {PI,sin,cos,min,max}=Math, tau=2*PI
const names=['M01 Stand','M02 Walk','M03 Float','M04 Leap','M05 Door hit','M06 Caught']
const ease=t=>t<=0 ? 0 : t>=1 ? 1 : t*t*(3-2*t)

function reach(b,s,arm,x,y,z){
  const start=b[(arm?'Arm':'Leg')+s]
  const end=b[(arm?'Hand':'Boot')+s]
  end.position.set(x,y-8,z)
  const delta=end.position.clone().sub(start.position)
  if(arm) start.scale.x=delta.length()/2.91
  else start.scale.y=delta.length()/1.94
  start.quaternion.setFromUnitVectors(arm?vec(s,0,0):vec(0,-1,0),delta.normalize())
  return end
}

function look(b,yaw,roll=0){
  b.Head.rotation.set(0,yaw,roll)
  b.Coat.rotation.y=yaw*1.26
  for(const s of [-1,1]) b['Iris'+s].rotation.y=yaw*.48
}

function floor(b,t,idle){
  const cycle=tau*t/(idle?144:8)
  const swing=idle?0:cos(cycle)
  const breath=sin(cycle)
  const bob=idle ? .093*breath : .16*breath**2
  look(b,-.57+.025*breath,.017*breath)
  b.Head.position.y+=bob
  b.Coat.position.y+=bob*.69
  b.Mouth.scale.y=.8+.1*breath
  b.Cap.rotation.x=.02*breath
  const baton=reach(b,-1,true,-5.16+.65*swing,5.46+bob-.41*swing,-.73)
  baton.rotation.z=.22-.18*swing
  const near=reach(b,1,true,3.07-1.24*swing,5.02+bob+.72*swing,2.39)
  near.rotation.z=.21+.33*swing
  for(const s of [-1,1]){
    b['Ear'+s].rotation.z=s*(.05*breath+.02)
    if(idle){
      b['Eye'+s].scale.y=1-.96*max(0,cos(cycle-4.32))**142
      reach(b,s,false,1.15*s+.48,1.11,s*1.26).rotation.y=-.93
    }else{
      // At one pixel per tick, a planted boot travels four pixels across
      // the centred camera before swinging back through its own lane.
      const phase=(t+(s<0?0:4))%8
      const u=max(0,(phase-4)/4)
      const lift=sin(PI*u)
      const x=phase-2-8*ease(u)+.47
      const foot=reach(b,s,false,x,1.11+1.13*lift,s*1.32)
      foot.rotation.y=-1.19
      foot.rotateX(.41*lift*cos(PI*u))
    }
  }
}

function airborne(b,id,t,n){
  const u=t/n, wave=cos(tau*t/8), arc=sin(PI*u)
  const back=id===4
  if(id===2 || back) b.Baton.scale.setScalar(.00001)
  if(id===2){
    look(b,0,.026*sin(tau*t/8))
    b.Head.rotation.x=-.041+.032*wave
    b.Mouth.scale.y=1.1+.16*wave
    for(const s of [-1,1]){
      reach(b,s,true,s*(5.76-.17*wave),5.02+1.19*wave,.34).rotation.z=-s*.27*wave
      reach(b,s,false,s*(3.13+.34*wave),2.12+.27*wave,.89).rotation.set(-.32,s*.42,s*.29)
      b['Ear'+s].rotation.z=s*.072*wave
    }
  }else if(back){
    // The door sends him away from the viewer. Keep both ear shells visible.
    b.Head.rotation.set(.08+.08*arc,PI,.052*sin(tau*u))
    b.Coat.rotation.y=PI
    b.Mouth.scale.y=1.06
    for(const s of [-1,1]){
      reach(b,s,true,5.65*s,5.65+1.07*arc,-.71)
      reach(b,s,false,s*(2.81+.45*arc),2.08+.54*arc,.24).rotation.set(.29,PI-s*.27,s*.36)
      b['Ear'+s].rotation.z=s*.08*arc
    }
  }else{
    look(b,-.63,.075-.12*u)
    b.Head.rotation.x=-.06*arc
    b.Mouth.scale.y=1.2+.2*arc
    reach(b,-1,true,-5.65,6.09+arc,-.62).rotation.z=.42+.11*arc
    reach(b,1,true,5.02+.26*arc,5.16+1.04*arc,1.75)
    reach(b,-1,false,-3.31-.96*arc,2.16+.51*arc,-.79).rotation.set(-.29,-1.17,-.31)
    reach(b,1,false,4.02+.91*arc,2.34+.43*arc,1.05).rotation.set(.6,-1.22,.39)
    b.Cap.rotation.z=.07*arc
  }
}

function caught(b,t,{spin,land,still}){
  const wind=ease((t-spin+6)/6)
  const impact=ease((t-land+2)/6)
  const jitter=sin(tau*t/6)*(1-wind)
  // The source begins sideways, spins clockwise in the screen plane,
  // then lands on the cap and alternates two poses before freezing.
  const turns=min(land-spin-1,max(0,t-spin))/16
  const settle=ease((t-still+2)/2)
  const kick=t<land ? 0 : (1-settle)*sin(PI*(t-land)/2)-settle
  const roll=-PI/2*(1-wind)-tau*turns
  b.Body.rotation.z=roll
  b.Body.scale.setScalar(.84+.12*impact)
  // At rest the ear rims (15.12 units high) touch the floor upside down.
  const landingY=.96*(15.12-8)
  b.Body.position.y-=(8-landingY)*impact
  look(b,(-.27-.17*cos(tau*turns))*(1-impact),.035*jitter)
  b.Mouth.scale.set(1.22,1.29+.08*jitter,1)
  b.Cap.rotation.z=.075*jitter
  for(const s of [-1,1]){
    b['Iris'+s].rotation.x=.16*impact+.08*jitter
    b['Eye'+s].scale.y=1.06
    b['Ear'+s].rotation.z=.035*s*jitter
    const hand=reach(b,s,true,s*(5.23+.12*jitter),5.91-s*.69*(1-impact)+s*kick*.78,.72)
    if(s<0) hand.rotation.z=.38+.09*jitter+.17*kick
    const foot=reach(b,s,false,s*(2.85+.34*kick),1.93+.35*s*kick+.11*jitter,.35)
    foot.rotation.z=.27*s+.38*kick
  }
}

export function clips(mesh,sequences,stepMs){
  const ticks=mappySteps(sequences)
  const beats=deathBeats(sequences[5])
  const samples=[96,96,48,42,30,ticks[5]*2]
  return bakeClips(mesh,stepMs,names.map((name,i)=>({name,ticks:ticks[i],samples:samples[i]})),
    (b,id,t,n)=>{
      if(id<2) floor(b,t,id===0)
      else if(id<5) airborne(b,id,t,n)
      else caught(b,t,beats)
    },{startPosed:true})
}
