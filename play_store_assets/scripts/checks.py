"""Verify exported PNGs against the Play requirements and the project brief."""

import hashlib
import json
import re
from datetime import UTC, datetime

from build_capture import ASSETS
from devices import NAMES, PROFILES, capture_density
from PIL import Image, ImageChops, ImageColor, ImageStat

SOURCE = ASSETS / 'design_source'
LINKS = [
    'https://support.google.com/googleplay/android-developer/answer/9866151?hl=en',
    'https://developer.android.com/distribute/google-play/resources/icon-design-specifications',
]
HEADINGS = [
    'Dashboard',
    'Shopping lists',
    'Shopping mode',
    'Quick Add & Favorites',
    'Family profiles',
    'Monthly budget',
    'Reports & Analytics',
    'Reminders',
]
FOLDERS = {
    'phone': 'screenshots/phone',
    'raw': 'screenshots/raw',
    '7_inch': 'tablet/7_inch',
    '10_inch': 'tablet/10_inch',
}


def luminance(color):
    def linear(v):
        v = v / 255
        return v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4

    return sum(x * linear(y) for x, y in zip((0.2126, 0.7152, 0.0722), ImageColor.getrgb(color)))


def contrast(fg, bg):
    a, b = sorted((luminance(fg), luminance(bg)))
    return round((b + 0.05) / (a + 0.05), 2)


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def validate():
    campaign = json.loads((SOURCE / 'campaign.json').read_text())
    layout = json.loads((SOURCE / 'layout.json').read_text())
    alt = {}
    entries = []
    global_errors = []
    files = [
        (
            'icon',
            'app_icon/app_icon_512x512.png',
            'App icon',
            'White basket, checkmark and leaf on a green square for Smart Family Grocery List.',
        ),
        (
            'feature',
            'feature_graphic/feature_graphic_1024x500.png',
            'Feature graphic',
            'Smart Family Grocery List. Lists and budgets in one place. A grocery bag holds bread and fresh produce.',
        ),
    ]
    for kind, folder in FOLDERS.items():
        captures = sorted((ASSETS / folder).glob('*.png'))
        if len(captures) != 8:
            global_errors.append(f'Expected eight files in {folder}')
        for i, name in enumerate(NAMES):
            rel = f'{folder}/{i + 1:02d}_{name}.png'
            files.append((kind, rel, HEADINGS[i], campaign[i][-1]))
    for kind, rel, title, description in files:
        alt[rel] = description
        path = ASSETS / rel
        errors = []

        def require(test, reason, issues=errors):
            if not test:
                issues.append(reason)

        if not path.is_file():
            global_errors.append('Missing ' + rel)
            continue
        icon = kind == 'icon'
        portrait = kind in FOLDERS
        size = path.stat().st_size
        header = path.read_bytes()[:32]
        require(header[:8] == b'\x89PNG\r\n\x1a\n', 'PNG signature')
        require(
            header[24] == 8 and header[25] == (6 if icon else 2),
            '8 bits per channel and correct color type',
        )
        require(size <= (1024 * 1024 if icon else 8000000), 'File size')
        require(0 < len(description) <= 140, 'Alt text length')
        with Image.open(path) as im:
            im.load()
            w, h = im.size
            require(
                im.mode == ('RGBA' if icon else 'RGB') and 'transparency' not in im.info,
                'Color mode',
            )
            require('exif' not in im.info and not im.text, 'No embedded metadata')
            # Downsampling a tablet list to a thumbnail erases the text.
            # Test actual pixel variance and coverage at source resolution.
            gray = im.convert('L')
            require(
                ImageStat.Stat(gray).stddev[0] > 10 and sum(gray.histogram()[:128]) > w * h * 0.002,
                'Nonblank frame',
            )
            expected = (
                PROFILES['phone' if kind == 'raw' else kind][1:3]
                if portrait
                else ((512, 512) if icon else (1024, 500))
            )
            require(im.size == expected, 'Dimensions')
            item = {
                'path': rel,
                'type': kind,
                'name': title,
                'width': w,
                'height': h,
                'mode': im.mode,
                'bytes': size,
                'sha256': sha(path),
                'alt': description,
                'upload': kind != 'raw',
            }
            if icon:
                require(im.getchannel('A').getextrema() == (255, 255), 'Opaque full bleed')
                require(
                    len({im.getpixel((x, y)) for x in (0, w - 1) for y in (0, h - 1)}) == 1,
                    'Unmasked corners',
                )
            if portrait:
                require(
                    16 * w == 9 * h and 1080 <= w < h <= 3840 and h < 2.3 * w,
                    'Portrait size and aspect',
                )
            if kind == 'phone':
                design = layout[path.name]
                bounds = design['bounds']
                text_area = sum((r - l) * (b - t) for l, t, r, b in bounds) / (w * h)
                require(text_area <= 0.2 and bounds[1][3] < h * 0.20, 'Headline footprint')
                require(
                    0 < bounds[0][1] < bounds[0][3] < bounds[1][1]
                    and all(l > 0 and r < w for l, t, r, b in bounds),
                    'Headline clearance',
                )
                # The text lies in the upper 20 percent of the vertical gradient.
                a, b = [ImageColor.getrgb(c) for c in design['background']]
                worst_end = '#' + ''.join(f'{round(x * 0.8 + y * 0.2):02x}' for x, y in zip(a, b))
                ratios = [
                    min(contrast(c, z) for z in [design['background'][0], worst_end])
                    for c in design['ink']
                ]
                require(min(ratios) >= 4.5, 'Headline contrast')
                left, top, pw, ph = design['ui']
                require(
                    pw * 16 == ph * 9
                    and top > bounds[1][3]
                    and top + ph < h
                    and left * 2 + pw == w,
                    'Complete aligned screenshot',
                )
                with Image.open(ASSETS / 'screenshots/raw' / path.name) as orig:
                    scaled = orig.resize((pw, ph), Image.Resampling.LANCZOS)
                    region = im.crop((left, top, left + pw, top + ph))
                    diff = ImageChops.difference(scaled, region)
                    require(
                        diff.crop((55, 0, pw - 55, ph)).getbbox() is None
                        and diff.crop((0, 55, pw, ph - 55)).getbbox() is None,
                        'Real UI pixel match',
                    )
                item.update(
                    {
                        'promotional_text_fraction': round(text_area, 4),
                        'minimum_text_contrast': min(ratios),
                        'source': 'screenshots/raw/' + path.name,
                    }
                )
                copy = ' '.join(campaign[int(path.name[:2]) - 1][:2])
                require(
                    not re.search(
                        r'install|download|#1|top rated|best|sale|award|free|try now|million|★',
                        copy,
                        re.IGNORECASE,
                    ),
                    'Promotional wording',
                )
            if kind in ['raw', '7_inch', '10_inch']:
                profile = 'phone' if kind == 'raw' else kind
                evidence = json.loads((SOURCE / (profile + '.json')).read_text())
                model, _, _, dpi = PROFILES[profile]
                actual = evidence['frames'][path.stem[3:]]
                require(
                    evidence['profile'] == model
                    and evidence['density'] == dpi
                    and evidence['size'] == [w, h],
                    'AVD metadata',
                )
                dpi = capture_density(profile, path.stem[3:])
                require(
                    actual == f'{w * 160 / dpi:.1f}x{h * 160 / dpi:.1f}',
                    'Rendered logical viewport',
                )
                item.update({'avd': model, 'density': dpi, 'viewport_dp': actual})
            item.update({'status': 'fail' if errors else 'pass', 'errors': errors})
            entries.append(item)
    extra = {f.relative_to(ASSETS).as_posix() for f in ASSETS.rglob('*.png')} - set(alt)
    if extra:
        global_errors.append('Uncatalogued PNGs ' + str(extra))
    if len({x['sha256'] for x in entries}) != len(entries):
        global_errors.append('Duplicate image')
    passed = sum(x['status'] == 'pass' for x in entries)
    report = {
        'app': 'Smart Family Grocery List',
        'package': 'com.smartfamily.grocerylist',
        'checked_utc': datetime.now(UTC).isoformat(),
        'sources': LINKS,
        'status': 'pass' if passed == len(files) and not global_errors else 'fail',
        'total': len(entries),
        'passed': passed,
        'upload_count': sum(x['upload'] for x in entries),
        'errors': global_errors,
        'images': entries,
        'scope': 'Automated technical checks. Inspect the gallery for visual quality, accurate claims, private information and third-party marks before each submission. Play Console makes the final determination.',
    }
    for filename, data in [('alt_text.json', alt), ('validation_report.json', report)]:
        (ASSETS / filename).write_text(json.dumps(data, ensure_ascii=False, indent=2) + '\n')
    if report['status'] != 'pass':
        raise RuntimeError(
            str(global_errors) + str([(v['path'], v['errors']) for v in entries if v['errors']])
        )
    print(f'{passed} PNGs passed, {report["upload_count"]} for upload.')
    return report


if __name__ == '__main__':
    validate()
