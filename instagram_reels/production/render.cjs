/** Render with the existing cover art, moving editorial type, Android video and score.
 *  node --expose-gc instagram_reels/production/render.cjs 1 [proof]
 */
const fs = require('fs'), path = require('path')
const {spawn,spawnSync} = require('child_process')
const {once} = require('events')
const root = path.resolve(__dirname,'../..'), temp = root+'/build/reels', work = temp+'/work'
const {createCanvas, loadImage, GlobalFonts} = require(work+'/node_modules/@napi-rs/canvas')
const art = root+'/instagram_assets', dest = root+'/instagram_reels/videos'
const N = Number(process.argv[2]), plan = require('./edits.cjs')[N]
const post = require(art+'/marketing/captions.json').filter(p=>p.folder==='reel_covers')[N-1]
const [bg1,bg2,ink,accent,halo] = require(art+'/config.json').themes[post.theme]
const raw = require(temp+'/raw/'+N+'.json')
for(const name of ['Body','Medium','Display','Italic']) GlobalFonts.registerFromPath(work+'/'+name+'.ttf','IG'+name)
const W=1080,H=1920,fps=30, CX=513
const canvas=createCanvas(W,H), ctx=canvas.getContext('2d')
let cover,icon,artA,artB,base,shot,index=-1
const clamp=x=>Math.max(0,Math.min(1,x)), mix=(a,b,p)=>a+(b-a)*p
const ramp=(t,a,b)=>clamp((t-a)/(b-a))
const ease=x=>x*x*(3-2*x)
const out=x=>1-(1-x)**3
const spring=x=>1+2.35*(x-1)**3+1.35*(x-1)**2
function track(t,keys,smooth=true){
  const i=keys.findIndex(k=>k[0]>t)
  if(i<=0)return keys[i===0?0:keys.length-1].slice(1)
  const a=keys[i-1], b=keys[i], p=ramp(t,a[0],b[0])
  return a.slice(1).map((v,j)=>mix(v,b[j+1],smooth?ease(p):p))
}
function rounded(x,y,w,h,r,fill,stroke,sw=1){
  ctx.beginPath();ctx.roundRect(x,y,w,h,r)
  if(fill){ctx.fillStyle=fill;ctx.fill()}
  if(stroke){ctx.lineWidth=sw;ctx.strokeStyle=stroke;ctx.stroke()}
}
function disc(x,y,r,fill,stroke,sw=1){
  ctx.beginPath();ctx.arc(x,y,r,0,Math.PI*2)
  if(fill){ctx.fillStyle=fill;ctx.fill()}
  if(stroke){ctx.strokeStyle=stroke;ctx.lineWidth=sw;ctx.stroke()}
}
function pose(x,y,s,a,draw){
  ctx.save();ctx.translate(x,y);ctx.scale(s,s);ctx.rotate(a);draw();ctx.restore()
}
function sticker(img,x,y,size,angle=0){
  const s=size/Math.max(img.width,img.height)
  pose(x,y,s,angle,()=>ctx.drawImage(img,-img.width*.5,-img.height*.5))
}
function shine(x,y,size,angle=0,color=accent){
  pose(x,y,size/50,angle,()=>{
    ctx.lineWidth=6;ctx.strokeStyle=color;ctx.lineJoin='round'
    ctx.beginPath();ctx.moveTo(0,-50)
    for (let i=0;i<4;i++) {
      ctx.bezierCurveTo(1,-17,12,-4,49,0)
      ctx.rotate(Math.PI/2)
    }
    ctx.closePath();ctx.stroke()
  })
}
function rays(x,y,angle,s){
  pose(x,y,s,angle,()=>{
    ctx.lineCap='round';ctx.strokeStyle=accent;ctx.lineWidth=7
    for(const i of [-1,0,1]){
      ctx.save();ctx.rotate(.48*i);ctx.beginPath();ctx.moveTo(23,0);ctx.lineTo(i===0?86:68,-5);ctx.stroke();ctx.restore()
    }
  })
}
function font(face,sz,spacing){
  ctx.font=sz+'px IG'+face
  ctx.letterSpacing=sz*spacing+'px'
}
function type(str,x,y,sz,face,color,maxWidth=930,spacing=-.045,align='center'){
  font(face,sz,spacing)
  const width=ctx.measureText(str).width
  if(width>maxWidth)font(face,sz*maxWidth/width,spacing)
  ctx.fillStyle=color;ctx.textAlign=align;ctx.textBaseline='alphabetic';ctx.fillText(str,x,y)
}
// Keep the cover's subtle printed texture without putting grain on the app screen.
function paper(){
  const c=createCanvas(W,H),g=c.getContext('2d')
  const grad=g.createLinearGradient(60,0,W*.81,H)
  grad.addColorStop(0,bg1);grad.addColorStop(1,bg2)
  g.fillStyle=grad;g.fillRect(0,0,W,H)
  let z=4359
  const p=g.getImageData(0,0,W,H),a=p.data
  for(let j=0;j<a.length;j+=4){
    z=(Math.imul(1664525,z)+1013904223)>>>0
    const l=((z>>>24)/255-.5)*6
    a[j]+=l;a[j+1]+=l;a[j+2]+=l
  }
  g.putImageData(p,0,0)
  return c
}
function background(t,isEnd=false){
  ctx.drawImage(base,0,0)
  const h=t*1.9
  pose(524,1035,1,-.23+.038*Math.sin(t),()=>{
    ctx.beginPath();ctx.ellipse(0,0,638,375+22*Math.sin(h),0,0,2*Math.PI)
    ctx.fillStyle=halo;ctx.fill()
  })
  if(isEnd)return
  sticker(artA,9,38+24*Math.cos(h),368,.06*Math.sin(h))
  sticker(artB,1048,1681+22*Math.sin(h),459,.09*Math.cos(h))
  sticker(artA,4,1360+29*Math.cos(h),361,-.13+.048*Math.sin(h))
  sticker(artB,1078,612+20*Math.sin(h),328,.13+.053*Math.cos(h))
  shine(959,116,32+5*Math.sin(h*2),t*.3)
  shine(123,660,35+5*Math.cos(h),-.23+t*.34)
  shine(155,1737,46+8*Math.cos(h*2),.13+t*.4)
  shine(942,1295,32+4*Math.sin(h*2),-.12+t*.39)
  rays(175,1034,-2.68,1+.07*Math.sin(h*2))
  rays(884,910,-.48,1+.07*Math.cos(h*2))
}
function brand(t){
  const start=out(ramp(t,1.4,1.89))
  ctx.save();ctx.globalAlpha=start;ctx.translate(0,22*(1-start))
  drawIcon(228,181,58)
  type('Smart Family Grocery List',271,193,33,'Body',ink,410,-.04,'left')
  const r=clamp((t-1.5)/12)*4
  for(let j=0;j<4;j++){
    const xx=730+j*54
    ctx.save();ctx.globalAlpha*=.22;rounded(xx,177,43,9,5,ink);ctx.restore()
    if(r>j)rounded(xx,177,Math.max(1,43*clamp(r-j)),9,5,ink)
  }
  ctx.restore()
}
function drawIcon(x,y,w){
  ctx.save();rounded(x-w/2,y-w/2,w,w,.24*w,null,'#ffffff44',3);ctx.clip();ctx.drawImage(icon,x-w/2,y-w/2,w,w);ctx.restore()
}
function title(t){
  for(let i=0;i<4;i++){
    const b=1.5+i*3
    if(t<b-.12 || t>b+3.12)continue
    for(let line=0;line<2;line++){
      const a=ramp(t,b-.035+line*.077,b+.32+line*.077)
      const z=i===3?0:ease(ramp(t,b+2.68+line*.035,b+2.915+line*.035))
      const opacity=clamp(a*2.1)*(1-z)
      if(opacity<.001)continue
      const y=(line?416:316)+51*(1-spring(a))-38*z
      ctx.save();ctx.globalAlpha=opacity
      type(plan.titles[i][line],CX,y,line?105:100,line?'Italic':'Display',line?accent:ink,865,line?-.051:-.055)
      ctx.restore()
    }
  }
}


