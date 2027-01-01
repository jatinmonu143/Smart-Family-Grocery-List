// Landscape Play preview. All product pixels come from decoded ADB video frames.
// Screen crops preserve proportions. Source indices compress loading delays, not the actions.
const path=require('path'),fs=require('fs'),{spawn,spawnSync}=require('child_process'),{once}=require('events')
const play=path.resolve(__dirname,'../..'),root=path.dirname(play),cache=root+'/build/play-video'
const work=cache+'/work',dest=play+'/promo_video',W=1920,H=1080,FPS=30
const {createCanvas,loadImage,GlobalFonts}=require(root+'/build/reels/work/node_modules/@napi-rs/canvas')
for (let family of ['Serif','Copy','Head','Label']) GlobalFonts.registerFromPath(work+'/'+family+'.ttf','Promo'+family)
const frames=createCanvas(W,H),g=frames.getContext('2d'),art={}, clips={}
const file=dest+'/Smart-Family-Grocery-List-Promo.mp4'
const PI=Math.PI,clamp=x=>Math.min(1,Math.max(0,x)), mix=(a,b,k)=>a+(b-a)*k
const smooth=u=>u*u*(3-2*u), out=u=>1-(1-u)**3, bounce=u=>1+2.22*(u-1)**3+1.22*(u-1)**2
const frac=(t,a,b)=>clamp((t-a)/(b-a)), ease=(t,a,b)=>smooth(frac(t,a,b))
function curve(t,K,fn=smooth){
  let i=K.findIndex(v=>v[0]>t)
  if(i<1)return K[i===0?0:K.length-1].slice(1)
  const a=K[i-1],b=K[i],k=fn(frac(t,a[0],b[0]))
  return a.slice(1).map((v,j)=>mix(v,b[j+1],k))
}
function rgb(a,b,k) {
  return 'rgb('+[1,3,5].map(j=>Math.round(mix(parseInt(a.substring(j,j+2),16),parseInt(b.substring(j,j+2),16),k))).join(',')+')'
}
const pine=['#074e39','#0d7047','#fffdf1','#def89a','#fdd26b','#187c51']
const peach=['#ffe6cf','#ffb995','#123c2c','#13613c','#c64521','#ffaf80']
const mint=['#e1f9df','#a0e2c3','#083e31','#106440','#e97939','#8dd6ad']
const deep=['#083e39','#006150','#fffdf1','#ffe397','#ffcb64','#117463']
const lemon=['#fff1b9','#ffd373','#103f31','#135d3c','#c04520','#ffc45f']
const cloud=['#e8fce3','#ace3be','#0c4134','#0f603a','#ec8637','#93d7aa']
const scenes=[
 {begin:0,end:4.5,pal:pine,txt:['Plan groceries','together.'],items:['orange','leaves'],side:1},
 {begin:4.5,end:9,pal:peach,txt:['Add favorites','in a tap.'],items:['tomato','leaf'],side:1},
 {begin:9,end:15,pal:mint,txt:['Tick items off.','See the total.'],items:['carrot','orange'],side:-1},
 {begin:15,end:19.5,pal:deep,txt:['Your list works','offline.'],items:['loaf','pear'],side:-1},
 {begin:19.5,end:23.5,pal:lemon,txt:['See what’s','left to spend.'],items:['pear','carrot'],side:1},
 {begin:23.5,end:27.5,pal:cloud,txt:['Compare','monthly totals.'],items:['orange','tomato'],side:1},
 {begin:27.5,end:30,pal:pine,side:1}
]
// Time in seconds, followed by the source frame. Hold the UI while the camera moves.
const cuts={
  6:[[0,0],[.93,0],[1.05,3],[2.93,3],[3.17,6],[4.36,6],[4.54,9]],
  4:[[4.54,0],[4.97,0],[5.22,8],[5.57,9],[5.84,13],[6.34,14],[6.57,17],[7.05,17],[7.28,37],[7.46,39]],
  2:[[8.6,0],[9.62,1],[9.95,1],[10.03,2],[10.22,16],[10.42,19],[11.43,19],[11.53,20],[11.76,40],[11.94,45],[12.94,45],[13.05,46],[13.23,56],[13.43,62],[13.94,62],[14.51,71],[14.97,77]],
  5:[[14.6,0],[15.56,0],[15.75,3],[16.53,3],[16.88,9],[17.48,9],[17.67,23],[17.9,26],[18.43,26],[18.66,44],[18.89,51]],
  3:[[19.2,0],[21.32,0],[21.8,4],[22.59,4],[23.14,15],[23.5,16],[23.56,17],[23.77,19],[24.75,19],[25.7,35]]
}
// time, screen width, top-to-bottom pan, height. The phone never distorts.
const cameras=[
 [[0,558,0,992],[.88,547,0,972],[1.1,548,0,973],[1.83,785,.29,952],[2.2,790,.29,950],[2.86,764,1,955],[3.03,764,1,955],[3.71,828,0,950],[4.55,851,0,945]],
 [[4.5,851,0,945],[5.36,860,0,947],[5.78,800,.07,944],[6.25,810,.09,945],[6.94,885,0,939],[7.83,892,0,941],[9.35,856,0,948]],
 [[8.6,652,0,974],[9.82,850,.275,948],[10.33,855,.275,946],[11.11,870,0,943],[11.92,871,0,943],[12.85,861,0,945],[13.3,859,0,948],[14.09,810,.33,947],[15.32,831,.39,954]],
 [[14.65,774,0,953],[15.53,824,0,956],[15.73,825,0,956],[16.37,828,1,947],[16.82,829,1,948],[17.35,828,0,948],[18.8,848,0,951],[19.9,832,0,946]],
 [[19.15,790,0,960],[20.75,904,0,950],[21.08,904,0,950],[21.86,859,.59,944],[22.43,859,.59,944],[23.15,847,0,946],[23.56,843,0,948]],
 [[23.5,843,0,948],[24.64,713,.84,964],[25.7,859,0,944],[27.85,898,0,955]]
]
const cues={
  6:[[.95,0],[2.99,1],[4.38,2]],
  4:[[4.98,0],[5.57,1],[6.34,2],[7.01,3]],
  2:[[10,0],[11.5,1],[13,2],[13.96,3,.56]],
  5:[[15.57,0],[16.57,1],[17.46,2],[18.43,3]],
  3:[[21.29,0,.54],[22.6,1,.52],[23.54,2],[24.77,3,.88]]
}
function take(s,t){return s===0||s===1&&t<4.55?6:s===1?4:s===2?2:s===3?5:3}
async function getShot(id,t){
  const k=Math.round(curve(t,cuts[id],x=>x)[0]),a=clips[id]
  if(k!==a.index){a.pic=await loadImage(work+'/'+id+'/'+('00'+k).slice(-3)+'.png');a.index=k}
  return a.pic
}
function placed(x,y,a,z,fn){g.save();g.translate(x,y);g.rotate(a);g.scale(z,z);fn();g.restore()}
function rect(x,y,w,h,r,fill,stroke,sw=1){
  g.beginPath();g.roundRect(x,y,w,h,r)
  if(fill){g.fillStyle=fill;g.fill()}
  if(stroke){g.lineWidth=sw;g.strokeStyle=stroke;g.stroke()}
}
function circle(x,y,r,fill,stroke,sw=1){
  g.beginPath();g.arc(x,y,r,0,PI*2)
  if(fill){g.fillStyle=fill;g.fill()}
  if(stroke){g.lineWidth=sw;g.strokeStyle=stroke;g.stroke()}
}
function prop(n,x,y,size,a=0){if(size>.02)placed(x,y,a,1,()=>g.drawImage(art[n],-size/2,-size/2,size,size))}
function font(str,name,size,max,tracking){
  function apply(s){g.font=s+'px Promo'+name;g.letterSpacing=s*tracking+'px'}
  apply(size)
  const w=g.measureText(str).width
  if(w>max)apply(size*max/w)
  return g.measureText(str).width
}
function line(str,x,y,name,size,max,col,tracking=-.044,align='left'){
  const width=font(str,name,size,max,tracking)
  g.textBaseline='alphabetic';g.textAlign=align;g.fillStyle=col;g.fillText(str,x,y)
  return width
}
function rays(x,y,angle,k,c){
  if(k<.001)return
  placed(x,y,angle,k,()=>{
    g.lineWidth=10;g.strokeStyle=c;g.lineCap='round'
    for(const j of [-1,0,1]){
      g.save();g.rotate(j*.58);g.beginPath();g.moveTo(24,0);g.lineTo(j===0?91:67,2);g.stroke();g.restore()
    }
  })
}
function stroke(x,y,width,k,col){
  if(k<=.001)return
  g.save()
  g.translate(x,y);g.beginPath()
  g.moveTo(0,0);g.quadraticCurveTo(width*.46,-25,width,0)
  g.bezierCurveTo(width*.9,-3,width*.35,-4,width*.2,14)
  g.lineCap='round';g.lineJoin='round';g.strokeStyle=col;g.lineWidth=7
  g.setLineDash([width*1.83*k,2*width]);g.stroke()
  g.restore()
}


