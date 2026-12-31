"""Check exported Reels and produce review sheets by decoding their MP4s."""
from pathlib import Path
from PIL import Image,ImageChops,ImageStat
import hashlib,json,re,subprocess
base=Path(__file__).resolve().parents[1]
qa=base.parent/'build/reels/qa'
qa.mkdir(parents=True,exist_ok=True)
posts=[p for p in json.loads((base.parent/'instagram_assets/marketing/captions.json').read_text()) if p['folder']=='reel_covers']
results=[]
for i,p in enumerate(posts,1):
    f=base/'videos'/p['file'].replace('.png','.mp4')
    data=json.loads(subprocess.check_output(['ffprobe','-v','error','-show_entries','stream=codec_name,codec_type,width,height,nb_frames,pix_fmt,duration,sample_aspect_ratio,avg_frame_rate,channels,sample_rate,color_space:format=size','-of','json',str(f)]))
    v,a=data['streams']
    assert (v['codec_name'],v['width'],v['height'],v['sample_aspect_ratio'],v['avg_frame_rate'],v['pix_fmt'],v['color_space'],v['nb_frames']) == ('h264',1080,1920,'1:1','30/1','yuv420p','bt709','480')
    assert (a['codec_name'],a['sample_rate'],a['channels'])==('aac','48000',2)
    assert float(v['duration'])==float(a['duration'])==16
    b=f.read_bytes()
    assert 0<b.find(b'moov')<b.find(b'mdat')
    check=subprocess.run(['ffmpeg','-xerror','-hide_banner','-nostats','-i',str(f),'-map','0:v','-map','0:a','-vf','blackdetect=d=0.03:pix_th=0.06,freezedetect=n=-65dB:d=0.40','-af','ebur128=peak=true:framelog=verbose','-f','null','-'],stderr=subprocess.PIPE,check=True,text=True).stderr
    assert 'black_start' not in check and 'freeze_start' not in check,check[-1700:]
    assert re.search(r'frame=\s*480\b',check)
    loudness=float(re.findall(r'I:\s+([-\d.]+) LUFS',check)[-1])
    tp=float(re.findall(r'Peak:\s+([-\d.]+) dBFS',check)[-1])
    assert -19<loudness<-12 and tp<-.1
    frames=[0,41,46,51,75,98,142,184,209,237,272,313,356,389,405,411,433,479]
    if i==4:frames[7]=157
    rule='select='+'+'.join('eq(n\\,'+str(n)+')' for n in frames)+',scale=162:288:flags=lanczos'
    data=subprocess.check_output(['ffmpeg','-v','error','-i',str(f),'-an','-vf',rule,'-fps_mode','passthrough','-pix_fmt','rgb24','-f','rawvideo','-'])
    sheet=Image.new('RGB',(162*6,288*3))
    step=162*288*3
    assert len(data)==step*len(frames)
    for j,frame in enumerate(frames):
        img=Image.frombytes('RGB',(162,288),data[j*step:(j+1)*step])
        sheet.paste(img,(162*(j%6),288*(j//6)))
        if j==0:
            orig=Image.open(base.parent/'instagram_assets'/p['path']).convert('RGB').resize(img.size,Image.Resampling.LANCZOS)
            diff=max(ImageStat.Stat(ImageChops.difference(img,orig)).mean)
            assert diff<6,diff
    sheet.save(qa/('final'+str(i)+'.jpg'),quality=94)
    print(f.name, 'LUFS',loudness,'dBTP',tp,'cover MAE',round(diff,2),flush=True)
    results.append(dict(file='videos/'+f.name,sha256=hashlib.sha256(b).hexdigest(),bytes=len(b),video=v,audio=a,loudness_LUFS=loudness,true_peak_dBTP=tp,full_decode=True,fast_start=True,cover_match=True,black_or_frozen_sections=False))
assert len(results)==5
(base/'verification.json').write_text(json.dumps(results,indent=2)+'\n')