// Camera always crops the same 9:16 source, preserving the pixel aspect ratio.
function tap(t,x,y,strength=1){
  if(t<-.27 || t>.16)return
  const stage=out(ramp(t,-.27,-.045)),release=ramp(t,-.025,.16)
  const r=(72-26*stage+39*out(release))*strength
  ctx.save();ctx.globalAlpha=stage*(1-release*release)
  disc(x,y,r,'#ffd3514a','#ffffff',13)
  disc(x,y,r,null,'#d54510',7)
  if(t>0){
    for(let j=0;j<6;j++){
      pose(x,y,1,j*Math.PI/3,()=>{
        ctx.strokeStyle='#d54510';ctx.lineCap='round';ctx.lineWidth=6
        ctx.beginPath();ctx.moveTo(r+15,0);ctx.lineTo(r+16+Math.sin(Math.PI*release)*20,0);ctx.stroke()
      })
    }
  }
  ctx.restore()
}
function phone(t){
  const [w,align]=track(t,plan.camera),h=1056,x=CX-w/2
  const y=490+Math.sin((t-2)*1.98)*4+120*(1-out(ramp(t,1.32,2.02)))
  const scale=w/W,sourceH=Math.min(H,h/scale),sy=(H-sourceH)*align
  const shell=16, radius=49
  const edge=ctx.createLinearGradient(x-17,y-10,x+w+16,y+h)
  for(const [p,c] of [[0,'#858884'],[.15,'#393836'],[.29,'#a6a6a1'],[.52,'#303b34'],[.89,'#8b938b'],[1,'#24332c']])edge.addColorStop(p,c)
  ctx.save()
  ctx.shadowColor='#0c201b69';ctx.shadowBlur=48;ctx.shadowOffsetY=28;ctx.shadowOffsetX=-4
  rounded(x-shell,y-shell,w+shell*2,h+shell*2,radius+shell,'#172424')
  ctx.restore()
  const zoom=ease(ramp(w,610,772))
  ctx.save()
  ctx.globalAlpha=1-zoom
  rounded(x+w+11,y+196,10,92,5,'#2c3733','#9da89d',1.5)
  rounded(x-21,y+235,9,138,4,'#2c3733','#9da89d',1.5)
  rounded(x-shell,y-shell,w+shell*2,h+shell*2,radius+shell,edge,'#20201e',3)
  rounded(x-11,y-11,w+22,h+22,radius+11,'#0d110f')
  ctx.restore()
  if(zoom>0){
    ctx.save();ctx.globalAlpha=zoom
    rounded(x-9,y-9,w+18,h+18,radius+9,'#fffcf1','#fffcf1',3)
    ctx.restore()
  }
  ctx.save()
  rounded(x,y,w,h,radius,'#f7f9f5')
  ctx.clip()
  ctx.imageSmoothingEnabled=true;ctx.imageSmoothingQuality='medium'
  ctx.drawImage(shot,0,sy,W,sourceH,x,y,w,h)
  for(const [when,id,dur] of plan.gestures){
    const d=t-when,coords=raw.events[id].coords
    if(!dur)tap(d,x+coords[0]*scale,y+(coords[1]-sy)*scale,.82)
    else if(d>-.14&&d<dur+.18) {
      const p=ease(clamp(d/dur))
      const tx=x+mix(coords[0],coords[2],p)*scale,ty=y+(mix(coords[1],coords[3],p)-sy)*scale
      ctx.save();ctx.globalAlpha=ramp(d,-.14,0)*(1-ramp(d,dur,dur+.18))*.86
      disc(tx,ty,21,'#ed6328','#ffffff',6)
      ctx.restore()
    }
  }
  ctx.restore()
  function magnify(start,stop,sx,sy0,sw,sh0,dx,dy,dw) {
    if(t<=start || t>=stop)return
    const p=spring(ramp(t,start,start+.39))*(1-ease(ramp(t,stop-.26,stop)))
    const tw=mix(sw*scale,dw,p),th=tw*sh0/sw
    const xx=mix(x+sx*scale,dx-dw/2,p),yy=mix(y+(sy0-sy)*scale,dy-dw*sh0/sw/2,p)
    ctx.save()
    ctx.shadowColor='#0619106b';ctx.shadowBlur=p*36;ctx.shadowOffsetY=p*14
    rounded(xx,yy,tw,th,28*p,ink,'#ffffff',7*p)
    ctx.restore()
    ctx.save()
    rounded(xx,yy,tw,th,28*p);ctx.clip()
    ctx.drawImage(shot,sx,sy0,sw,sh0,xx,yy,tw,th)
    ctx.restore()
  }
  // These close-ups are crops of live frames, preserving actual amounts and messages.
  if(N===2){
    magnify(3.86,4.97,6,1590,292,151,301,1360,465)
    magnify(6.86,7.97,6,1590,292,151,301,1360,465)
    magnify(10.32,14,6,1590,292,151,336,1325,520)
  }
  if(N===3)magnify(2.63,4.36,689,589,337,87,677,994,522)
  if(N===4)magnify(10.72,14.03,0,1813,598,107,CX,1292,856)
  if(N===1)magnify(12.32,14.03,0,1487,561,106,CX,1335,797)
  if(N===5)magnify(12.41,14.03,0,1467,589,111,CX,1333,797)
}
function intro(t) {
  const u=clamp(t/1.8)
  const s=1+.036*u+.115*u**8
  pose(540,1030,s,0,()=>ctx.drawImage(cover,-540,-1030,W,H))
}
function emblem(t){
  const p=t-13.29
  background(t,true)
  const a=spring(ramp(p,.1,.72)),k=out(ramp(p,.15,.74))
  const x=540
  sticker(artA,55-130*(1-k),243+20*Math.sin(p*3.1),517,-.09-.13*(1-k))
  sticker(artB,973+140*(1-k),1643+31*Math.cos(p*2.9),580,.07+.19*(1-k))
  sticker(artA,71-138*(1-k),1511+23*Math.cos(p*3.15),404,-.13+.07*Math.cos(t*3))
  sticker(artB,1060,82,331,.23+.063*Math.sin(p*3))
  shine(812,454,45*k,p*.5)
  shine(252,626,32*k,-p*.4)
  shine(392,1536,37*k,p*.63)
  rays(720,544,-.44,a)
  rays(367,494,-2.6,a)
  if(a>.01)pose(x,552+8*Math.cos(4*p),a,-.09*(1-a),()=>{
    ctx.save();ctx.shadowColor='#05291c4f';ctx.shadowBlur=32;ctx.shadowOffsetY=20
    rounded(-132,-132,264,264,66,'#137b3c');ctx.restore()
    drawIcon(0,0,266)
  })
  const line=(str,y,face,size,color,lag,w,ls)=>{
    const u=ramp(p,lag,lag+.43)
    ctx.save();ctx.globalAlpha=out(u)
    type(str,x,y+(1-spring(u))*79,size,face,color,w,ls)
    ctx.restore()
  }
  line('Smart Family Grocery List',796,'Body',51,ink,.21,850,-.042)
  line('Coming soon',968,'Display',139,ink,.28,893,-.062)
  line('to Android.',1104,'Italic',144,accent,.35,913,-.06)
  const v=spring(ramp(p,.61,1.07))
  if(v>.01)pose(x,1297,Math.min(1.1,v),0,()=>{
    const fh=47; font('Body',fh,-.035)
    const width=Math.min(880,ctx.measureText(post.cta).width+166)
    rounded(-width/2,-61,width,122,61,ink)
    type(post.cta,-34,16,fh,'Body',bg1,width-155,-.035)
    pose(width/2-70,-1,1,0,()=>{
      ctx.strokeStyle=bg1;ctx.lineWidth=4;ctx.lineJoin='round';ctx.lineCap='round'
      ctx.beginPath()
      if(N===1||N===5){
        ctx.moveTo(-22,13);ctx.quadraticCurveTo(-16,9,-16,-4)
        ctx.bezierCurveTo(-16,-28,16,-28,16,-4);ctx.quadraticCurveTo(16,9,22,13)
        ctx.closePath();ctx.moveTo(-5,20);ctx.quadraticCurveTo(0,26,5,20)
      } else if(N===3) {
        ctx.moveTo(-24,-9);ctx.lineTo(24,-23);ctx.lineTo(11,23);ctx.lineTo(0,3);ctx.closePath()
        ctx.moveTo(0,3);ctx.lineTo(24,-23)
      } else {
        ctx.moveTo(-15,-21);ctx.lineTo(15,-21);ctx.lineTo(15,20);ctx.lineTo(0,9);ctx.lineTo(-15,20);ctx.closePath()
      }
      ctx.stroke()
    })
  })
}


