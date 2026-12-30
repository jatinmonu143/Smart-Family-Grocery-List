"""Audit every exported PNG, content, sources, layout and profile crop."""
import json
import re
from collections import Counter
from datetime import datetime,timezone
from PIL import Image, ImageDraw, ImageColor
from prepare import B,TEMP,M,digest,write

def light(value):
    values=[n/255 for n in ImageColor.getrgb(value)]
    return sum(v*w for v,w in zip([n/12.92 if n<=.04045 else ((n+.055)/1.055)**2.4 for n in values],[.2126,.7152,.0722]))

def contrast(a,b):
    x,y=sorted([light(a),light(b)])
    return round((y+.05)/(x+.05),2)

def main():
    cfg=json.loads((TEMP/'campaign.json').read_text())
    rows=json.loads((M/'captions.json').read_text())
    geo=json.loads((TEMP/'geometry.json').read_text())
    analysis=json.loads((B/'brand_assets/app_analysis.json').read_text())
    checked=json.loads((B/'brand_assets/reviewed_captures.json').read_text())
    screenChanges=[k for k,s in analysis['screenEvidence'].items() if s['sha256'] not in checked.get(k,[])]
    out=B/'preview'
    thumbs=out/'thumbs';thumbs.mkdir(exist_ok=True,parents=True)
    seen=set()
    count=Counter()
    results=[]
    for r in rows:
        name=r['id']; file=B/r['path']; errors=list(geo[name]['errors'])
        count[r['folder']]+=1
        a,b,ink,accent,halo=cfg['themes'][r['theme']]
        ratio=min(contrast(text,bg) for text in [ink,accent] for bg in [a,b])
        if ratio<4.5: errors.append('contrast')
        if geo[name]['headlinePx']<52 or geo[name]['supportPx']<31:errors.append('type too small')
        if any(key in screenChanges for key in r['screens']):errors.append('new source needs visual review')
        for key in ['headline','support','cta','caption','title','alt','hashtags']:
            if not r[key]:errors.append('missing '+key)
        copy=' '.join(str(r[key]) for key in ('headline','support','caption','cta','postCopy'))
        if re.search(r'[\w.]+@[\w.]+|https?://|download now|available on google play|#1\b|watermark|debug banner|lorem|guaranteed|API[_ ]KEY|bearer\s|service_role|[0-9]{9,}',copy,re.I):errors.append('unexpected claim, URL or identifier')
        with Image.open(file) as im:
            im.load()
            if im.format!='PNG' or im.size!=(r['width'],r['height']) or im.mode!='RGB':errors.append('format or dimensions')
            if min(h-l for l,h in im.getextrema())<55:errors.append('flat output')
            im.thumbnail((496,882),Image.Resampling.LANCZOS)
            im.save(thumbs/(name+'.jpg'),quality=88,optimize=True,subsampling=0)
        sha=digest(file)
        if sha in seen:errors.append('duplicate image')
        seen.add(sha)
        results.append(dict(id=name,path=r['path'],bytes=file.stat().st_size,sha256=sha,width=r['width'],height=r['height'],
                            ratio={1350:'4:5',1080:'1:1',1920:'9:16'}[r['height']],mode='RGB',contrast=ratio,
                            status='review' if errors else 'pass',errors=errors,**{k:v for k,v in geo[name].items() if k!='errors'}))
    assert sorted(count.values())==[5,5,5,6,6,6,15]
    assert len({r['order'] for r in rows})==33
    assert len({r['headline'] for r in rows})==48
    failed=[r['id'] for r in results if r['errors']]
    report=dict(app=cfg['app']['name'],package=cfg['app']['package'],language=cfg['language'],createdUTC=datetime.now(timezone.utc).isoformat(),
        images=results,counts=dict(count),passed=48-len(failed),total=48,status='review' if failed else 'pass',failed=failed,
        scope='Structural validation plus manual English proofs. Contrast measures type against the two background endpoints. Safe bounds apply to type, logo, CTA and device. Decorative fruit may bleed beyond the canvas.',
        checks=['PNG, RGB, dimensions and aspect','Distinct PNG hashes and headlines','Headline, subcopy and CTA matched DOM','Unstretched 9:16 screenshots and source allowlist','Contrast, type sizes and composition bounds','Story and Reel margins and square title crop','Caption, claim and contact pattern checks'],
        prelaunch='Unverified availability. No Google Play badge, link or QR code.',changedScreens=screenChanges,
        minContrast=min(x['contrast'] for x in results),publications=33)
    write(B/'validation_report.json',report)
    # All images on one contact sheet and two additional crop proofs.
    for name,items,cols,w,ar in [('overview',rows,6,254,None),('reels-square',rows[-5:],5,300,1),('reels-portrait',rows[-5:],5,300,.75)]:
        backgrounds='#f5f5ee';pos=14;steps=[]
        for idx in range(0,len(items),cols):
            h=round(w/ar) if ar else int(max(i['height'] for i in items[idx:idx+cols])*w/1080)
            steps.append((pos,h));pos+=h+28
        proof=Image.new('RGB',(cols*(w+12)+14,pos),backgrounds);draw=ImageDraw.Draw(proof)
        for j,r in enumerate(items):
            y,h=steps[j//cols];x=14+(j%cols)*(w+12)
            with Image.open(thumbs/(r['id']+'.jpg')) as im:
                if ar:
                    delta=round((im.height-im.width/ar)/2)
                    im=im.crop((0,delta,im.width,im.height-delta))
                im.thumbnail((w,h),Image.Resampling.LANCZOS)
                proof.paste(im,(x,y+(h-im.height)//2))
                draw.text((x,y+h+4),r['id'],fill='#0c4935')
        proof.save(out/(name+'.jpg'),quality=91,subsampling=0)
    print('Passed',report['passed'],'of 48. Minimum contrast',report['minContrast'])
    if failed:
        for r in results:
            if r['errors']:print(r['id'],r['errors'])
        raise SystemExit('Review flagged assets before publishing.')
if __name__=='__main__':main()
