import {vec} from '../shared/sculpture.mjs'
import {bakeClips} from '../shared/rig.mjs'
import {seatedMotion} from './seated.mjs'
import {mappySteps,deathBeats} from './timing.mjs'

const {PI,sin,cos,max}=Math, tau=2*PI
const names=['M01 Stand','M02 Walk','M03 Float','M04 Leap','M05 Door hit','M06 Caught']
const ease=t=>t*t*(3-2*t)

function reach(b,s,arm,x,y,z,span=arm?2.91:1.94){
  const start=b[(arm?'Arm':'Leg')+s]
  const end=b[(arm?'Hand':'Boot')+s]
  end.position.set(x,y-8,z)
  const delta=end.position.clone().sub(start.position)
  start.scale[arm?'x':'y']=delta.length()/span
  start.quaternion.setFromUnitVectors(arm?vec(s,0,0):vec(0,-1,0),delta.normalize())
  return end
}

function look(b,yaw,roll=0){
  b.Head.rotation.set(0,yaw,roll)
  b.Coat.rotation.y=yaw*1.26
  for(const s of [-1,1]) b['Iris'+s].rotation.y=yaw*.48
}

// One stride of both legs, in ticks. The 24-tick walk clip holds two.
export const walkStride=12

function floor(b,t,idle){
  const cycle=tau*t/(idle?144:walkStride)
  const swing=idle?0:cos(cycle)
  const breath=sin(cycle)
  const bob=idle ? .093*breath : .16*breath**2
  look(b,-.57+.025*breath,.017*breath)
  b.Head.position.y+=bob
  b.Coat.position.y+=bob*.69
  b.Mouth.scale.y=.8+.1*breath
  b.Cap.rotation.x=.02*breath
  // Lift the baton clear of each boot as it kicks out in front.
  const kick=s=>{
    const u=(t/walkStride+(s<0?0:.5))%1*2-1
    return idle || u<.5 ? 0 : sin(tau*u)**2
  }
  const baton=reach(b,-1,true,-5.16+.65*swing,5.46+bob-.41*swing+1.7*kick(-1)+.9*kick(1),-.73)
  baton.rotation.z=.22-.18*swing
  const near=reach(b,1,true,3.07-1.24*swing,5.02+bob+.72*swing,2.39)
  near.rotation.z=.21+.33*swing
  for(const s of [-1,1]){
    b['Ear'+s].rotation.z=s*(.05*breath+.02)
    if(idle){
      b['Eye'+s].scale.y=1-.96*max(0,cos(cycle-4.32))**142
      reach(b,s,false,1.55*s+.48,1.11,s*1.55).rotation.y=-.93
    }else{
      // At one pixel per tick, a planted boot travels six pixels across
      // the centred camera. Then the leg swings from the hip: flick up
      // behind, pass low, and kick out straight in front.
      const half=walkStride/2
      const phase=(t+(s<0?0:half))%walkStride
      const u=max(0,phase/half-1)
      const wave=sin(tau*u), behind=u<.5
      const lift=.5*sin(PI*u)+(behind ? 1.9 : 1.8)*wave*wave
      const x=phase-half/2-walkStride*ease(u)+.47+(behind ? 2.3 : 5.2)*wave*sin(PI*u)
      const foot=reach(b,s,false,x,1.11+lift,s*(1.65+(behind ? .3*wave*wave : 0)),1.94+.62*wave*wave)
      foot.rotation.y=-1.19
      foot.rotateX(behind ? 1.3*wave**3 : -1.3*wave*wave)
    }
  }
}

// Leg and boot are siblings. Carry the shin's tilt into the cuff, then
// turn the toe around that axis without inheriting the leg's stretch.
function airborneBoot(b,s,x,y,z,twist){
  // The hip-to-hem span in model.mjs is 3.05 - (2.15 - 1.62).
  // Place the hem at the ankle to keep the leg inside the boot at full reach.
  const boot=reach(b,s,false,x,y,z,2.52)
  boot.quaternion.copy(b['Leg'+s].quaternion)
  boot.rotateY(twist)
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
      airborneBoot(b,s,s*(3.13+.34*wave),2.72+.27*wave,.89,s*.42)
      b['Ear'+s].rotation.z=s*.072*wave
    }
  }else if(back){
    // The door sends him away from the viewer. Keep both ear shells visible.
    b.Head.rotation.set(.08+.08*arc,PI,.052*sin(tau*u))
    b.Coat.rotation.y=PI
    b.Mouth.scale.y=1.06
    for(const s of [-1,1]){
      reach(b,s,true,5.65*s,5.65+1.07*arc,-.71)
      // Spread the boots as wide as the hands so the coat never covers them.
      airborneBoot(b,s,s*(4.7+.45*arc),1.8+.54*arc,.24,PI-s*.27)
      b['Ear'+s].rotation.z=s*.08*arc
    }
  }else{
    look(b,-.63,.075-.12*u)
    b.Head.rotation.x=-.06*arc
    b.Mouth.scale.y=1.2+.2*arc
    reach(b,-1,true,-5.65,6.09+arc,-.62).rotation.z=.42+.11*arc
    reach(b,1,true,5.02+.26*arc,5.16+1.04*arc,1.75)
    airborneBoot(b,-1,-3.31-.96*arc,2.72+.51*arc,-.79,-1.17)
    airborneBoot(b,1,4.02+.91*arc,2.9+.43*arc,1.05,-1.22)
    b.Cap.rotation.z=.07*arc
  }
}

export function clips(mesh,sequences,stepMs){
  const ticks=mappySteps(sequences)
  const beats=deathBeats(sequences[5])
  const knockout=seatedMotion(mesh)
  const samples=[96,96,48,42,30,ticks[5]*2]
  return bakeClips(mesh,stepMs,names.map((name,i)=>({name,ticks:ticks[i],samples:samples[i]})),
    (b,id,t,n)=>{
      if(id<2) floor(b,t,id===0)
      else if(id<5) airborne(b,id,t,n)
      else knockout(b,t,beats)
    },{startPosed:true})
}
