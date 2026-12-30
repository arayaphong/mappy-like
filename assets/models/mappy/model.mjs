import {sculpture} from '../shared/sculpture.mjs'
import {addExpressions} from './expression.mjs'
import {sculptFace} from './face.mjs'

const royal=0x1753eb, navy=0x122961, gold=0xffcf27, grey=0xb6b9d0
const leather=0xb74c2d, side=[-1,1], detail={cols:12,rows:8}
const {PI,sin}=Math

function uniform({joint,oval,tube},body) {
  const coat=joint('Coat',body,0,5.06,0)
  oval(coat,royal,[0,5.05,0],[3.17,2.94,2.49],{power:.85,cols:32,rows:18,shade:.36})
  oval(coat,0x1242ca,[0,3.15,0],[2.72,1.25,2.1],{power:.82,cols:24,rows:14})
  oval(coat,navy,[0,4.14,0],[3.24,.52,2.57],{power:.53,cols:36,rows:14})
  oval(coat,gold,[0,4.15,2.52],[.60,.45,.14],{power:.42})
  oval(coat,0x713409,[0,4.15,2.64],[.34,.21,.049],{power:.39,...detail})
  oval(coat,0xfdf6ee,[0,7.19,0],[2.61,.78,1.99],{cols:24,rows:14})
  for(const s of side){
    oval(coat,0xfef5ef,[s*.64,6.87,1.94],[.73,.55,.19],{turn:[-.33,0,-s*.49],power:.62})
    for(const [y,z] of [[5.32,2.46],[6.18,2.31]])
      oval(coat,gold,[s*.98,y,z],[.21,.21,.15],detail)
    oval(coat,gold,[s*2.54,6.49,.36],[.83,.19,.49],{turn:[0,0,-s*.21]})
    oval(coat,gold,[s*2.14,4.15,2.04],[.29,.29,.135],{turn:[0,s*.56,0],...detail})
  }
  tube(coat,navy,[[0,6.9,1.95],[0,6.25,2.36],[0,5.71,2.55]],v=>.22*sin(PI*v)**.42,14,8)
  oval(coat,0x285ff4,[0,6.66,2.19],[.33,.33,.21],{power:.65,turn:[0,0,PI/4]})
}

function limbs({joint,oval},body,s){
  // Arms and legs stretch to their targets. Boots, cuffs and hands keep
  // their own local axes so the toes can plant and the baton can swing.
  const arm=joint('Arm'+s,body,s*2.31,6.01,0)
  oval(arm,royal,[s*3.58,6.01,0],[1.65,.84,.89],{power:.86})
  oval(arm,navy,[s*4.57,6.01,0],[.29,.75,.8],{power:.66})
  oval(arm,gold,[s*4.39,6.01,0],[.082,.78,.82],{power:.68})
  const hand=joint('Hand'+s,body,s*5.22,6.01,0)
  oval(hand,grey,[s*5.22,6.01,0],[.88,.87,.84],{power:.84,cols:20,rows:12})
  oval(hand,0xcacedf,[s*4.86,6.15,.66],[.41,.42,.37],detail)
  if(s<0){
    const stick=joint('Baton',hand,-5.22,6.01,0)
    oval(stick,0x7a3523,[-5.22,6.36,0],[.215,1.62,.215],{power:.57})
    oval(stick,0xffda24,[-5.22,8.26,0],[.303,1.42,.303],{power:.50,rows:16})
    oval(stick,0xff9d17,[-5.22,7.1,0],[.36,.13,.36],{power:.58})
    oval(stick,0xffed68,[-5.22,9.45,0],[.315,.24,.315],detail)
  }
  const leg=joint('Leg'+s,body,s*1.36,3.05,0)
  oval(leg,0x1245c7,[s*1.36,2.15,0],[.91,1.62,.92],{power:.81})
  const foot=joint('Boot'+s,body,s*1.36,1.11,0)
  // Oversized toes keep each step readable at game size. The sole stays at y=0.
  oval(foot,leather,[s*1.36,1.70,0],[1.16,.96,1.18],{power:.69})
  oval(foot,0xe07843,[s*1.36,2.27,0],[1.27,.29,1.27],{power:.58})
  oval(foot,0xc75c35,[s*1.36,1.30,.62],[1.62,1.06,2.10],{power:.76,cols:24,rows:14})
  oval(foot,0x612839,[s*1.36,.40,.60],[1.64,.40,2.13],{power:.58,cols:24,rows:12})
}

export function model({features}={}){
  const tools=sculpture()
  const root=tools.joint('Base',null,0,0,0)
  const body=tools.joint('Body',root,0,8,0)
  uniform(tools,body)
  for(const s of side) limbs(tools,body,s)
  const head=sculptFace(tools,body,features)
  const extras=addExpressions(tools,head)
  // Extra shin segments let the knees fold without stretching the boot cuffs.
  for(const s of side){
    const shin=tools.joint('Shin'+s,body,s*1.36,3.05,0)
    tools.oval(shin,0x1245c7,[s*1.36,2.05,0],[.91,1.33,.92],{power:.81})
    extras.push(shin)
  }
  for(const [name,paint] of [['Jolt',gold],['Flick',0x65d4ff]]){
    const mark=tools.joint(name,body,0,8,0)
    for(const s of side) tools.oval(mark,paint,[s*.33,8,0],[.106,.51,.10],
      {turn:[0,0,-s*.34],power:.75,...detail})
    extras.push(mark)
  }
  const mesh=tools.finish('Mappy')
  for(const bone of extras) bone.scale.setScalar(.00001)
  return mesh
}