async function footage(t) {
  const i=Math.round(track(t,plan.frames,false)[0])
  if(index!==i){
    index=i;shot=await loadImage(work+'/'+N+'/'+String(i).padStart(3,'0')+'.png')
  }
  background(t)
  brand(t)
  phone(t)
  title(t)
}
async function wipe(t,at,x,y,draw){
  if(t<at-.28)return
  if(t>=at+.32)return draw()
  const f=ease(ramp(t,at-.28,at+.2)),g=ease(ramp(t,at-.17,at+.32))
  disc(x,y,1360*f,accent)
  if(g>0){
    ctx.save();disc(x,y,1360*g);ctx.clip()
    await draw()
    ctx.restore()
  }
}
async function frame(t){
  ctx.reset()
  ctx.imageSmoothingEnabled=true
  ctx.imageSmoothingQuality='medium'
  if(t<1.82)intro(t)
  if(t<13.82)await wipe(t,1.5,540,1195,()=>footage(t))
  await wipe(t,13.5,CX,897,()=>emblem(t))
}
async function main(){
  if(!plan.frames.length)throw Error('Missing edit list')
  fs.mkdirSync(dest,{recursive:true})
  ;[cover,icon,artA,artB]=await Promise.all([art+'/'+post.path,art+'/brand_assets/app-icon.png',...post.art.map(tag=>art+'/generated_illustrations/'+tag+'.png')].map(p=>loadImage(p)))
  base=paper()
  if(process.argv[3]==='proof'){
    const times=[.6,2.75,4.02,5.46,6.75,8.77,10.18,11.62,12.99,14.87]
    const c=createCanvas(1080,768),g=c.getContext('2d')
    g.imageSmoothingQuality='high'
    for(const [j,t] of times.entries()){
      await frame(t)
      g.drawImage(canvas,j%5*216,Math.floor(j/5)*384,216,384)
    }
    fs.writeFileSync(temp+'/qa/proof'+N+'.jpg',c.toBuffer('image/jpeg',95));return
  }
  const outpath=dest+'/'+post.file.replace('.png','.mp4')
  const sound=temp+'/audio/'+fs.readdirSync(temp+'/audio').find(p=>p.endsWith('.wav'))
  const music=['-ss',String((N-1)*16),'-t','16','-i',sound]
  const target='loudnorm=I=-16:LRA=9:TP=-1.8'
  const pass=spawnSync('ffmpeg',['-nostdin','-hide_banner',...music,'-af',target+':print_format=json','-f','null','-'],{encoding:'utf8'})
  if(pass.status!==0)throw Error(pass.stderr)
  const m=JSON.parse(pass.stderr.slice(pass.stderr.lastIndexOf('{'),pass.stderr.lastIndexOf('}')+1))
  const norm=target+':measured_I='+m.input_i+':measured_TP='+m.input_tp+':measured_LRA='+m.input_lra+':measured_thresh='+m.input_thresh+':offset='+m.target_offset+':linear=true'
  const logo='Smart Family Grocery List'
  const encoder=spawn('ffmpeg',['-y','-hide_banner','-loglevel','error','-f','rawvideo','-pix_fmt','rgba','-s','1080x1920','-framerate','30','-i','pipe:0',...music,
    '-map','0:v:0','-map','1:a:0','-map_metadata','-1','-vf','scale=out_color_matrix=bt709:out_range=tv,format=yuv420p,setsar=1',
    '-c:v','libx264','-preset','veryfast','-crf','16','-threads','5','-profile:v','high','-level:v','4.1','-pix_fmt','yuv420p',
    '-g','60','-maxrate','16M','-bufsize','28M','-colorspace','bt709','-color_primaries','bt709','-color_trc','bt709',
    '-af',norm+',aresample=48000,afade=t=in:d=0.008,afade=t=out:st=15.8:d=0.195','-c:a','aac','-ac','2','-b:a','192k','-ar','48000',
    '-metadata','title='+logo+' — '+post.title.split('· ').pop(),'-movflags','+faststart','-t','16',outpath],{stdio:['pipe','ignore','inherit']})
  const done=once(encoder,'close')
  for(let f=0;f<16*fps;f++){
    await frame(f/fps)
    if(!encoder.stdin.write(canvas.data()))await once(encoder.stdin,'drain')
    if(f%32===31)global.gc?.()
    if(f%120===0)console.log('Reel',N,'frame',f,'RSS',Math.round(process.memoryUsage().rss/1048576),'MB')
  }
  encoder.stdin.end()
  const [code]=await done
  if(code)throw new Error('encoder failed '+code)
  console.log('Finished',outpath)
}
main().catch(e=>{console.error(e);process.exit(1)})

