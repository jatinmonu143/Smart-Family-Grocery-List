"""Write a posting kit and an editable project archive. No APKs or credentials."""
from zipfile import ZipFile, ZIP_STORED, ZIP_DEFLATED
from prepare import ROOT,B,M,digest
import json
report=json.loads((B/'validation_report.json').read_text())
assert report['passed']==report['total']==48 and report['status']=='pass'
for row in report['images']:
    assert digest(B/row['path'])==row['sha256']
dest=ROOT/'instagram_packages'
dest.mkdir(exist_ok=True)
for editable in (False,True):
    name='editable' if editable else 'posting-kit'
    path=dest/('Smart-Family-Grocery-List-'+name+'-'+report['language']+'.zip')
    sources=[B/r['path'] for r in report['images']]+[B/'validation_report.json']
    sources+=[M/f for f in ('captions.md','captions.json','carousel_captions.json','alt_text.json','hashtags.json','content_calendar.csv')]
    if editable:
        sources=[ROOT/'generate_instagram_assets.sh']+[p for p in sorted(B.rglob('*'))
            if p.is_file() and not p.is_symlink() and not any(c.startswith('.') or c=='__pycache__' for c in p.relative_to(B).parts)
            and p.suffix in {'.png','.jpg','.json','.md','.html','.js','.css','.csv','.py','.cjs','.txt','.woff2','.svg'}]
    with ZipFile(path,'w') as z:
        for p in sources:
            z.write(p,p.relative_to(ROOT if editable else B),compress_type=ZIP_STORED if p.suffix in ('.png','.jpg','.woff2') else ZIP_DEFLATED)
    with ZipFile(path) as z:
        assert z.testzip() is None
        if not editable:assert sum(n.endswith('.png') for n in z.namelist())==48
        print('Checked',path.relative_to(ROOT),len(z.namelist()),'files')
