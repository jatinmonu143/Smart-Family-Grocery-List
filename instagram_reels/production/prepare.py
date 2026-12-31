"""Decode VFR emulator footage by original timestamps and instance the bundled fonts."""
from pathlib import Path
from fontTools.ttLib import TTFont
from fontTools.varLib.instancer import instantiateVariableFont
import json,subprocess
R=Path(__file__).resolve().parents[2]
W=R/'build/reels'
art=R/'instagram_assets'
for filename,wt,out in [('bricolage-grotesque',800,'Display'),('fraunces',630,'Italic'),('dm-sans',760,'Body'),('dm-sans',560,'Medium')]:
    font=TTFont(art/'brand_assets'/(filename+'.woff2'))
    font=instantiateVariableFont(font,{'wght':wt})
    font.flavor=None
    font.save(W/'work'/(out+'.ttf'))
for i in range(1,6):
    inp=W/'raw'/f'{i}.mp4'
    if not inp.exists(): continue
    dest=W/'work'/str(i)
    dest.mkdir(exist_ok=True,parents=True)
    ts=dest/'time.json'
    if ts.exists() and inp.stat().st_mtime<ts.stat().st_mtime:continue
    frames=json.loads(subprocess.check_output(['ffprobe','-v','error','-select_streams','v:0','-show_entries','frame=pts_time','-of','json',str(inp)]))['frames']
    pts=[round(float(f['pts_time']),5) for f in frames]
    subprocess.run(['ffmpeg','-v','error','-y','-i',str(inp),'-map','0:v:0','-fps_mode','passthrough','-start_number','0','-compression_level','2',str(dest/'%03d.png')],check=True)
    ts.write_text(json.dumps(pts))
    print(i,len(pts),pts[-1])

