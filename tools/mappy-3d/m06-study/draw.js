// Standalone M06 timing study. All distances are drawing units, time is in seconds.
;(() => {
'use strict'
const {PI,cos,sin,min,max,abs,sqrt,exp}=Math
const tau=2*PI, sides=[-1,1], ink='#160f24'
const mix=(a,b,t)=>a+(b-a)*t
const unit=x=>max(0,min(1,x))
function ramp(a,b,t){
  const f=unit((t-a)/(b-a))
  return f*f*(3-2*f)
}
const bump=(center,width,t)=>exp(-(((t-center)/width)**2))
let c
function at(x,y,angle=0,sx=1,sy=1){
  c.save()
  c.translate(x,y)
  c.rotate(angle)
  c.scale(sx,sy)
}
function end(){ c.restore() }
function gradient(g,colours){
  colours.forEach((colour,i)=>g.addColorStop(i/(colours.length-1),colour))
  return g
}
function wash(from,to,...colours){return gradient(c.createLinearGradient(0,from,0,to),colours)}
function glow(x,y,r,...colours){return gradient(c.createRadialGradient(x,y,0,x,y,r),colours)}
function paint(p,colour,edge,width){
  if(colour){ c.fillStyle=colour; c.fill(p) }
  if(edge && width>0){ c.strokeStyle=edge;c.lineWidth=width;c.stroke(p) }
  return p
}
function shape(d,fill,edge=ink,w=5){return paint(new Path2D(d),fill,edge,w)}
function line(d,edge=ink,w=5){return shape(d,null,edge,w)}
function oval(x,y,rx,ry,fill,edge=null,w=5,a=0){
  const p=new Path2D()
  p.ellipse(x,y,rx,ry,a,0,tau)
  return paint(p,fill,edge,w)
}
function box(x,y,w,h,r,fill,edge=ink,lw=5){
  const p=new Path2D()
  p.roundRect(x,y,w,h,r)
  return paint(p,fill,edge,lw)
}
function gold(top,bottom){return wash(top,bottom,'#fff887','#ffca1b','#f58a00')}
function star(radius,edge=ink){
  const p=new Path2D()
  for(let i=0;i<10;i++){
    const a=PI*i/5, r=radius*(i%2?.55:1)
    p.lineTo(sin(a)*r,-cos(a)*r)
  }
  p.closePath()
  paint(p,gold(-radius,radius),edge,4.8)
  shape('M-14 -5 L-3 -7 L2 -18 L3 -2 Z','#fff9b4',null)
}
function cap(){
  shape('M-136 32 C-186 -8 -117 -74 0 -74 C117 -74 186 -8 136 32 Z',
    wash(-74,32,'#75acff','#255cee','#102cb7','#0c287a'),ink,6)
  shape('M-132 -8 Q-105 -58 -8 -63 Q-98 -49 -132 -8','#a5cdff86',null)
  shape('M-125 23 Q0 -7 125 23 L123 53 Q0 75 -123 53Z',
    wash(8,65,'#243f89','#151a45','#0c102a'))
  at(0,8)
  star(38)
  end()
  shape('M-140 42 C-119 23 119 23 140 42 C160 58 123 61 98 60 Q0 56 -98 60 C-123 61 -160 58 -140 42Z',
    wash(28,61,'#85bdff','#2555ea','#0c2395'),ink,5.5)
  line('M-104 39 Q-62 33 -15 34','#bfdfff',3)
}
function ear(s,wobble){
  at(185*s,-80+4*s*wobble,s*.09+.05*wobble,1,1+.025*s*wobble)
  oval(0,0,126,130,glow(-30,-85,212,'#f4f1ff','#beb8d0','#8f859f'),ink,6)
  oval(0,-1,108,111,glow(10,50,169,'#ff9eb5','#f26594','#b02a63','#701e49'),'#786186',5)
  shape('M-91 32 Q-107 -57 -39 -86 Q-86 -50 -91 32','#ffa1b57f',null)
  end()
}
function nose(){
  oval(0,38,35,20,glow(-12,23,41,'#ffad51','#f27122','#bf410b'),'#94320d',3)
  oval(-8,30,12,4,'#ffe3a3')
}
function whiskers(s,lag){
  at(0,0,0,s,1)
  for(const sign of sides){
    const y=59+sign*19, dy=sign*21+lag*6
    const d='M70 '+(y-4)+' Q132 '+(y+dy*.87-10)+' 182 '+(y+dy-7)+
      ' q12 7 0 13 Q126 '+(y+dy*.78+4)+' 70 '+(y+5)+' q-9 -4 0 -9 Z'
    shape(d,wash(y-12,y+14,'#424160','#211c3d','#25213a'),'#150f26',3.8)
  }
  end()
}
function eye(s,p){
  const {time,shut,dizzy}=p
  at(s*50,-26)
  const open=max(0,1-shut+dizzy)
  if(open>.22){
    at(0,0,0,1+.066*dizzy,open)
    const eye=oval(0,0,51,64,wash(-65,62,'#c8c2d7','#fffefe','#fffcfa'),'#241529',3)
    c.clip(eye)
    if(dizzy>.1){
      at(0,1,s*(time-2.71)*tau*1.02+s*.8,1.0,1.0)
      const curl=new Path2D()
      for(let k=0;k<=92;k++){
        const u=k/92,r=5+40*u,a=1.65+u*PI*3.25
        curl.lineTo(cos(a)*r,sin(a)*r*1.15)
      }
      paint(curl,null,'#100b19',10.8)
      end()
    }else{
      oval(-s*18+p.shake,9,6.5,9.6,'#100a15')
    }
    end()
  }
  if(open<=.22){
    at(0,2,.05*s,-s,1-open)
    line('M-26 -27 L23 4 L-28 22','#110919',17)
    end()
  }
  end()
}
function mouth(p){
  const {shut,dizzy,time}=p
  const w=22+shut*43-dizzy*6
  const h=26+shut*(11+4*p.kick)-dizzy*11
  at(0,111+shut*4-dizzy*4,-.11*dizzy,w/65,h/36)
  const f=shut
  const d='M-65 5 C-65 -53 65 -53 65 5 C65 '+(42-4*f)+' 42 '+(36-14*f)+' 0 '+(36-17*f)+
    ' C-42 '+(36-14*f)+' -65 '+(42-4*f)+' -65 5Z'
  const opening=shape(d,wash(-36,34,'#280e27','#842148','#b43256'),'#1e0c22',5.8)
  c.save()
  c.clip(opening)
  oval(0,31,44,27,'#ff5884','#772045',3)
  if(shut>.2){
    for(const s of sides) box(s*12-11,-41,22,27,5,'#fffaff','#6f444e',2.8)
  }
  c.restore()
  end()
  if(dizzy>.05){
    at(12,119,.23+.16*sin(19*time),dizzy,dizzy)
    shape('M-23 4 Q-11 -10 12 -6 C29 -3 42 11 36 26 C30 40 7 40 0 24 Q-12 5 -23 5',
      wash(-5,33,'#d72763','#ff6591'),'#4f1232',3.7)
    line('M3 2 Q14 7 15 16','#a71b50',3.3)
    end()
  }
}
function head(p){
  const {time,shut,dizzy}=p
  for(const s of sides)ear(s,p.ear)
  const outline='M0 -166 C104 -166 183 -79 183 31 C183 103 120 155 48 157 Q0 161 -48 157 C-120 155 -183 103 -183 31 C-183 -79 -104 -166 0 -166Z'
  shape(outline,glow(-40,-54,233,'#dad5e7','#c0bcd3','#9488a4'),ink,6)
  oval(0,-91,139,47,'#39305431')
  for(const s of sides)eye(s,p)
  shape('M-109 68 C-120 38 -56 24 0 25 C56 24 120 38 109 68 C95 107 31 102 0 103 C-31 102 -95 107 -109 68Z',
    wash(24,101,'#fffef5','#fff4e0','#e2cbbf'),null)
  mouth(p)
  nose()
  for(const s of sides)whiskers(s,p.ear)
  at(0,-138+p.hatY,p.hatAngle)
  cap()
  end()
  const sweat=(shut-dizzy)*ramp(.73,.94,time)*(1-ramp(2.48,2.68,time))
  if(sweat>.001){
    at(132,-23+sin(time*15)*6,-.17,sweat,sweat)
    shape('M0 -37 Q-4 -25 -16 -5 C-47 53 47 53 16 -5 Q6 -23 0 -37Z',
      wash(-28,35,'#e3f9ff','#60c8ff','#3183e8'),'#214379',3.8)
    oval(-7,11,5,10,'#fff')
    end()
  }
}

function tunic(){
  shape('M-87 -99 C-104 -40 -81 -10 -40 -3 Q0 3 40 -3 C81 -10 104 -40 87 -99 Z',
    wash(-96,0,'#0a1b7c','#1c3eb5','#08124d'),ink,6)
  const jacket='M-73 -214 C-103 -200 -101 -155 -103 -123 C-111 -90 -116 -72 -98 -53 Q0 -40 98 -53 C116 -72 111 -90 103 -123 C101 -155 103 -200 73 -214 Q0 -239 -73 -214Z'
  shape(jacket,glow(-38,-130,154,'#386bfb','#153cd1','#091e81'),ink,6)
  line('M0 -154 V-88','#0b2791',3.5)
  for(const s of sides){
    at(0,0,0,s,1)
    shape('M0 -203 L71 -218 L50 -182 Q42 -169 34 -176Z',wash(-207,-175,'#c6c1d2','#fff8e9'),'#33243c',4)
    for(const y of [-163,-122]){
      oval(43,y,11.8,12,gold(y-11,y+13),'#241529',3)
      oval(40,y-5,4,3,'#fffccd')
    }
    end()
  }
  shape('M0 -200 Q-18 -187 -13 -168 Q-12 -154 0 -150 Q12 -154 13 -168 Q18 -187 0 -200',
    wash(-194,-149,'#062183','#2455ed'),'#041747',4)
  shape('M-108 -97 Q0 -91 108 -97 L108 -67 Q0 -60 -108 -67Z',
    wash(-97,-65,'#2a3155','#161931','#0b0d1a'))
  box(-30,-100,60,40,8,gold(-100,-60),'#1d1424',4)
  box(-16,-91,32,21,4,'#482639',null)
}

// The sleeve pivots about the shoulder. The paw follows its own delayed wrist angle.
function arm(p,s,hands){
  const wave=p.arm*s, sit=p.sit
  const lift=sin(p.handPhase-s*.27)
  // Leave room for the rising boot when both limbs are on the same side.
  const clearance=p.energy*unit((1-s*p.kick)*.5)*ramp(-.2,.65,wave)
  const theta=mix(.63+.07*p.shake,-.545+wave*.34+.032*lift-.295*clearance,sit)
  const reach=mix(133,181,sit)-12*wave*wave+5*p.recoil
  const sx=89*s+p.lean*158, sy=p.hip-p.length*185+s*89*p.lean
  const wx=sx+s*reach*cos(theta), wy=sy+reach*sin(theta)
  if(!hands){
    at(sx,sy,s*theta,s*reach/143,1)
    shape('M-5 -35 Q59 -27 139 -33 L139 30 Q49 36 -7 35 Q-47 1 -5 -35Z',
      wash(-33,32,'#3d72ff','#2145d6','#0f2587'),ink,6)
    shape('M105 -32 Q113 -2 106 31 L137 30 Q144 -2 137 -33Z',
      wash(-34,31,'#2c5ceb','#0b2478','#080e45'),'#12153a',3.6)
    line('M112 -29 Q119 0 113 28','#ffc938',4.4)
    end()
    return
  }
  at(wx,wy,s*(theta+.13+.13*lift*sit),s,1)
  shape('M0 -23 C17 -55 30 -64 40 -54 Q48 -48 39 -32 L63 -46 C84 -56 95 -35 77 -22 L66 -12 C99 -19 105 9 84 14 L63 17 C85 29 70 53 49 43 L23 33 Q-5 40 -4 11Z',
    glow(42,-38,85,'#f1ecff','#c9bfd6','#9386aa'),ink,5.9)
  end()
  if(sit>.98 && abs(wave)>.61){
    at(wx,wy,s*theta,s,1)
    c.globalAlpha=ramp(.61,.95,abs(wave))*.8
    shape('M103 -33 Q122 -9 106 24 Q133 -7 103 -33Z',ink,null)
    shape('M125 -27 Q138 -8 126 8 Q146 -10 125 -27Z',ink,null)
    end()
  }
}

function leg(p,s,behind){
  const spread=p.spread
  const raised=p.energy*Math.pow(unit((1-s*p.kick)/2),1.12)
  const x=mix(54,173,spread)+raised*20
  const y=mix(717,680,spread)-p.recoil*18-raised*89
  const pitch=mix(0,.84-.52*raised,spread)
  at(0,0,0,s,1)
  // A short thigh joins the standing cuff to the trousers. Once seated,
  // the rounded knee projects forward with the visible trouser leg.
  const top=p.hip-45
  if(behind){
    const thigh='M49 '+top+' L'+x+' '+(y-41)
    c.globalAlpha=1-ramp(.56,.90,spread)
    line(thigh,ink,74)
    line(thigh,wash(top,top+77,'#2447df','#0a2275'),64)
    end()
    return
  }
  if(spread>.06){
    const f=ramp(.06,.72,spread)
    c.save()
    c.globalAlpha=ramp(.06,.35,spread)
    const anchor=mix(56,88,f)
    const d='M'+anchor+' '+(p.hip-48)+' Q'+(x*.7)+' '+(p.hip-38-77*raised)+' '+x+' '+(y-26*(1-spread))
    const width=64+31*f
    line(d,ink,width+10)
    line(d,wash(y-45,y+76,'#3256eb','#1d38aa','#0b216a'),width)
    c.restore()
  }
  // The toe turns towards camera as the knee comes up. The bottom edge
  // of the pitched sole touches the floor only on the low beat.
  at(x,y,pitch)
  const cx=-29*spread
  at(cx,-5*spread,0,1+.10*spread,1+.05*spread)
  box(-40,-45,81,65,14,wash(-46,10,'#f47d37','#a63620','#802415'),ink,5)
  box(-45,-48,90,18,8,wash(-48,-30,'#ffad63','#df5329'),'#401224',4)
  end()
  const h=31+51*spread+raised*8
  const bw=55+14*spread
  at(-8*spread,0)
  const curve=mix(25,66,spread)
  box(-bw,-h,bw*2,h*2,curve,wash(-h,h,'#ff8743','#da4525','#85212a'),'#2e0e21',5)
  if(spread>.3){
    c.globalAlpha=ramp(.3,1,spread)
    line('M-58 -21 Q-54 '+(-h+13)+' -15 '+(-h+10),'#ffa373',6)
  }else{
    line('M-38 -13 Q-35 -21 -18 -24','#ffa373',4)
  }
  end()
  const soleH=mix(9,h-8,spread)
  const soleW=mix(55,59,spread)
  at(10*spread,mix(24,0,spread))
  const r=mix(9,60,spread)
  box(-soleW,-soleH,2*soleW,2*soleH,r,wash(-soleH,soleH,'#933b57','#58182f','#35152e'),'#230f26',5)
  if(spread>.3){
    c.globalAlpha=ramp(.3,.98,spread)
    line('M-43 -21 Q-42 -54 -10 '+(-soleH+9)+' Q10 '+(-soleH+7)+' 26 '+(-soleH+16),'#b95562',4)
  }
  end()
  end()
  if(raised>.72){
    c.globalAlpha=.95*ramp(.72,.97,raised)
    at(x+93,y+8)
    shape('M0 -43 Q29 4 3 51 Q41 5 0 -43 M24 -26 Q42 6 25 32 Q55 6 24 -26',ink,null)
    end()
  }
  end()
}

// Kick period starts at the current six simulation steps per side.
// Integrate frequency across the change of expression to avoid a jump in phase.
function motion(time){
  const t=time
  const land=bump(.687,.041,t)
  const recoil=bump(.573,.071,t)
  const fall=ramp(.555,.686,t)
  const sit=ramp(.485,.705,t)
  const spread=ramp(.51,.695,t)
  const shut=ramp(.533,.60,t), dizzy=ramp(2.64,2.74,t)
  const after=max(0,t-2.58)
  const phase=tau*((t-.90)/.198-1.30*(after-.29*(1-exp(-after/.29))))
  const energy=ramp(.702,.862,t)*(1-.47*bump(2.635,.1,t))*(1-.22*ramp(4.22,4.85,t))
  const kick=cos(phase)
  const handPhase=phase*.5-.19
  const arm=cos(handPhase-.92*ramp(2.52,2.88,t))*energy
  const tremor=sin(t*76)*(1-sit)*(.32+.95*exp(-6*t))
  const rock=mix(energy*cos(handPhase*.67+.19),-.95,ramp(4.715,4.86,t))
  const lean=.092*rock+.008*tremor
  const hip=670+75*fall-20*recoil
  const length=1-.04*sit-.20*land+.074*bump(.783,.051,t)+.018*arm*arm+.045*bump(.083,.065,t)
  const angle=.203*rock+.022*tremor+.062*dizzy*sin(t*15)
  const headX=lean*205+4*tremor
  const headY=hip-211*length-157+21*land+5*arm*arm+3*rock-7*bump(2.77,.075,t)
  return {time,shut,dizzy,hip,length,lean,angle,sit,spread,energy,kick,arm,handPhase,recoil,
    headX,headY,shake:tremor,land,
    ear:energy*sin(phase*.337+.19)+tremor,
    hatY:-20*bump(.095,.079,t)-27*bump(.595,.062,t)+7*land-11*bump(.768,.052,t)-12*bump(2.77,.09,t)-5*arm*arm,
    hatAngle:.04*tremor-.06*energy*sin(phase*.34)-.125*dizzy}
}
function accents(p){
  const t=p.time
  const spark=ramp(-.06,.073,t)*(1-ramp(.41,.538,t))
  if(spark>0){
    for(const s of sides){
      at(s*141,52+p.shake*3,.39*s,s*spark,spark)
      shape('M-16 -37 L18 -29 L5 -4 L24 -2 L-19 41 L-6 8 L-28 5Z',gold(-30,37),ink,5)
      end()
    }
  }
  const orbit=ramp(2.68,2.86,t)
  if(orbit>0){
    at(p.headX,p.headY-282+.5*p.hatY,-.073,orbit,orbit)
    const r=(t-2.75)*tau*.85
    for(const s of sides){
      const a=s>0?r:r+PI
      const arc=new Path2D()
      arc.ellipse(0,0,147,30,0,a-1.8,a-.1)
      paint(arc,null,'#a36710',5)
      paint(arc,null,'#ffc21b',2.4)
      const k=.94+.17*sin(a)
      at(147*cos(a),30*sin(a),2*a,k,k)
      star(29)
      end()
    }
    end()
  }
  const u=unit((t-.667)/.19)
  if(u>0 && u<1){
    for(const s of sides){
      at(s*(219+103*u),724-44*sin(u*PI),.16*s,s,1)
      c.globalAlpha=sin(u*PI)
      shape('M0 0 L34 -29 L28 -7 L65 -14 L18 17Z','#ffbd3e',ink,4)
      end()
    }
  }
}
window.drawPose=function(canvas,time,background='paper'){
  c=canvas.getContext('2d')
  c.save()
  c.setTransform(canvas.width/850,0,0,canvas.height/850,425*canvas.width/850,42*canvas.height/850)
  c.lineJoin=c.lineCap='round'
  c.clearRect(-425,-42,850,850)
  if(background!=='clear'){
    c.fillStyle=glow(-60,269,708,'#fffdf8','#fff8eb','#f6e7cf')
    c.fillRect(-425,-42,850,850)
  }
  const p=motion(time)
  oval(0,749,225+58*p.sit+23*p.land,17,'#62244040')
  oval(0,748,105+59*p.sit,8,'#4a183537')
  for(const s of sides) arm(p,s,false)
  for(const s of sides) leg(p,s,true)
  at(0,p.hip,p.lean,1+.10*p.land,p.length)
  tunic()
  end()
  for(const s of sides) leg(p,s,false)
  at(p.headX,p.headY,p.angle,1+.063*p.land,1-.082*p.land)
  head(p)
  end()
  for(const s of sides) arm(p,s,true)
  accents(p)
  c.restore()
}
})()
