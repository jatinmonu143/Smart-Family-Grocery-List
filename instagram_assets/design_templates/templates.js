// Poster components. Every position is in the native 1,080-pixel coordinate system.
const artboard=document.getElementById('art');
const safe=s=>String(s).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;');
const box=(x,y,w,h,r=0)=>`left:${x}px;top:${y}px;width:${w}px;height:${h}px;transform:rotate(${r}deg)`;
const svg=(path,attrs='',vb='0 0 48 48',stroke=4)=>`<svg ${attrs} viewBox="${vb}" fill="none" stroke="currentColor" stroke-width="${stroke}" stroke-linecap="round" stroke-linejoin="round"><path d="${path}"/></svg>`;
const glyph={
  arrow:'M3 24H44M29 9L44 24 29 39',
  save:'M10 6Q10 4 13 4H35Q38 4 38 7V43L24 32 10 43Z',
  share:'M4 21L44 5 32 44 22 27 4 21ZM22 27L44 5',
  bell:'M6 35Q12 30 12 18C12 2 36 2 36 18Q36 30 42 35H6ZM19 41Q24 46 29 41M24 3V6',
  check:'M7 26L18 36 41 12',
  star:'M24 1V47 M1 24H47 M8 8L40 40 M40 8L8 40',
  rays:'M8 34Q19 22 39 17M7 20L22 5M15 45L42 41',
  twinkle:'M24 2Q24 24 46 24Q24 24 24 46Q24 24 2 24Q24 24 24 2Z',
};
const waitImages=()=>Promise.all([...document.images].map(img=>img.decode()));
const fit=(node,size,min,test)=>{
  for(let s=size;s>=min;s--){node.style.fontSize=s+'px';if(test())return s}
  return min;
};
function phone(cfg,screen,x,y,w,rot=0){
  const h=w*1.81;
  return `<figure class="device" style="${box(x,y,w,h,rot)}"><i class="keys"></i><img data-key="${screen}" src="../${safe(cfg.screenshots[screen])}"><i class="lens"></i><i class="bar"></i></figure>`;
}
function produce(name,x,y,w,h,r=0,level=3){
  return `<img class="ill" data-key="${name}" src="../generated_illustrations/${safe(name)}.png" style="${box(x,y,w,h,r)};z-index:${level}">`;
}
function mark(icon,x,y,w,r=0){
  return svg(glyph[icon],`class="motif" style="${box(x,y,w,w,r)}"`,'0 0 48 48',icon==='twinkle'?2.9:4.4);
}
function halo(x,y,w,h,r=0){
  return `<div class="field" style="${box(x,y,w,h,r)}"></div>`;
}
function rip(){
  const half=Array.from({length:73},(_,i)=>i);
  return [...half.map(i=>`${i*100/72}% ${i%2?12:0}px`),...half.reverse().map(i=>`${i*100/72}% calc(100% - ${i%2?12:0}px)`)].join(',');
}
function ticket(r,start,end,square){
  let w=square?840:858, h=end-start-80, x=(1080-w)/2,y=start+40;
  const rows=r.points.map((line,i)=>`<div class="row"><i>${r.layout==='steps'?'0'+(i+1):svg(glyph.check,'','0 0 48 48',6)}</i><span>${safe(line)}</span></div>`).join('');
  return `<div class="tear" style="${box(x,y,w,h,-2.4)}"><div class="paper" style="inset:0;--torn:${rip()}">${rows}</div></div><div class="ribbon" style="top:${y-18}px"></div>`+
    produce(r.art[0],849,y-101,166,160,14,5)+produce(r.art[1],15,y+h-115,140,127,-19,5);
}
function header(r,cfg,seq){
  const stamp=cfg.language==='hi'?'जल्द आ रहा है':cfg.language==='hinglish'?'JALD AA RAHA HAI':'COMING SOON';
  const side=seq?`<div class="pagination">0${r.slide}<span class="slash">/</span><small>06</small></div>`:`<div class="status">${svg(glyph.star)}${stamp}</div>`;
  return `<header><div class="wordmark"><img class="logo" src="../${safe(cfg.app.icon)}">${safe(cfg.app.name)}</div>${side}</header>`;
}
function footer(r,seq){
  const key=seq&&r.slide!==6?'arrow':/^(Save|Keep|Take)/.test(r.cta)?'save':/^(Follow)/.test(r.cta)?'bell':'share';
  const dots=Array.from({length:6},(_,i)=>`<i class="${r.slide===i+1?'selected':''}"></i>`).join('');
  return `<footer class="${seq?'sequence':'solo'}">${seq?'<div class="tracker">'+dots+'</div>':''}<div class="cta"><span>${safe(r.cta)}</span>${svg(glyph[key])}</div></footer>`;
}
function copy(r,x,y,w){
  const lines=r.headline.split('|');
  const title=lines.map((s,i)=>`<span class="${i===lines.length-1?'em':''}">${safe(s)}</span>`).join('');
  return `<section class="copy" style="left:${x}px;top:${y}px;width:${w}px"><h1>${title}</h1><p>${safe(r.support)}</p></section>`;
}
function resizeCopy(row,w,maxH,maxFont){
  const section=artboard.querySelector('.copy'),head=section.querySelector('h1'),p=section.querySelector('p');
  const side=row.layout.startsWith('side');
  fit(p,row.height===1080?36:39,31,()=>p.offsetHeight<(side?216:104));
  fit(head,maxFont,52,()=>[...head.children].every(s=>s.offsetWidth<=w-10)&&section.offsetHeight<=maxH);
  return section.offsetHeight;
}
function sideLayout(r,cfg,top,end,square){
  const mirror=r.layout==='sideR',W=square?426:478,H=W*1.81;
  const y=top+(end-top-H)/2,x=mirror?(square?72:59):1080-W-(square?72:59);
  const copyX=mirror?(square?560:585):64, copyW=square?456:422;
  artboard.insertAdjacentHTML('beforeend',copy(r,copyX,0,copyW));
  let copyH=resizeCopy(r,copyW,(end-top)*.685,109);
  const artH=Math.min(square?192:253,end-top-copyH-34), total=copyH+artH+38;
  const start=top+(end-top-total)/2;
  artboard.querySelector('.copy').style.top=start+'px';
  return halo(x-64,y-45,W+110,H+122,mirror?-15:15)+
    phone(cfg,r.screens[0],x,y,W,mirror?-4:4)+
    produce(r.art[0],copyX+(copyW-artH)*.43,start+copyH+38,artH,artH,mirror?-10:9)+
    mark('rays',copyX+copyW*.79,start+copyH+21,52,5);
}
function stillLife(r,start,end){
  const h=end-start,w=Math.min(h*.79,370);
  const y=start+(h-w)/2;
  return halo(87,start+h*.13,906,h*.76,-6)+
      produce(r.art[1],540-w*.53,y-57,w*1.06,w*1.06,4,4)+
      produce(r.art[0],70,y+35,w*.91,w*.91,-13)+
      produce(r.art[2],1010-w*.91,y+42,w*.91,w*.91,15)+
      mark('twinkle',130,y-38,75,5)+mark('rays',892,y-30,60);
}
function centralLayout(r,cfg,top,end,square){
  const cover=r.layout==='cover',scene=r.layout==='scene',seq=r.campaign;
  const maxH=square?292:cover?347:['receipt','steps'].includes(r.layout)?334:scene||r.layout==='arrange'?401:318;
  const ty=top+(square?5:scene?34:cover?17:4);
  artboard.insertAdjacentHTML('beforeend',copy(r,58,ty,964));
  const height=resizeCopy(r,956,maxH,square?110:scene?141:cover?134:128);
  const start=ty+height+((r.layout==='steps'||r.layout==='receipt')?70:30);
  const avail=end-start;
  if(scene){
    const w=Math.min(1020,(avail-6)*1.5);
    const y=start+(avail-w/1.5)/2;
    return halo(120,y+32,840,w*.61,-7)+produce(r.art[0],540-w/2,y,w,w/1.5,0)+
      mark('rays',123,y+56,72,-82)+mark('twinkle',930,y+10,67,8);
  }
  if(r.layout==='arrange')return stillLife(r,start,end);
  if(r.points)return ticket(r,start,end,square);
  if(r.layout==='duo'){
    const w=Math.min(410,(avail-52)/1.81);
    const y=start+(avail-1.81*w)/2;
    return halo(46,y+80,992,avail-168,-8)+
    phone(cfg,r.screens[0],540-w-30,y+6,w,-5)+phone(cfg,r.screens[1],570,y-1,w,5)+
    produce(r.art[0],12,end-186,137,142,-14,3)+produce(r.art[1],932,start+17,132,126,25,3);
  }
  if(r.layout==='promo'){
    const y=start+avail*.46;
    return halo(80,start+18,920,avail-37,-9)+
      produce(r.art[0],92,y-225,230,220,-16)+produce(r.art[1],764,y+13,226,225,15)+
      produce(r.art[2],735,y-262,245,240,10)+produce(r.art[3],93,y+43,233,206,-25)+
      mark('rays',320,y-254,66,-98)+mark('twinkle',655,y+183,80,10)+
      '<img class="sticker" style="'+box(340,y-184,400,400,-8)+';border-radius:90px;box-shadow:0 18px 38px #113c2a38" src="../'+safe(cfg.app.icon)+'">';
  }
  if(r.layout==='problem'){
    const h=avail-32,w=h/1.81;
    return halo(105,start+87,873,avail-151,-10)+phone(cfg,r.screens[0],567,start+15,w,5)+
      produce('milk',117,start+83,356,376,-10)+produce('bread',250,end-273,260,249,14)+mark('rays',445,start+56,74)+mark('twinkle',136,end-185,71);
  }
  const odd=Number(r.id.slice(-1))%2, s=odd?1:-1;
  const w=Math.min(cover?406:447,(avail-(cover?64:32))/1.81);
  const h=w*1.81,y=start+(avail-h)/2-(cover?13:0);
  return halo(122,y+75,828,h-125,-11*s)+
    phone(cfg,r.screens[0],540-w/2,y,w,cover?5*s:0)+
    produce(r.art[0],63,y+h*(odd?.56:.10),302,289,-16,5)+
    produce(r.art[1],743,y+h*(odd?.09:.57),275,266,14,3)+
    mark('rays',odd?174:841,y+h*.1,80,odd?-76:0)+mark('twinkle',odd?837:162,y+h*.73,91,-8)+
    mark('star',odd?763:249,y+h*.85,43,-9);
}
window.paint=async (cfg,r)=>{
  const story=r.folder==='stories',reel=r.folder==='reel_covers',square=r.height===1080,seq=!!r.campaign;
  const top=story?238:reel?382:0,bottom=story?290:reel?282:0;
  const root=artboard;
  root.className=r.layout+' '+cfg.language;
  root.style.height=r.height+'px';
  const [a,b,ink,accent,halo]=cfg.themes[r.theme];
  for(const [key,value] of Object.entries({a,b,ink,accent,halo,top:top+'px',bottom:bottom+'px',
       body:cfg.type.body,display:cfg.type.display,accentfont:cfg.type.accent,hindi:cfg.type.hindi})){
    root.style.setProperty('--'+key,value);
  }
  await Promise.all([document.fonts.load('800 110px "'+cfg.type.display+'"'),document.fonts.load('italic 630 106px "'+cfg.type.accent+'"'),document.fonts.load('730 36px "'+cfg.type.body+'"'),document.fonts.load('800 76px "'+cfg.type.hindi+'"','दूध')]);
  root.innerHTML=header(r,cfg,seq)+footer(r,seq);
  const start=top+(square?155:178),end=r.height-bottom-151;
  const art=r.layout.startsWith('side')?sideLayout(r,cfg,start,end,square):centralLayout(r,cfg,start,end,square);
  root.insertAdjacentHTML('beforeend',art);
  if(story||reel){
    const motif=(r.art[0]==='cart'||r.art[0]==='market')?'orange':r.art[0];
    root.insertAdjacentHTML('beforeend',produce(motif,-48,-101,305,305,-22)+
      produce(r.art[1]||'tomato',801,1691,343,330,13)+mark('twinkle',906,95,74,5)+mark('rays',140,1720,85,-20));
  }
  await waitImages();
  await document.fonts.ready;
  for(const t of root.querySelectorAll('.row span')){
    fit(t,42,31,()=>t.offsetHeight<(t.parentNode.offsetHeight-7));
  }
  const cta=root.querySelector('.cta');
  fit(cta,33,26,()=>cta.offsetWidth<=(seq?715:944));
  const word=root.querySelector('.wordmark');
  fit(word,35,25,()=>word.offsetWidth<657);
  await new Promise(ok=>requestAnimationFrame(ok));
  const errors=[],bounds={};
  const rect=n=>{let r=n.getBoundingClientRect();return [r.left,r.top,r.right,r.bottom].map(x=>Math.round(x*100)/100)};
  const nodes=['.wordmark','.pagination','.status','h1 span','p','.row span','.cta','.device','.tracker','.ill'];
  for(const sel of nodes){
    bounds[sel]=[...root.querySelectorAll(sel)].map(rect);
    if(sel==='.ill')continue;
    for(const [l,t,rgt,b] of bounds[sel]){
      if(l<12||t<top||rgt>1068||b>r.height-bottom)errors.push('bounds '+sel);
      if(reel&&['h1 span','p'].includes(sel)&&(t<420||b>1500))errors.push('reel title crop');
    }
  }
  const textBoxes=['.wordmark','.status','.pagination','h1 span','p','.row span','.cta','.tracker'].flatMap(k=>bounds[k]);
  const cross=(a,b)=>Math.min(a[2],b[2])-Math.max(a[0],b[0])>4&&Math.min(a[3],b[3])-Math.max(a[1],b[1])>4;
  for(const a of textBoxes) for(const b of bounds['.device'])if(cross(a,b))errors.push('text against device');
  for(const img of root.querySelectorAll('.device img'))if(Math.abs(img.offsetWidth/img.offsetHeight-9/16)>.004)errors.push('aspect ratio');
  const title=[...root.querySelectorAll('h1 span')].map(e=>e.innerText).join('|');
  if(title!==r.headline||root.querySelector('p').textContent!==r.support||cta.textContent!==r.cta)errors.push('copy mismatch');
  return {bounds,headlinePx:parseFloat(getComputedStyle(root.querySelector('h1')).fontSize),supportPx:parseFloat(getComputedStyle(root.querySelector('p')).fontSize),errors};
};

