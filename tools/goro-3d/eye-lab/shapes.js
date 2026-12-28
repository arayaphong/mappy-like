import {sculpture} from '../../../assets/models/shared/sculpture.mjs'
import {circle,eyeA,sculptEye} from '../../../assets/models/goro/eyes.mjs'

const designs=[
  eyeA,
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

export function makeEyes(style,walk) {
  const tools=sculpture()
  const root=tools.joint('Head',null,0,0,0)
  for(const s of [-1,1]){
    const pupil=sculptEye(tools,designs[style],s,root)
    pupil(root,walk)
  }
  return tools.finish('Study').geometry
}
