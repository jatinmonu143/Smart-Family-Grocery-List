"""Package only finished exports, named cover artwork and offline review material."""
from pathlib import Path
from html import escape
from zipfile import ZipFile,ZIP_STORED
import json,hashlib,shutil
base=Path(__file__).resolve().parents[1]
art=base.parent/'instagram_assets'
posts=[p for p in json.loads((art/'marketing/captions.json').read_text()) if p['folder']=='reel_covers']
checks=json.loads((base/'verification.json').read_text())
assert len(posts)==len(checks)==5
(base/'covers').mkdir(exist_ok=True)
names=['App tour','Shopping mode','Monthly budget','Quick Add','Offline shopping']
batch=[]
cards=[]
captions=[]
for j,(name,p,check) in enumerate(zip(names,posts,checks),1):
    source=art/p['path']
    cover='covers/'+p['file']
    video=check['file']
    assert Path(video).stem==source.stem and check['sha256']==hashlib.sha256((base/video).read_bytes()).hexdigest()
    shutil.copyfile(source,base/cover)
    batch.extend([video,cover])
    caption=p['postCopy']
    captions.append(f'{j:02}   {name}\n\n{caption}')
    cards.append(f"""<article>
      <h2><span>{j:02}</span>{name}</h2>
      <video playsinline controls preload="none" poster="{cover}" aria-label="Play {name}"><source src="{video}" type="video/mp4"><a href="{video}">Play Reel</a></video>
      <nav><a download href="{video}">MP4 ↓</a><a download href="{cover}">Cover ↓</a></nav>
      <details><summary>Caption</summary><p>{escape(caption)}</p></details>
      </article>""")
(base/'captions.txt').write_text('\n\n\n'.join(captions)+'\n')
doc="""<!DOCTYPE html>
<html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width, initial-scale=1">
<title>Smart Family Grocery List · Instagram Reels</title>
<style>
*{box-sizing:border-box}body{margin:0;background:#fffbef;color:#093f32;font:500 16px/1.5 system-ui,sans-serif}
main{max-width:1680px;padding:clamp(18px,3vw,60px);margin:auto}header{display:flex;align-items:end;gap:18px;flex-wrap:wrap;justify-content:space-between;border-bottom:1px solid #093f3238;padding-bottom:22px}
header h1{font:bold clamp(34px,4.1vw,74px)/1.02 system-ui,sans-serif;margin:6px 0;letter-spacing:-.065em}
header h1 i{font-family:Georgia,serif;color:#096647;font-weight:500}
header small{font-weight:750;letter-spacing:.12em;text-transform:uppercase;color:#0c674b}
header div:last-child{font-size:14px;line-height:1.8}
section{display:grid;grid-template-columns:repeat(5,1fr);gap:clamp(16px,1.7vw,34px);margin:24px 0}
article{min-width:0}h2{font-size:clamp(17px,1.27vw,24px);letter-spacing:-.04em;margin:0 0 12px;font-weight:690}
h2 span{margin-right:10px;color:#9a4426;font-size:14px;font-variant-numeric:tabular-nums}
video{width:100%;display:block;aspect-ratio:9/16;object-fit:contain;border-radius:15px;background:#093f32;box-shadow:0 6px 16px #0630271a}
nav{display:flex;gap:7px;margin-top:17px}a{color:inherit;font-weight:650}
nav a{text-align:center;padding:9px 0;text-decoration:none;font-size:14px;flex:1;background:#093f32;color:white;border-radius:24px}
nav a+a{background:#d8f0cf;color:#093f32}nav a:hover{background:#ffe195;color:#093f32}
details{margin:14px 0;font-size:14px}summary{cursor:pointer;font-weight:650}p{white-space:pre-line;overflow-wrap:anywhere;user-select:all}
footer{font-size:14px;line-height:1.75;border-top:1px solid #093f3238;padding-top:14px}
@media(max-width:1110px){section{grid-template-columns:repeat(3,1fr)}}@media(max-width:760px){section{grid-template-columns:repeat(2,1fr)}}@media(max-width:485px){section{grid-template-columns:1fr}video{max-height:75vh;max-height:75svh;object-fit:contain}article{margin:auto;width:min(100%,42svh)}}
</style></head><body><main><header><div><small>Smart Family Grocery List</small><h1>Instagram <i>Reels</i></h1></div>
<div>5 films &nbsp;·&nbsp; 16 seconds each &nbsp;·&nbsp; 1080 × 1920 &nbsp;·&nbsp; 30 fps<br>Android launch campaign &nbsp;·&nbsp; <a href="captions.txt" download>All captions ↓</a></div></header>
<section>"""+'\n'.join(cards)+"""</section>
<footer>Tap play to hear the music. Each Reel opens with its matching cover. The app recordings use fictional household data.</footer>
</main><script>
const films = Array.from(document.querySelectorAll('video'))
films.forEach(film=>film.addEventListener('play',()=>films.forEach(other=>{if(other!==film)other.pause()})))
</script></body></html>"""
(base/'index.html').write_text(doc)
batch.extend(['index.html','captions.txt'])
file=base/'Smart-Family-Grocery-List-Reels.zip'
with ZipFile(file,'w',ZIP_STORED) as z:
    for f in batch:z.write(base/f,f)
with ZipFile(file) as z:
    assert z.testzip() is None
    assert z.namelist()==batch
    for f in batch:
        assert z.read(f)==(base/f).read_bytes()
print(f'Checked {len(batch)} files in {file.name} ({file.stat().st_size/1000000:.1f} MB)')

