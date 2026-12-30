"""Compile a file://-friendly gallery with embedded data."""
import json
from prepare import B, M

source=B/'design_templates'
rows=json.loads((M/'captions.json').read_text())
metrics=json.loads((B/'validation_report.json').read_text())['images']
for row,meta in zip(rows,metrics,strict=True):
    assert row['path']==meta['path']
    row.update({k:meta[k] for k in ('bytes','status')})
data=json.dumps(rows,ensure_ascii=False).replace('<',r'\u003c')
html=(source/'gallery.html').read_text().replace('__LOGIC__',(source/'gallery.js').read_text()).replace('__DATA__',data)
(B/'preview/index.html').write_text(html)
print('Generated local preview gallery with',len(rows),'assets')