function back(t,s,scene) {
  const {side,pal}=scene
  const cx=960+side*417, twin=(s===1||s===5)
  function paint(colours){
    const grad=g.createLinearGradient(side===1?0:W,0,side===1?1350:570,H)
    grad.addColorStop(0,colours[0]);grad.addColorStop(1,colours[1]);g.fillStyle=grad;g.fillRect(0,0,W,H)
    if(s===6)return
    g.fillStyle=colours[5];g.beginPath()
    g.ellipse(cx+side*290,545,756+26*Math.cos(1.2*t),902,-.47*side,0,PI*2);g.fill()
  }
  if(twin||s===0||s===4){
    const u=twin?s:s+1,k=ease(t,scenes[u].begin-.49,scenes[u].begin+.29)
    if(k<1)paint(scenes[u-1].pal)
    if(k>0) {
      g.save();circle(cx,535,k*1550);g.clip();paint(scenes[u].pal);g.restore()
    }
  }else paint(pal)
  if(s===6)return
  const local=t-scene.begin
  const pop=s===0?1:bounce(frac(local,-.23,.54))
  const fall=1-ease(t,scene.end-.33,scene.end+.13)
  const amp=pop*fall
  const mirror=x=>side===1?x:W-x
  prop(scene.items[0],mirror(64)-side*(1-amp)*380,1037+19*Math.sin(t*1.6),s===3?552:439,(-.55+.11*Math.cos(t*1.76))*side)
  prop('lime',mirror(185)-side*(1-amp)*220,914+15*Math.cos(t*1.6),179,side*.85+.13*Math.sin(t*1.65))
  prop('leaf',mirror(9),51+18*Math.cos(t*1.92),310,side*.94+.07*Math.cos(t*2))
  prop('lime',mirror(150),-12+17*Math.sin(t*1.6),218,1.75*side+.09*Math.cos(t*1.3))
  prop(scene.items[1],mirror(1900)+side*(1-amp)*260,157+22*Math.cos(t*1.65),355+32*Math.sin(t*.9),.69*side+.09*Math.sin(t*1.65))
  prop('leaf',mirror(1882),1025+13*Math.cos(t*2),338,-.74*side+.15*Math.sin(t*1.47))
  prop('lime',mirror(1779),1079+22*Math.sin(t*1.57),275,1.92*side+.13*Math.cos(t*2.12))
}
function brand(x,y,color){
  g.save()
  rect(x,y-51,72,72,18,null,'#ffffff6a',3);g.clip()
  g.drawImage(art.icon,x,y-51,72,72)
  g.restore()
  line('Smart Family Grocery List',x+94,y,'Label',36,570,color,-.035)
}
function words(t,s,scene){
  const {side,pal,txt,begin:b,end:e}=scene,x=side>0?134:1034
  const u=t-b,leave=ease(t,e-.33,e-.053)
  const brandIn=s===0?1:out(frac(u,.015,.29))
  const ty= s===2?447:483
  g.save()
  g.globalAlpha=(1-leave)*brandIn
  brand(x,ty-199+27*(1-brandIn)-20*leave,pal[2])
  g.restore()
  for(let j=0;j<2;j++) {
    let k=s===0?(j===0?1:frac(u,-.28,.19)):frac(u,.025+.073*j,.42+.073*j)
    if(!k||leave>=1)continue
    const scale=bounce(k)
    const y=ty+j*140
    g.save();g.globalAlpha=clamp(2*k)*(1-leave)
    g.beginPath();g.rect(x-27,y-(j?136:130),841,j?177:161);g.clip()
    const w=line(txt[j],x-(j?3:0)+17*(1-scale),y+110*(1-scale)-74*leave,j?'Serif':'Head',j?146:110,side>0?730:757,pal[2+j],j?-.039:-.057)
    g.restore()
    if(j===1&&![1,2,4].includes(s)){
      stroke(x+15,y+54,Math.min(w*.77,437),out(frac(u,.53,1.15))*(1-leave),pal[4])
    }
    if(j===0&&w<665){
      const z=bounce(frac(u,.29,.77))*(1-leave)
      rays(x+w+18,y-90,-.74,z*(.75+.05*Math.cos(t*3)),pal[4])
    }
  }
}
function touch(t,x,y,s){
  if(t<-.29||t>.135)return
  let d=out(frac(t,-.29,-.02)),r=out(frac(t,-.01,.14))
  g.save();g.globalAlpha=d*(1-r*r)
  const size=(61-21*d+31*r)*s
  circle(x,y,size,'#fbd35442','#ffffff',15)
  circle(x,y,size,null,'#ea611b',7)
  g.restore()
}
function gestures(id,t,x,y,sc,offset){
  for(const [when,idx,duration] of cues[id]){
    const v=t-when
    const [a,b,u,z]=clips[id].events[idx].coords
    if(duration&&v>-.12&&v<duration+.1){
      const amount=ease(v,0,duration)
      const xx=x+mix(a,u,amount)*sc,yy=y+(mix(b,z,amount)-offset)*sc
      g.save()
      g.globalAlpha=clamp((v+.12)/.12)*(1-ease(v,duration,duration+.1))*.8
      circle(xx,yy,22,'#f47526','#fff',5);g.restore()
    }
    if(!duration) {
      // Centre feedback on the touched list row or control.
      const focus=({2:[[100,946],[100,690],[99,693]],5:[null,null,[103,631],[103,630]]})[id]?.[idx]??[a,b]
      touch(v,x+focus[0]*sc,y+(focus[1]-offset)*sc,.92)
    }
  }
}
// Lay a second, magnified crop of a result beside the action. Never retype native UI.
function detail(pic,x,y,w,h,dx,dy,dw,k,strokeColor){
  if(k<=.001)return
  const scale=dw/w,dheight=h*scale
  g.save()
  g.globalAlpha=clamp(k*1.25)
  placed(dx+dw/2,dy+dheight/2+30*(1-k),.025*(k-1),.84+.16*k,()=>{
    const xx=-dw/2,yy=-dheight/2
    g.save();g.shadowOffsetY=17;g.shadowBlur=34;g.shadowColor='#0224142d'
    rect(xx,yy,dw,dheight,31,strokeColor,strokeColor,9)
    g.restore()
    g.save();rect(xx,yy,dw,dheight,31);g.clip()
    g.drawImage(pic,x,y,w,h,xx,yy,dw,dheight)
    g.restore()
  })
  g.restore()
}
function results(t,s,pic){
  const env=(start,end)=>bounce(frac(t,start,start+.35))*(1-ease(t,end-.26,end))
  if(s===1&&t>=7.47)detail(pic,0,1813,631,106,138,690,700,env(7.47,9.06),'#fffaea')
  if(s===2){
    // Android hides the total briefly while saving. Hold the last complete readout
    // until the following purchase total is visible in the recording.
    const active=[10.22,11.76,13.23].filter(hit=>t>=hit).length
    const bump=[10.22,11.76,13.23].reduce((v,hit)=>v+.35*Math.sin(PI*frac(t,hit,hit+.38)),0)
    detail(art.receipts[active],5,1591,300,158,1034,650,458,env(9.29,14.98)*(1+bump),'#ffffff')
  }
  if(s===4&&t<21.32)detail(pic,678,587,353,91,138,695,581,env(19.8,21.3),'#fffdeb')
}
async function show(t,s){
  const scene=scenes[s],side=scene.side
  const id=take(s,t)
  back(t,s,scene)
  const shot=await getShot(id,t)
  const [w,align,h]=curve(t,cameras[s])
  const x=960+side*417-w/2,y=540-h/2
  const zoom=w/1080, visible=Math.min(1920,h/zoom),offset=(1920-visible)*align
  g.save()
  g.shadowColor='#002f1c57';g.shadowBlur=54;g.shadowOffsetY=22;g.shadowOffsetX=-side*9
  rect(x-9,y-9,w+18,h+18,66,'#ffffff');g.restore()
  g.save()
  rect(x,y,w,h,57,'#f4f7f2');g.clip()
  g.drawImage(shot,0,offset,1080,visible,x,y,w,h)
  gestures(id,t,x,y,zoom,offset)
  g.restore()
  words(t,s,scene)
  results(t,s,shot)
}


