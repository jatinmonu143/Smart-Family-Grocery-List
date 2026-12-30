"""Optional Android refresh. Only the disposable emulator and a demo build are used."""
from pathlib import Path
import shutil
import sys
from tempfile import TemporaryDirectory
from PIL import Image

BASE = Path(__file__).resolve().parents[1]
ROOT = BASE.parent
sys.path.insert(0, str(ROOT/'play_store_assets/scripts'))
import build_capture
import devices

def refresh():
    scratch = ROOT/'build/ig'
    scratch.mkdir(exist_ok=True,parents=True)
    with TemporaryDirectory(prefix='demo-',dir=scratch) as tmp:
        stage=Path(tmp)
        build_capture.WORK=devices.WORK=devices.ASSETS=stage
        build_capture.APK=devices.APK=stage/'capture.apk'
        build_capture.build()
        devices.capture('phone')
        captures=sorted((stage/'screenshots/raw').glob('*.png'))
        assert len(captures)==8
        for p in captures:
            with Image.open(p) as im:
                assert im.size==(1080,1920)
                im.verify()
        for p in captures:
            shutil.copy2(p,BASE/'raw_screenshots'/p.name)
        shutil.copy2(stage/'design_source/phone.json',BASE/'raw_screenshots/capture.json')
        print('Captured eight demo screens on a disposable Android phone.')

if __name__=='__main__':
    refresh()
