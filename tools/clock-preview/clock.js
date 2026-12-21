'use strict'
const $=id=>document.getElementById(id),tau=2*Math.PI,cap=(x,a=0,b=1)=>Math.min(b,Math.max(a,x)),smooth=x=>(x=cap(x),x*x*(3-2*x))
const ar=x=>String(x).replace(/\d/g,c=>'٠١٢٣٤٥٦٧٨٩'[+c]),pad=x=>String(x).padStart(2,'0')
const models=['ساعة الفيروز','ساعة العاج','ساعة الفضة','ساعة الذهب','مدار القمر','سكينة']
const styles=[
['رمل الكهرمان','#df9b44','#ffedae',0,0,0,0,0],
['الرمل المضيء','#16c9bf','#9fffea',-1.08,.31,.81,.78,0],
['رمل الورد','#df557d','#ffcdd9',.11,-.46,.49,.25,10],
['غبار النجوم','#8b68ec','#e0d5ff',-.51,-.43,1.05,.72,25],
['جمر الغروب','#ef5923','#ffd385',.37,-.57,-.34,.62,45],
['ثلج القمر','#84c5ef','#eafaff',-.63,.18,1.12,.62,120]]
const reduced=matchMedia('(prefers-reduced-motion: reduce)')
const loaded=new Map(),colours=new Map()
let model=5,grain=0,seconds=20,mode='ready',anchor=0,held=0,last='',flipStart=0,turnFrom=0,scrub=0,bend=0,lean=0,drag=null,loop=0
function get(n){
 let im=loaded.get(n)
 if(!im){im=new Image();loaded.set(n,im);im.onload=()=>{if(!loop)step(performance.now())};im.src=assets[n]}
 return im
}
function can(w,h){let b=document.createElement('canvas');b.width=w;b.height=h;return b}
const widths=[.034,.040,.065,.107,.162,.223,.284,.337,.384,.423,.454,.478,.495,.505,.507,.504,.494,.477,.451,.409,.352]
const cos=Math.cos,sin=Math.sin,elev=11*Math.PI/180
const unit=z=>13/((13-sin(elev)*(z+.070))*3.12),pos=z=>.5-cos(elev)*(z+.07)*unit(z)
function bitmap(n,id=grain){
 const img=get(n);if(!img.complete||!img.naturalWidth)return null
 if(!id||n[0]==='m')return img
 const key=n+':'+id
 if(colours.has(key))return colours.get(key)
 let W=img.naturalWidth,H=img.naturalHeight
 const c=can(W,H),g=c.getContext('2d',{willReadFrequently:true})
 g.drawImage(img,0,0)
 const isTurn=n[0]==='t',a=isTurn?(+n.slice(-2))*Math.PI/30:0,C=cos(a),S=sin(a)
 const plane=g.getImageData(0,0,W,H),px=plane.data,[,,,red,green,blue]=styles[id]
 for(let y=0,o=0;y<H;y++)for(let x=0;x<W;x++,o+=4){
  if(!px[o+3])continue
  let z=px[o]-px[o+2];if(!z)continue
  if(isTurn){
   const X=(x/W-.5)*3.36,Z=(.5-y/H)*3.36/cos(elev)-.07
   const r=C*X-S*Z,h=-(S*X+C*Z)
   if(h<.06||h>1.01)continue
   if(Math.abs(r)>widths[Math.round(h*20)]+.023)continue
  }
  px[o]+=red*z;px[o+1]+=green*z;px[o+2]+=blue*z
 }
 g.putImageData(plane,0,0)
 colours.set(key,c)
 while(colours.size>20)colours.delete(colours.keys().next().value)
 return c
}
function warm(k){
 get('m'+k+'_back');get('m'+k+'_front')
 for(let i=1;i<=29;i++)get('t'+k+'_'+pad(i))
}
function circle(g,x,y,r,c,line=0){
 g.beginPath();g.arc(x,y,Math.max(.01,r),0,tau)
 if(line){g.lineWidth=line;g.strokeStyle=c;g.stroke()}else{g.fillStyle=c;g.fill()}
}
function halo(g,x,y,r,hex,o){
 if(o<=0)return
 const q=g.createRadialGradient(x,y,0,x,y,r)
 q.addColorStop(0,hex+Math.round(cap(o)*255).toString(16).padStart(2,'0'));q.addColorStop(1,hex+'00')
 circle(g,x,y,r,q)
}
function sky(canvas){
 const g=canvas.getContext('2d'),w=canvas.width,h=canvas.height
 const bg=g.createLinearGradient(0,0,0,h)
 for(let [p,c] of [[0,'#041426'],[.32,'#0a3044'],[.69,'#145963'],[.82,'#114650'],[1,'#061628']])bg.addColorStop(p,c)
 g.fillStyle=bg;g.fillRect(0,0,w,h)
 let seed=312,rnd=()=>((seed=seed*16807%2147483647)/2147483647)
 halo(g,w*.47,h*.36,Math.min(w,h)*.55,'#158588',.32)
 for(let i=0;i<90;i++){
  const x=rnd()*w,y=rnd()*h*.74
  if(Math.hypot(x-w*.5,y-h*.4)>w*.31)circle(g,x,y,w*(.00037+rnd()*.0014),'rgba(255,238,195,'+(.24+.48*rnd())+')')
 }
 const moon=Math.min(w,h)*.026, x=w*.122,y=h*.71
 halo(g,x,y,moon*3.8,'#ebc072',.29)
 g.save();circle(g,x,y,moon,'#dbbc7f');circle(g,x+moon*.39,y-moon*.31,moon*.94,'#0a444f');g.restore()
 for(let i=0;i<5;i++){
  g.beginPath();g.moveTo(0,h)
  for(let j=0;j<=180;j++){
   const u=j/180,p=.796+.038*i+.024*sin(u*7+2*i)+.02*cos(u*15+3*i)+.007*sin(u*37*i+4*i)-.1*Math.abs(.5-u)
   g.lineTo(u*w,(p+rnd()*.0025)*h)
  }
  g.lineTo(w,h);g.closePath();g.fillStyle=['#12434e','#103945','#0c2d3e','#092436','#061a2b'][i];g.fill()
 }
}
function compass(g,d,p){
 const r=d*.447,m=d*.00095
 const gold='#f5d69d',mint='#92e7d6'
 circle(g,0,0,r,'#e6c58299',m);circle(g,0,0,r*1.067,'#97f4db44',m)
 g.strokeStyle='#d6c29189';g.lineWidth=m;g.beginPath()
 for(let i=0;i<60;i++){
   const a=tau*i/60,X=sin(a)*r,Y=-cos(a)*r,k=i%5?.965:.928
   g.moveTo(X*k,Y*k);g.lineTo(X*.989,Y*.989)
 }
 g.stroke()
 if(p>0){
   g.beginPath();g.arc(0,0,r,-tau/4,tau*p-tau/4);g.strokeStyle=gold;g.lineWidth=m*3.3;g.stroke()
   const x=sin(tau*p)*r,y=-cos(tau*p)*r;halo(g,x,y,d*.04,'#ffda8b',.6);circle(g,x,y,d*.007,'#ffeabe')
 }
 for(let j=1;j<=4;j++){
  const a=j*tau/4,x=sin(a)*r*1.067,y=-cos(a)*r*1.067,z=d*.017,on=p>=j/4
  if(on)halo(g,x,y,z*3,'#80f4cf',.5)
  circle(g,x,y,z*1.24,'#082739');circle(g,x,y,z*1.23,on?mint:'#d1b77e',m)
  g.beginPath()
  for(let i=0;i<16;i++){const q=i*tau/16,v=i%2?z*.56:z;g.lineTo(x+sin(q)*v,y-cos(q)*v)}
  g.closePath();g.fillStyle=on?mint:gold;g.fill();circle(g,x,y,z*.34,on?'#fff':'#143546')
 }
}
function moment(f){
 if(f<=0)return 0;if(f>=1)return 48
 let lo=0,hi=1
 for(let i=0;i<22;i++){const u=(lo+hi)/2;if(u-sin(tau*u)*.86/tau<f)lo=u;else hi=u}
 return (lo+hi)*24
}
function sprite(g,n,cols,rows,i,x,y,w,h,crop=1){
 const im=bitmap(n);if(!im)return
 const sw=im.width/cols,sh=im.height/rows
 g.drawImage(im,i%cols*sw,Math.floor(i/cols)*sh,sw,sh*cap(crop),x,y,w,h)
}
function draw(g,k,id,d,h,frac,t=0,flow=false,angle=180,tilt=0,head=1){
 const face=Math.round(cap(Math.abs(angle)/6,0,30))
 if(face>0&&face<30){
   let img=bitmap('t'+k+'_'+pad(face),id)
   if(img){
     const side=h*3.36/3.12
     g.save();g.scale(Math.sign(angle),1);g.rotate((Math.abs(angle)-face*6)*tau/360)
     g.drawImage(img,-side/2,-side/2,side,side);g.restore();return
   }
 }
 const f=face===0?1:frac
 const mag=moment(f),i=Math.floor(mag),u=mag-i
 const at=a=>a[i]+((a[i+1]??a[i])-a[i])*u
 const low=at(profiles.peak),pit=at(profiles.pit),wide=at(profiles.wide)
 const Y=z=>(pos(z)-.5)*h,unitPx=unit(-.5)*h
 const color=styles[id],glow=color[6]
 const base=[-.31*h,-.5*h,h*.62,h],glass=[base[0]+base[2]*170/769,base[1]+h*156/1240,base[2]*430/769,h*874/1240]
 function stamp(name,box){const b=bitmap(name,id);if(b)g.drawImage(b,...box)}
 if(d>225){
  halo(g,0,Y(pit*.8),h*.34,color[1],.27*glow*Math.sqrt(1-f))
  halo(g,0,Y(low-Math.min(.18,f)),h*.39,color[1],.27*glow*Math.sqrt(f))
 }
 stamp('m'+k+'_back',base)
 if(u<.001||i===48||h<160)stamp('b'+pad(i),glass)
 else{
  const blend=blendLayer
  if(blend.width!==Math.ceil(glass[2])||blend.height!==Math.ceil(glass[3])){blend.width=Math.ceil(glass[2]);blend.height=Math.ceil(glass[3])}
  const q=blend.getContext('2d'),a=bitmap('b'+pad(i),id),b=bitmap('b'+pad(i+1),id)
  q.clearRect(0,0,blend.width,blend.height);q.globalCompositeOperation='source-over';q.globalAlpha=b?1-u:1
  if(a)q.drawImage(a,0,0,blend.width,blend.height)
  q.globalCompositeOperation='lighter';q.globalAlpha=a?u:1
  if(b)q.drawImage(b,0,0,blend.width,blend.height)
  g.drawImage(blend,...glass)
 }
 if(flow&&f<1&&head>0){
   const a=Y(-.055),depth=Math.min(.93,(-.055-low)/(1-.613*Math.abs(Math.tan(tilt)))),fall=Math.min(depth,1.05*head*head)
   const b=Y(-.055-fall),len=(b-a)/cos(tilt),dx=-Math.tan(tilt)*(b-a),j=Math.floor(t*30)%40
   g.save();g.translate(0,a);g.rotate(tilt)
   g.fillStyle=color[1]+'45';g.fillRect(-unitPx*.016,0,unitPx*.032,len)
   sprite(g,'fall',40,1,j,-22/430*unitPx,0,44/430*unitPx,len+.006*unitPx,fall*430/410)
   for(let m=0;m<19;m++){
    const age=(t/.136+m*.618034)%1,z=1.05*age*age
    if(z>=fall)continue
    circle(g,sin(m*17)*(.003+.017*age)*unitPx,(Y(-.055-z)-a)/cos(tilt),unitPx*(.0025+(m%3)*.00115),color[2]+'e1')
   }
   g.restore()
   if(fall>=depth){
     const q=unitPx/430
     sprite(g,'land',8,5,j,dx-150*q,b-56*q,300*q,170*q)
     halo(g,dx,b,unitPx*(.113+.011*sin(t*11)),color[2],.65*glow)
   }
   if(wide>.05){
     const m=wide*unit(pit)*h/150
     sprite(g,'slide',5,8,j,-154*m,Y(pit)-117.7*m,308*m,58*m)
   }
 }
 stamp('m'+k+'_front',base)
}
const blendLayer=can(1,1)
function faceArt(c,k,id,p,t,flow,angle,tilt,head=1){
 const g=c.getContext('2d'),d=c.width
 g.clearRect(0,0,d,d);g.save();g.translate(d/2,d/2)
 compass(g,d,p)
 g.save();g.translate(0,d*.336);g.scale(1,.17);halo(g,0,0,d*.25,'#000712',.55);g.restore()
 draw(g,k,id,d,d*.772,p,t,flow,angle,tilt,head)
 g.restore()
}
function sizes(){
 for(const el of [$('clock'),$('landscape')]){
  const box=el.getBoundingClientRect(),ratio=cap(devicePixelRatio,1.5,2.25)
  el.width=Math.round(box.width*ratio);el.height=Math.round(box.height*ratio)
 }
 sky($('landscape'));step(performance.now())
}
function timeLabel(n){
 let hh=Math.floor(n/60),ss=n%60
 return ar(pad(hh)+':'+pad(ss))
}
const triangle='<svg viewBox="0 0 24 24" fill="currentColor"><path d="M6 4l14 8-14 8z"/></svg>'
const pause='<svg viewBox="0 0 24 24" fill="currentColor"><path d="M6 4h4v16H6zm8 0h4v16h-4z"/></svg>'
function stateLabels(){
 const message={ready:'اقلب الساعة',run:'توقّف مؤقتًا',pause:'تابع',done:'جولة أخرى',turn:'تبدأ الآن'}
 $('play').innerHTML=(mode==='run'?pause:triangle)+message[mode]
 $('call').textContent={ready:'المس الساعة أو أدرها بإصبعك',turn:'تنقلب الساعة',run:'الوقت المتبقّي',pause:'توقّف مؤقّت',done:'اكتملت المعاينة'}[mode]
 $('play').disabled=mode==='turn'
 $('frame').setAttribute('aria-label',message[mode])
}
const elapsed=now=>Math.min(seconds*1000,held+(mode==='run'?Math.max(0,now-anchor):0))
function step(now){
 if(loop){cancelAnimationFrame(loop);loop=0}
 if(document.hidden)return
 let a=mode==='ready'?scrub:180
 if(mode==='turn'){
  const u=(now-flipStart)/900
  a=turnFrom+((turnFrom<0?-180:180)-turnFrom)*smooth(u)
  if(u>=1){mode='run';anchor=flipStart+900;held=0;stateLabels()}
 }
 let m=elapsed(now)
 if(mode==='run'&&m>=seconds*1000){mode='done';held=seconds*1000;stateLabels()}
 let f=mode==='done'?1:m/(seconds*1000)
 const txt=timeLabel(Math.ceil((seconds*1000-m)/1000))
 if(last!==txt){last=txt;$('digits').innerHTML=Array.from(txt,c=>'<span class="'+(c===':'?'dot':'')+'">'+c+'</span>').join('')}
 bend+=.15*(lean-bend)
 faceArt($('clock'),model,grain,f,m/1000,mode==='run'&&!reduced.matches,a,bend,cap((now-anchor)/136))
 if(['run','turn'].includes(mode)||Math.abs(lean-bend)>.001)loop=requestAnimationFrame(step)
}
function restart(){
 mode='ready';held=0;anchor=0;scrub=0;bend=lean=0
 stateLabels();step(performance.now())
}
function toggle(){
 const now=performance.now()
 if(mode==='turn')return
 if(mode==='run'){held=elapsed(now);mode='pause'}
 else if(mode==='pause'){mode='run';anchor=now}
 else{
  held=0;turnFrom=mode==='ready'?scrub:0;flipStart=now
  if(reduced.matches){mode='run';anchor=now}else mode='turn'
  scrub=0
 }
 stateLabels();step(now)
}
function swatch(c,item){
 const g=c.getContext('2d'),r=c.width/2
 const t=g.createRadialGradient(r*.68,r*.68,0,r*.68,r*.68,r*1.52)
 t.addColorStop(0,item[2]);t.addColorStop(.56,item[1]);t.addColorStop(1,'#061b28');circle(g,r,r,r,t)
 for(let j=0;j<77;j++){
  const a=j*2.39996,d=Math.sqrt((j+.5)/77)*r*.86
  circle(g,r+cos(a)*d,r+sin(a)*d,r*(.014+(j%4)*.009),j%4?item[2]+'7a':'#00000019')
 }
}
function thumbnail(k){
 const c=$('thumb'+k),g=c.getContext('2d')
 g.clearRect(0,0,c.width,c.height);g.save();g.translate(c.width/2,c.height/2)
 draw(g,k,grain,c.width,c.height,.39);g.restore()
}
function refresh(){
 $('active').innerHTML=models[model]+'<span>·</span>'+styles[grain][0]
 for(let i=0;i<6;i++){
  $('m'+i).setAttribute('aria-pressed',String(i===model));$('s'+i).setAttribute('aria-pressed',String(i===grain));thumbnail(i)
 }
 const unlock=$('sands').hidden?[0,300,1500,5000,0,0][model]:styles[grain][7]
 $('status').textContent=unlock?($('sands').hidden?'تُفتح في التطبيق عند جمع '+ar(unlock)+' حبّة.':'يتاح بعد '+ar(unlock)+' دقيقة قراءة محفوظة.'):'متاح من أول جلسة.'
 step(performance.now())
}
function tab(isSand){
 $('cases').hidden=isSand;$('sands').hidden=!isSand
 $('casesTab').setAttribute('aria-pressed',String(!isSand))
 $('sandsTab').setAttribute('aria-pressed',String(isSand));refresh()
}
async function initialize(){
 for(let i of [5,0,4,1,2,3]){
  const b=document.createElement('button');b.id='m'+i
  b.innerHTML='<canvas id="thumb'+i+'" width="154" height="248"></canvas>'+models[i]
  b.onclick=()=>{model=i;warm(i);refresh()};$('cases').appendChild(b)
 }
 for(let i=0;i<6;i++){
  const b=document.createElement('button');b.id='s'+i
  b.innerHTML='<canvas class="swatch" width="146" height="146"></canvas>'+styles[i][0]
  b.onclick=()=>{grain=i;refresh()};$('sands').appendChild(b)
  swatch(b.firstChild,styles[i])
 }
 $('casesTab').onclick=()=>tab(false);$('sandsTab').onclick=()=>tab(true)
 $('play').onclick=toggle;$('restart').onclick=restart
 for(const b of $('times').children)b.onclick=()=>{
  if(seconds===+b.dataset.sec)return
  for(const item of $('times').children)item.setAttribute('aria-pressed',String(item===b))
  seconds=+b.dataset.sec;restart()
 }
 const f=$('frame')
 f.onpointerdown=e=>{
  if(mode==='turn')return
  const box=f.getBoundingClientRect()
  drag={x:e.clientX,y:e.clientY,cx:box.left+box.width/2,cy:box.top+box.height/2,moved:false}
  drag.a=Math.atan2(e.clientY-drag.cy,e.clientX-drag.cx)
  f.setPointerCapture(e.pointerId)
 }
 f.onpointermove=e=>{
  if(!drag)return
  if(Math.hypot(e.clientX-drag.x,e.clientY-drag.y)<6&&!drag.moved)return
  drag.moved=true
  const a=Math.atan2(e.clientY-drag.cy,e.clientX-drag.cx)
  if(mode==='ready'){scrub=cap(scrub+((a-drag.a+tau*1.5)%tau-Math.PI)*180/Math.PI,-179,179)}
  else lean=cap((drag.x-e.clientX)/440,-.19,.19)
  drag.a=a;step(performance.now())
 }
 f.onpointerup=e=>{
  if(!drag)return
  const moved=drag.moved;drag=null;lean=0
  if(!moved||(mode==='ready'&&Math.abs(scrub)>70))toggle()
  else {scrub=0;step(performance.now())}
 }
 f.onpointercancel=()=>{drag=null;lean=scrub=0;step(performance.now())}
 f.onclick=e=>{if(!e.detail)toggle()}
 window.addEventListener('resize',sizes);document.addEventListener('visibilitychange',()=>step(performance.now()))
 sizes();stateLabels()
 const first=['fall','slide','land','b48','b00','b'+pad(Math.floor(moment(.39)))]
 for(let k=0;k<6;k++)first.push('m'+k+'_front','m'+k+'_back')
 await Promise.all(first.map(n=>get(n).decode()))
 refresh();warm(model)
 for(let i=1;i<48;i++)get('b'+pad(i))
 document.body.dataset.ready='yes'
}
initialize()
