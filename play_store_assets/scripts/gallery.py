"""Create a self-contained local gallery and upload-only archive after validation."""

import json
import zipfile

from build_capture import ASSETS, ROOT
from checks import validate


def publish():
    report = validate()
    template = (ASSETS / 'design_source/gallery.html').read_text()
    data = json.dumps(report, ensure_ascii=False).replace('</', '<\\/')
    gallery = ASSETS / 'preview/index.html'
    gallery.parent.mkdir(exist_ok=True)
    gallery.write_text(template.replace('__REPORT__', data))
    folder = ROOT / 'build/play-store'
    folder.mkdir(parents=True, exist_ok=True)

    def archive(name, files, base):
        path = folder / ('Smart-Family-Grocery-List-' + name + '.zip')
        with zipfile.ZipFile(path, 'w', zipfile.ZIP_DEFLATED) as out:
            for f in files:
                out.write(f, f.relative_to(base))
        with zipfile.ZipFile(path) as z:
            if z.testzip() is not None or len(z.infolist()) != len(files):
                raise RuntimeError('Archive failed verification')
        print(path.relative_to(ROOT))

    upload = [ASSETS / img['path'] for img in report['images'] if img['upload']]
    archive('upload', upload, ASSETS)
    allowed = {'.png', '.py', '.dart', '.json', '.sh', '.md', '.html'}
    files = [
        f
        for f in sorted(ASSETS.rglob('*'))
        if f.is_file()
        and not f.is_symlink()
        and (f.suffix in allowed or (f.suffix == '.txt' and ASSETS / 'listing' in f.parents))
        and not any(p.startswith('.') for p in f.relative_to(ASSETS).parts)
    ]
    archive('play-store-assets', files, ROOT)
    print(gallery.relative_to(ROOT))


if __name__ == '__main__':
    publish()
