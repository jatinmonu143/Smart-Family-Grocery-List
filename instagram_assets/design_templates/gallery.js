const $=s=>document.querySelector(s), rows=JSON.parse($('#data').textContent);
const esc=s=>String(s).replaceAll('&','&amp;').replaceAll('<','&lt;').replaceAll('>','&gt;').replaceAll('"','&quot;');
const groups={all:'All graphics',feed_posts:'Feed posts',square_posts:'Square posts',carousels:'Carousels',stories:'Stories',reel_covers:'Reel covers',profile:'Profile grid'};
let filter='all', visible=[], pool=[], selected, timer;
const modal=$('dialog');
const copyIcon='<svg width="19" height="19" viewBox="0 0 24 24" stroke="currentColor" stroke-width="1.8" fill="none"><rect x="8" y="8" width="13" height="13" rx="3"/><path d="M5 16H4a2 2 0 0 1-2-2V5a3 3 0 0 1 3-3h9a2 2 0 0 1 2 2v1"/></svg>';
const getKind=r=>r.folder.split('/')[0];
const fmt=n=>n<1000000?Math.ceil(n/1024)+' KB':(n/1048576).toFixed(2)+' MB';
function notify(text){
  const el=$('#feedback');
  (modal.open?modal:document.body).appendChild(el);el.textContent=text;el.style.display='block';
  clearTimeout(timer);timer=setTimeout(()=>el.style.display='none',1900);
}
async function clipboard(text){
  try{await navigator.clipboard.writeText(text)}
  catch(e){
    const input=document.createElement('textarea');
    input.style.cssText='position:fixed;top:0;left:0;width:1px;height:1px;opacity:.01';
    (modal.open?modal:document.body).appendChild(input);input.value=text;input.focus();input.select();
    const done=document.execCommand('copy');input.remove();
    if(!done)return window.prompt('Copy this caption',text);
  }
  notify('Copied to clipboard');
}
function card(r){
 const profile=filter==='profile',stack=r.campaign?'▣ 6':getKind(r)==='reel_covers'?'Reel':'';
 return `<article class="card"><button class="picture" data-open="${r.id}" aria-label="Preview ${esc(r.title)}"><img src="thumbs/${r.id}.jpg" width="${r.width}" height="${r.height}" alt="${esc(r.alt)}">${profile&&stack?'<span class="stack">'+stack+'</span>':''}</button>
 ${profile?'':`<div class="cardfoot"><div><h3>${esc(r.title)}</h3><div class="subtle">${r.width} × ${r.height} · ${fmt(r.bytes)} · ${r.status==='pass'?'✓':'Review'}</div></div><button class="copy" data-clip="${r.id}" aria-label="Copy caption for ${esc(r.title)}" title="Copy caption">${copyIcon}</button></div>`}</article>`;
}
function show(){
  const q=$('#query').value.trim().toLowerCase();
  $('nav').innerHTML=Object.entries(groups).map(([id,label])=>`<button data-filter="${id}" aria-pressed="${filter===id}">${label}</button>`).join('');
  visible=rows.filter(r=>{
    if(filter==='profile'&&(r.slide>1||r.folder==='stories'))return false;
    if(filter!=='all'&&filter!=='profile'&&getKind(r)!==filter)return false;
    return [r.id,r.title,r.headline,r.caption,r.campaign,r.support,...r.hashtags].join(' ').toLowerCase().includes(q)
  });
  const profile=filter==='profile';
  if(profile)visible.sort((a,b)=>b.order-a.order);
  $('#category').textContent=groups[filter];
  $('#count').textContent=visible.length+' '+(profile?'posts · latest first':'images');
  let html='';
  if(filter==='carousels'){
    for(const campaign of new Set(visible.map(r=>r.campaign))){
      html+=`<section class="campaign"><h3>${esc(campaign)}</h3><div class="cards">${visible.filter(r=>r.campaign===campaign).map(card).join('')}</div></section>`;
    }
  } else {
    html=`<div id="${profile?'profile':'collection'}">${profile?'<div class="brand"><img src="../brand_assets/app-icon.png" alt="">Smart Family Grocery List</div>':''}<div class="cards">${visible.map(card).join('')}</div></div>`;
  }
  $('#grid').innerHTML=visible.length?html:'<p>No matches. Try a shorter search or another category.</p>';
}
function openFrame(r){
  selected=r;
  pool=r.campaign?rows.filter(a=>a.campaign===r.campaign):visible;
  const id=pool.indexOf(r)+1;
  $('#where').textContent=(r.campaign||groups[getKind(r)])+' · Post '+r.order;
  $('#name').textContent=r.title;
  $('#facts').innerHTML=`<span>${r.width} × ${r.height} px</span><span>${fmt(r.bytes)}</span><b>${r.status==='pass'?'✓ Passed':'Needs review'}</b>`;
  $('#full').src='../'+r.path;$('#full').alt=r.alt;
  $('#counter').textContent=(r.campaign?'Slide ':'')+id+' / '+pool.length;
  $('#download').href='../'+r.path;
  $('#caption').textContent=r.postCopy;
  $('#copylabel').textContent=r.campaign?'Carousel caption':'Instagram caption';
  $('#alt').textContent=r.alt;$('#slidecopy').hidden=!r.campaign;$('#slidecopy p').textContent=r.copy;
  $('#thumbrow').innerHTML=r.campaign?pool.map(a=>`<button class="${r.id===a.id?'cur':''}" data-open="${a.id}" aria-label="Slide ${a.slide}"><img src="thumbs/${a.id}.jpg" alt=""></button>`).join(''):'';
  if(!modal.open)modal.showModal();
  $('.info').scrollTop=modal.scrollTop=0;
}
function step(n){openFrame(pool[(pool.indexOf(selected)+n+pool.length)%pool.length])}
document.addEventListener('click',event=>{
 const b=event.target.closest('button');if(!b)return;
 if(b.dataset.filter){filter=b.dataset.filter;$('#query').value='';show()}
 if(b.dataset.open)openFrame(rows.find(a=>a.id===b.dataset.open));
 if(b.dataset.clip)clipboard(rows.find(a=>a.id===b.dataset.clip).postCopy)
});
$('#prev').onclick=()=>step(-1);$('#next').onclick=()=>step(1);
$('#copy').onclick=()=>clipboard(selected.postCopy);$('#copyalt').onclick=()=>clipboard(selected.alt);
$('#close').onclick=()=>modal.close();
$('#query').addEventListener('input',show);
modal.addEventListener('keydown',e=>{
 if(e.key==='ArrowLeft')step(-1);
 if(e.key==='ArrowRight')step(1)
});
modal.addEventListener('click',e=>{if(e.target===modal)modal.close()});
show();