function finalCard(t) {
  const p=t-27.34
  back(t,6,scenes[6])
  const k=bounce(frac(p,-.05,.7)),u=out(frac(p,.02,.7))
  prop('lime',-14,86,432,.79+.05*Math.sin(t*2))
  prop('leaf',62,-6,386,1.31+.05*Math.sin(t*2))
  prop('orange',1935,940,405,-.18+.12*p)
  prop('lime',1818,768+Math.sin(4*t)*10,250,.84+.07*Math.sin(4*t))
  prop('leaf',37,1072,257,-.59+.05*Math.cos(4*t))
  prop('bag',1415+116*(1-u),508+30*(1-u)+7*Math.sin(p*3),732*k,.085+.025*Math.sin(p*3))
  rays(1648,296,-.76,bounce(frac(p,.57,.91))*(.92+.08*Math.sin(p*5)),pine[4])
  function word(v,x,y,face,size,max,col,delay,ls){
    const n=frac(p,delay,delay+.48)
    g.save();g.globalAlpha=out(n)
    line(v,x,y+57*(1-bounce(n)),face,size,max,col,ls);g.restore()
  }
  word('Smart Family',194,412,'Head',133,894,pine[2],.03,-.048)
  word('Grocery List',188,604,'Serif',181,884,pine[3],.15,-.047)
  word('Lists and budgets in one place',198,761,'Copy',54,864,pine[2],.4,-.034)
}
// A curved colour wipe, led by a rolling piece of market produce.
async function transition(t,cut,side,fruit,colour,action){
  const u=ease(t,cut-.35,cut+.35)
  const mid=mix(-570,2490,u), R=2250
  const cx=side===1?mid-R:W-mid+R
  g.save();circle(cx,540,R+136,colour);g.restore()
  g.save();circle(cx,540,R);g.clip()
  await action()
  g.restore()
  const y=790-455*Math.sin(u*PI)
  prop(fruit,side===1?mid+60:W-mid-60,y,398,(u-.5)*2.6*side)
}
async function draw(t){
  g.reset();g.imageSmoothingEnabled=true;g.imageSmoothingQuality='medium'
  const ix=scenes.reduce((prev,cur,idx)=>t>=cur.begin?idx:prev,0)
  const one=i=>i===6?finalCard(t):show(t,i)
  for(const [index,dir,object,paint] of [[2,1,'orange','#ffcb5d'],[3,-1,'tomato','#ffdec5'],[4,-1,'pear','#acf088'],[6,1,'orange','#ffdb75']]){
    const time=scenes[index].begin
    if(Math.abs(t-time)<.35){
      await one(index-1)
      await transition(t,time,dir,object,paint,()=>one(index))
      return
    }
  }
  await one(ix)
}
async function proof(){
  const custom=process.argv.slice(3).map(Number)
  const times=custom.length?custom:[0,.84,1.87,2.89,3.88,5.1,6.6,7.44,8.59,9.76,10.65,11.91,13.59,14.47,15.39,16.62,17.49,18.85,20.52,21.99,22.99,23.96,24.62,25.67,26.82,27.46,28.24,29.85]
  const w=480,h=270
  for(let j=0;j<times.length;j+=6){
    const c=createCanvas(w*2,Math.ceil(Math.min(6,times.length-j)/2)*h),ctx=c.getContext('2d')
    ctx.imageSmoothingQuality='high'
    for(let k=0;k<6&&k+j<times.length;k++){
      await draw(times[j+k]);ctx.drawImage(frames,(k%2)*w,Math.floor(k/2)*h,w,h)
    }
    fs.writeFileSync(cache+'/qa/sheet'+j/6+'.jpg',c.toBuffer('image/jpeg',95))
  }
}
async function render() {
  const sound=cache+'/audio/'+fs.readdirSync(cache+'/audio').find(x=>x.endsWith('.wav'))
  const target='loudnorm=I=-15:LRA=10:TP=-1.7'
  const pass=spawnSync('ffmpeg',['-nostdin','-hide_banner','-i',sound,'-af',target+':print_format=json','-f','null','-'],{encoding:'utf8'})
  if(pass.status!==0)throw Error('Score analysis failed')
  const m=JSON.parse(pass.stderr.slice(pass.stderr.lastIndexOf('{'),pass.stderr.lastIndexOf('}')+1))
  const gain=target+':measured_I='+m.input_i+':measured_TP='+m.input_tp+':measured_LRA='+m.input_lra+':measured_thresh='+m.input_thresh+':offset='+m.target_offset+':linear=true'
  const encoder=spawn('ffmpeg',['-y','-nostats','-loglevel','error','-f','rawvideo','-pix_fmt','rgba','-s','1920x1080','-framerate','30','-i','pipe:0',
    '-i',sound,'-map','0:v','-map','1:a','-map_metadata','-1',
    '-vf','scale=out_color_matrix=bt709:out_range=tv,format=yuv420p,setsar=1',
    '-c:v','libx264','-crf','15','-preset','fast','-profile:v','high','-level:v','4.1','-threads','6',
    '-pix_fmt','yuv420p','-g','60','-maxrate','20M','-bufsize','32M',
    '-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709',
    '-af',gain+',aresample=48000,afade=t=in:d=0.006,afade=t=out:st=29.74:d=0.26',
    '-ar','48000','-b:a','256k','-ac','2','-c:a','aac','-t','30','-movflags','+faststart',
    '-metadata','title=Smart Family Grocery List','-metadata:s:a:0','language=zxx',file],{stdio:['pipe','ignore','inherit']})
  const closed=once(encoder,'close')
  for(let j=0;j<FPS*30;j++){
    await draw(j/FPS)
    if(!encoder.stdin.write(frames.data()))await once(encoder.stdin,'drain')
    if(j%40===39)global.gc?.()
    if(j%150===149) console.log(j+1,'frames',Math.round(process.memoryUsage().rss/1048576),'MB')
  }
  encoder.stdin.end()
  const [rc]=await closed
  if(rc)throw Error('Encoder exited with '+rc)
  console.log(file)
}
async function main(){
  fs.mkdirSync(dest,{recursive:true})
  for(let i of [2,3,4,5,6])clips[i]=require(work+'/'+i+'/clip.json')
  for(const n of ['leaf','lime','tomato','loaf','carrot','orange','pear','bag','leaves']){
    art[n]=await loadImage(work+'/'+n+'.png')
  }
  art.receipts=await Promise.all(['000','019','045','062'].map(v=>loadImage(work+'/2/'+v+'.png')))
  art.icon=await loadImage(play+'/app_icon/app_icon_512x512.png')
  if(process.argv[2]==='proof')await proof()
  else await render()
}
main().catch(e=>{console.error(e);process.exit(1)})

