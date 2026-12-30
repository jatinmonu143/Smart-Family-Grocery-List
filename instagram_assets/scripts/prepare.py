"""Inspect Flutter sources, prepare artwork and generate post and carousel copy."""
import csv
from hashlib import sha256
import json
import os
from pathlib import Path
import random
import re
import shutil

from PIL import Image, ImageColor

B=Path(__file__).resolve().parents[1]
ROOT=B.parent
TEMP=ROOT/'build/ig'
TEMP.mkdir(parents=True,exist_ok=True)
M=B/'marketing'
ART=B/'generated_illustrations'
CONFIG=json.loads((B/'config.json').read_text())

def write(path,data):
    path.write_text(json.dumps(data,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')

def digest(path):
    return sha256(path.read_bytes()).hexdigest()

def inspect(cfg):
    def source(name):
        path=ROOT/name
        return path.read_text() if path.is_file() else ''
    manifest=source('android/app/src/main/AndroidManifest.xml')
    gradle=source('android/app/build.gradle.kts')
    theme=source('lib/core/theme.dart')
    name=re.search(r'android:label="([^"]+)"',manifest)
    pkg=re.search(r'applicationId\s*=\s*"([^"]+)"',gradle)
    if name and pkg:
        assert name[1]==cfg['app']['name'] and pkg[1]==cfg['app']['package'],'Check app identity in config.json'
    rootIcon=ROOT/cfg['app']['iconSource']
    icon=B/cfg['app']['icon']
    if not icon.exists(): shutil.copy2(rootIcon,icon)
    colors=Image.open(icon).convert('RGB').getcolors(maxcolors=2000000)
    palette=['#%02x%02x%02x'%rgb for n,rgb in sorted(colors,reverse=True)[:4]]
    screenInfo={}
    for key,filename in cfg['screenshots'].items():
        path=B/filename
        original=ROOT/cfg['capture']['source']/path.name
        if not path.exists(): shutil.copy2(original,path)
        with Image.open(path) as im:
            assert im.width*16==im.height*9 and im.width>=1080
            screenInfo[key]=dict(file=filename,size=im.size,sha256=digest(path),matchesPlayCapture=original.exists() and digest(original)==digest(path))
    sourcePaths=[p.relative_to(ROOT).as_posix() for p in sorted((ROOT/'lib/features').glob('*.dart'))]
    data=dict(identity=cfg['app'],detectedName=name and name[1],detectedPackage=pkg and pkg[1],material3='useMaterial3: true' in theme,
              themeColors=list(dict.fromkeys('#'+s for s in re.findall('0xff([0-9a-fA-F]{6})',theme))),iconDominantColors=palette,
              promotionalFonts=cfg['type'],iconSHA256=digest(icon),sources=sourcePaths,screenEvidence=screenInfo,
              privacy='Fictional local fixture only. No real accounts or user devices. Live sync is conditional and excluded from launch promises.')
    write(B/'brand_assets/app_analysis.json',data)
    if theme: assert cfg['brand']['primary'] in data['themeColors']

def illustrations():
    im=Image.open(ART/'produce.png').convert('RGBA')
    xs=[0,417,820,1254]; ys=[0,421,842,1254]
    for i,name in enumerate('basket tomato orange carrots milk bananas bread bag pear'.split()):
        x=i%3;y=i//3
        piece=im.crop((xs[x],ys[y],xs[x+1],ys[y+1]))
        box=piece.getchannel('A').point(lambda a: 255 if a>90 else 0).getbbox()
        piece=piece.crop(tuple(c+(-2 if j<2 else 2) for j,c in enumerate(box)))
        piece.save(ART/(name+'.png'))
    noise=random.Random(89)
    Image.frombytes('L',(240,240),noise.randbytes(240**2)).save(B/'brand_assets/grain.png')

def content(cfg,lang=None,dest=M,work=TEMP):
    lang=lang or os.environ.get('IG_LANGUAGE') or cfg['language']
    dest.mkdir(exist_ok=True,parents=True)
    assert lang in cfg['languages']
    cfg['language']=lang
    app=cfg['app']
    if app['publicationStatus']!='coming_soon' or app['url']:
        raise ValueError('This is a prelaunch campaign. Verify the public store listing and revise the launch copy and approvals before switching status.')
    records=cfg['entries']
    if lang!='en':
        translations=json.loads((B/cfg['localeOverrides'][lang]).read_text())
        for row in records:
            row.update(translations[row['id']])
    groups={}
    views={'dashboard':'the home dashboard with a monthly budget and active lists','lists':'separate shopping lists with progress and estimates',
           'shopping':'the shopping view with items grouped by category and a running total','favorites':'Quick Add with starred groceries and quantities',
           'family':'local household profiles and their purchase totals','budget':'the monthly limit, spending and remaining amount',
           'reports':'four months of spending and a category chart','reminders':'planned grocery trips and scheduled reminders'}
    end='।' if lang=='hi' else '.'
    for item in records:
        folder=item['folder']
        carousel=folder.startswith('carousels/')
        item['group']=item['id'][:2] if carousel else item['id']
        idx=cfg['schedule'].index(item['group'])+1
        groups.setdefault(item['group'],[]).append(item)
        item['order']=idx
        item['slide']=int(item['id'][-2:]) if carousel else 1
        item['campaign']=cfg['campaigns'][folder.split('/')[1]] if carousel else ''
        item['width'],item['height']=cfg['formats'][folder.split('/')[0]]
        item['path']=folder+'/'+item['file']
        item['hashtags']=['#'+x for x in cfg['commonTags']+cfg['topicTags'][item['topic']].split()]
        text=item['headline'].replace('|',' ')
        ui=' and '.join(views[k] for k in item['screens'])
        visual=('Android screen'+('s' if len(item['screens'])>1 else '')+' showing '+ui+'.') if ui else 'Illustration of '+', '.join(cfg['illustrations'][k] for k in item['art'])+'.'
        if item['layout']=='promo':
            visual='The app icon surrounded by an orange, a tomato, a grocery basket and bread.'
        if lang=='hi':
            names={'lists':'खरीदारी की सूचियाँ','dashboard':'होम स्क्रीन','shopping':'खरीदारी की प्रगति','budget':'मासिक बजट','family':'घर के सदस्यों की प्रोफ़ाइल','reports':'खर्च का चार्ट','reminders':'रिमाइंडर','favorites':'पसंदीदा सामान'}
            visual='ऐप में '+' और '.join(names[k] for k in item['screens'])+'।' if ui else {'cart':'सामान से भरी ट्रॉली।','market':'बाज़ार में फ़ोन देखते और सब्ज़ियाँ चुनते दो लोग।'}.get(item['art'][0],'किराने के सामान का चित्र।')
        extra=(''.join(p+end+' ' for p in item.get('points',[]))).strip()
        item['alt']=f"{app['name']}. {text} {item['support']} {extra} {visual} {item['cta']}{end}".replace('  ',' ')
        item['copy']=item['caption']+'\n\n'+item['cta']+end+'\n\n'+' '.join(item['hashtags'])
        assert not re.search(r'available on google play|download now|install now|https?://|@\w+|\b\d+ stars?\b|lorem ipsum|placeholder',str(item),re.I),item['id']
    assert len(records)==len(set(r['path'] for r in records))==len(set(r['caption'] for r in records))==48
    assert set(groups)==set(cfg['schedule'])
    combined={}
    doc=['# Smart Family Grocery List · Instagram copy', '', 'Each numbered entry is one publication. Use the combined caption for a carousel and add the individual alt text to each slide.','']
    with open(dest/'content_calendar.csv','w',newline='',encoding='utf-8-sig') as f:
        w=csv.writer(f)
        w.writerow(['Order','Week','Day','Placement','Campaign / post','Frames','Files in order','Caption with hashtags','CTA','Language','Status'])
        for idx,group in enumerate(cfg['schedule']):
            rows=groups[group]; r=rows[0]; last=rows[-1]
            name=r['campaign'] or r['title']
            if len(rows)>1:
                assert len(rows)==6
                tags=list(dict.fromkeys(t for s in rows for t in s['hashtags']))[:6]
                caption=r['caption']+'\n\n'+last['caption']+'\n\n'+last['cta']+end+'\n\n'+' '.join(tags)
                combined[group]=dict(title=name,caption=caption,slides=[i['path'] for i in rows])
            else: caption=r['copy']
            for s in rows: s['postCopy']=caption
            w.writerow([idx+1,idx//5+1,['Mon','Tue','Wed','Thu','Fri'][idx%5],r['folder'].split('/')[0],name,len(rows),' | '.join(i['path'] for i in rows),caption,last['cta'],lang,'Prelaunch'])
            doc+=['## '+str(idx+1)+'. '+name,'',caption,'']
            for s in rows:
                doc+=['### '+s['id']+' · '+s['title'],'',s['path'],'','**'+s['headline'].replace('|',' ')+'** '+s['support'],'']
                if s.get('points'): doc+=['- '+p for p in s['points']]+['']
                if len(rows)>1:doc+=['Slide copy — '+s['copy'],'']
                doc+=['Alt text — '+s['alt'],'']
    (dest/'captions.md').write_text('\n'.join(doc))
    write(dest/'captions.json',records);write(dest/'carousel_captions.json',combined)
    write(dest/'hashtags.json',{i['path']:i['hashtags'] for i in records})
    write(dest/'alt_text.json',{i['path']:i['alt'] for i in records})
    write(work/'campaign.json',cfg)
    print('Prepared',len(records),'graphics and',len(groups),'publications in',lang)

if __name__=='__main__':
    inspect(CONFIG)
    illustrations()
    content(CONFIG)
