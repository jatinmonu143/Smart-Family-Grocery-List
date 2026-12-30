"""Check supplementary language proofs and pack them separately."""
from copy import deepcopy
from zipfile import ZipFile, ZIP_STORED, ZIP_DEFLATED
import json
from PIL import Image
from prepare import CONFIG,TEMP,ROOT,content,digest,write
from validate import contrast

for lang in ('hi','hinglish'):
    cfg=deepcopy(CONFIG)
    folder=TEMP/('proof-'+lang)
    content(cfg,lang,folder/'marketing',folder)
    geometry=json.loads((TEMP/('geometry-'+lang+'.json')).read_text())
    results=[]
    for item in cfg['entries']:
        p=folder/item['path']
        g=geometry[item['id']]
        assert not g['errors'],(item['id'],g['errors'])
        a,b,ink,accent,_=cfg['themes'][item['theme']]
        assert min(contrast(c,d) for c in (a,b) for d in (ink,accent))>=4.5
        with Image.open(p) as im:
            assert im.size==(item['width'],item['height']) and im.format=='PNG' and im.mode=='RGB'
            im.verify()
        results.append(dict(file=item['path'],sha256=digest(p),status='pass',width=item['width'],height=item['height']))
    assert len(set(r['sha256'] for r in results))==48
    write(folder/'validation_report.json',dict(language=lang,total=48,passed=48,images=results))
    target=ROOT/'instagram_packages'/('Smart-Family-Grocery-List-posting-kit-'+lang+'.zip')
    target.parent.mkdir(exist_ok=True)
    with ZipFile(target,'w') as z:
        for p in [folder/i['file'] for i in results]+sorted((folder/'marketing').glob('*'))+[folder/'validation_report.json']:
            z.write(p,p.relative_to(folder),compress_type=ZIP_STORED if p.suffix=='.png' else ZIP_DEFLATED)
    with ZipFile(target) as z:
        assert z.testzip() is None
        print(target.name, '48 graphics verified')
