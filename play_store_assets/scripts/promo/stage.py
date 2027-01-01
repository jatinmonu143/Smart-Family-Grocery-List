"""Stage the source footage, vector props and the Play campaign fonts for the edit."""
from pathlib import Path
import subprocess,sys,json,hashlib
here=Path(__file__).resolve().parent
play=here.parents[1]
root=play.parent
build=root/'build/play-video'
work=build/'work'
work.mkdir(parents=True,exist_ok=True)
if 'type' in sys.argv:
    from fontTools.ttLib import TTFont
    from fontTools.varLib.instancer import instantiateVariableFont
    for nm,f,w in [('Head','Montserrat-VariableFont_wght.ttf',760),('Label','Montserrat-VariableFont_wght.ttf',610),('Copy','Montserrat-VariableFont_wght.ttf',520),('Serif','Newsreader-Italic-VariableFont_opsz,wght.ttf',610)]:
        font=TTFont(Path.home()/'Library/Fonts'/f)
        axes={a.axisTag:(w if a.axisTag=='wght' else 54) for a in font['fvar'].axes}
        instantiateVariableFont(font,axes).save(work/(nm+'.ttf'))
    sys.exit()
if 'art' in sys.argv:
    sys.path.insert(0,str(play/'design_source'))
    import artwork as design
    # Export the original Play campaign's component drawings for motion graphics.
    for nm,stroke in dict(**design.ART,leaf=design.leaf,lime=lambda:design.leaf(True),loaf=design.loaf,bag=design.grocery_bag).items():
        stroke().save(work/(nm+'.png'))
    sys.exit()
for n in range(1,8):
    src=(root/'build/reels' if n<6 else build)/'raw'/str(n)
    video=src.with_suffix('.mp4')
    if not video.exists():continue
    d=work/str(n)
    d.mkdir(exist_ok=True,parents=True)
    info=src.with_suffix('.json')
    if not info.exists():continue
    meta=json.loads(info.read_text())
    sha=hashlib.sha256(video.read_bytes()).hexdigest()
    if (d/'clip.json').exists() and json.loads((d/'clip.json').read_text()).get('sha256')==sha:continue
    probe=json.loads(subprocess.check_output(['ffprobe','-v','error','-select_streams','v:0','-show_entries','stream=width,height:frame=pts_time','-of','json',str(video)]))
    assert probe['streams'][0]==dict(width=1080,height=1920)
    stamps=[float(f['pts_time']) for f in probe['frames']]
    subprocess.run(['ffmpeg','-v','error','-y','-i',str(video),'-map','0:v:0','-vf','settb=1/30,setpts=N','-enc_time_base','1/30','-fps_mode','passthrough','-start_number','0','-compression_level','2',str(d/'%03d.png')],check=True)
    assert (d/f'{len(stamps)-1:03d}.png').exists()
    meta.update(sha256=sha,times=stamps)
    (d/'clip.json').write_text(json.dumps(meta,indent=2))
    print(n,len(stamps),stamps[-1])

