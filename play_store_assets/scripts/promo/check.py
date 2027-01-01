"""Decode the export, validate its streams and sample transitions for visual review."""
from pathlib import Path
import hashlib,json,subprocess,re
from PIL import Image
assets=Path(__file__).resolve().parents[2]
qa=assets.parent/'build/play-video/qa'
qa.mkdir(exist_ok=True,parents=True)
file=assets/'promo_video/Smart-Family-Grocery-List-Promo.mp4'
probe=json.loads(subprocess.check_output(['ffprobe','-v','error','-show_entries','stream=codec_name,profile,codec_type,width,height,pix_fmt,color_space,display_aspect_ratio,sample_aspect_ratio,nb_frames,duration,avg_frame_rate,start_time,channels,sample_rate,bit_rate','-of','json',str(file)]))
v,a=probe['streams']
b=file.read_bytes()
assert 0<b.find(b'moov')<b.find(b'mdat')
assert (v['width'],v['height'],v['sample_aspect_ratio'],v['display_aspect_ratio'],v['pix_fmt'],v['color_space'])==(1920,1080,'1:1','16:9','yuv420p','bt709')
assert (v['codec_name'],v['avg_frame_rate'],v['nb_frames'])==('h264','30/1','900')
assert (a['codec_name'],a['channels'],a['sample_rate'])==('aac',2,'48000')
assert float(v['duration'])==float(a['duration'])==30
assert float(v['start_time'])==float(a['start_time'])==0
print(file.name,len(b),'bytes',v,a,flush=True)
decoded=subprocess.run(['ffmpeg','-hide_banner','-nostats','-xerror','-i',str(file),'-map','0:v:0','-map','0:a:0','-vf','blackdetect=d=0.03:pix_th=0.04,freezedetect=n=-64dB:d=0.5','-af','ebur128=peak=true:framelog=verbose','-f','null','-'],stderr=subprocess.PIPE,check=True,text=True).stderr
assert 'black_start' not in decoded and 'freeze_start' not in decoded,decoded[-1800:]
assert re.search(r'frame=\s*900\b',decoded)
lufs=float(re.findall(r'I:\s+([-\d.]+) LUFS',decoded)[-1])
tp=float(re.findall(r'Peak:\s+([-\d.]+) dBFS',decoded)[-1])
assert -17.5<lufs<-13.0 and tp<-.3
print('Full decode passed.',lufs,'LUFS /',tp,'dBTP',flush=True)
report=dict(name=file.name,sha256=hashlib.sha256(b).hexdigest(),bytes=len(b),video=v,audio=a,target_seconds=30,full_decode=True,black_or_frozen_segments=False,faststart=True,loudness_lufs=lufs,true_peak_dbtp=tp)
(qa/'validation.json').write_text(json.dumps(report,indent=2)+'\n')
times=[0,.95,1.97,2.97,3.88,4.68,5.61,6.3,7.03,8.41,9.03,9.85,10.35,11.79,13.4,14.4,15.08,15.5,16.45,17.34,18.22,19.18,19.51,20.4,21.12,22.15,23.46,23.98,24.58,25.3,25.85,26.89,27.48,27.86,28.65,29.965]
vf='select='+'+'.join('eq(n\\,'+str(round(t*30))+')' for t in times)+',scale=320:180:flags=lanczos'
raw=subprocess.check_output(['ffmpeg','-v','error','-i',str(file),'-an','-vf',vf,'-fps_mode','passthrough','-pix_fmt','rgb24','-f','rawvideo','-'])
step=320*180*3
assert len(raw)==step*len(times)
for k in range(3):
    sheet=Image.new('RGB',(960,720))
    for j in range(12):
        x=(j+12*k)*step
        img=Image.frombytes('RGB',(320,180),raw[x:x+step])
        sheet.paste(img,(j%3*320,j//3*180))
    sheet.save(qa/f'final{k}.jpg',quality=95)

