"""Capture actual gestures in the isolated demo build on a disposable Android emulator."""
import time, sys, socket, subprocess, json, re
from pathlib import Path
ROOT=Path(__file__).resolve().parents[2]
sys.path.insert(0,str(ROOT/'play_store_assets/scripts'))
import devices
import build_capture
W=ROOT/'build/reels'
W.mkdir(exist_ok=True,parents=True)
devices.WORK=W
RAW=W/'raw'
RAW.mkdir(exist_ok=True)
apk=ROOT/'build/play-tools/store-capture.apk'
if not apk.exists() or '--rebuild' in sys.argv:
    build_capture.WORK=W
    apk=build_capture.APK=W/'demo.apk'
    build_capture.build()
# Seconds after starting the screen recorder, physical pixels on 1080 x 1920.
plans={
1:('dashboard',360,[(2,320,1820),(5,410,435),(8,795,1817),(11,97,678)]),
2:('shopping',376,[(2,403,1008),(5,103,691),(8,101,688),(11,820,1280,820,630,670)]),
3:('budget',376,[(2,870,1450,870,631,670),(5,886,530,886,1510,600),(7.5,932,75),(10,843,1528,843,355,755)]),
4:('favorites',360,[(2,562,375),(4.5,950,517),(7.6,232,668),(10.7,955,674)]),
5:('lists',376,[(2,390,806),(5,768,1814),(8,103,685),(11,108,676)])}
def capture(adb,serial,idx,route,dpi,actions):
    adb('shell','am','force-stop',devices.APP)
    adb('shell','wm','density',str(dpi))
    with socket.socket() as server:
        server.bind(('127.0.0.1',0));server.listen(1);server.settimeout(40)
        adb('reverse',devices.PORT,'tcp:'+str(server.getsockname()[1]))
        adb('shell','am','start','-W','-n',devices.APP+'/com.smartfamily.grocerylist.MainActivity')
        with server.accept()[0] as sock,sock.makefile('rwb') as stream:
            sock.settimeout(45)
            assert stream.readline().strip()==b'ready'
            time.sleep(1)
            focus=adb('shell','dumpsys','window','windows')
            if 'ImmersiveModeConfirmation' in focus:
                t=adb('exec-out','uiautomator','dump','/dev/tty')
                hit=re.search(r'text="Got it"[^>]+bounds="\[(\d+),(\d+)\]\[(\d+),(\d+)\]"',t,re.I)
                if hit:
                    x,y,u,v=map(int,hit.groups());adb('shell','input','tap',str((x+u)//2),str((y+v)//2));time.sleep(.9)
            stream.write((route+'\n').encode());stream.flush()
            reply=stream.readline().decode().strip();print('Start',idx,reply)
            assert reply.startswith('ok '+route+' ')
            if idx==5:
                adb('shell','cmd','connectivity','airplane-mode','enable')
                adb('shell','svc','wifi','disable');adb('shell','svc','data','disable')
                time.sleep(1.2)
                net={p:adb('shell','settings','get','global',p) for p in ['airplane_mode_on','wifi_on','mobile_data']}
                print('Offline check',net)
                assert net==dict(airplane_mode_on='1',wifi_on='0',mobile_data='0')
                (RAW/'offline.json').write_text(json.dumps(net))
            time.sleep(1)
            assert any('mCurrentFocus' in line and devices.APP in line for line in adb('shell','dumpsys','window').splitlines())
            remote=f'/sdcard/reel{idx}.mp4'
            t=time.monotonic()
            proc=subprocess.Popen([devices.ADB,'-s',serial,'shell','screenrecord','--size','1080x1920','--bit-rate','20000000','--time-limit','15',remote],stdout=subprocess.PIPE,stderr=subprocess.STDOUT)
            events=[]
            for at,*coords in actions:
                time.sleep(max(0,at-(time.monotonic()-t)))
                if proc.poll()!=None:raise RuntimeError(proc.stdout.read().decode())
                before=time.monotonic()
                adb('shell','input','tap' if len(coords)==2 else 'swipe',*map(str,coords))
                events.append({'start':round(before-t,3),'end':round(time.monotonic()-t,3),'coords':coords})
            log=proc.communicate(timeout=30)[0].decode()
            assert proc.returncode==0,log
            adb('pull',remote,str(RAW/f'{idx}.mp4'))
            (RAW/f'{idx}.json').write_text(json.dumps(dict(route=route,events=events,recorder=log),indent=2))
            print('Recorded',idx,(RAW/f'{idx}.mp4').stat().st_size,events)
            stream.write(b'done\n');stream.flush()
with devices.device('phone') as (adb,serial):
    assert 'Success' in adb('install',str(apk),timeout=150)
    for key in ['animator_duration_scale','transition_animation_scale','window_animation_scale']:
        adb('shell','settings','put','global',key,'1')
    adb('shell','settings','put','system','screen_off_timeout','1200000')
    for k,p in plans.items():
        if len(sys.argv)>1 and any(s.isdigit() for s in sys.argv[1:]) and str(k) not in sys.argv[1:]: continue
        capture(adb,serial,k,*p)

