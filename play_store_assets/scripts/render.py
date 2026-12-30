"""Compose the store series from actual ADB captures, preserving their full aspect ratio."""

import json
import math
import sys
from functools import lru_cache
from pathlib import Path

from build_capture import ASSETS, ROOT
from devices import NAMES
from PIL import Image, ImageDraw, ImageFilter, ImageFont, ImageOps

SOURCE = ASSETS / 'design_source'
sys.path.insert(0, str(SOURCE))
from artwork import ART, grocery_bag, leaf, place

CAMPAIGN = json.loads((SOURCE / 'campaign.json').read_text())
PALETTES = {
    'pine': ('#07543e', '#0b794d', '#ffffef', '#d9f893'),
    'mint': ('#e0f8da', '#9ee1c0', '#073d30', '#116540'),
    'lemon': ('#fff2bc', '#ffd276', '#113e31', '#135d3c'),
    'blush': ('#ffdfc9', '#ffb194', '#153f32', '#145f40'),
}
SANS = Path.home() / 'Library/Fonts/Montserrat-VariableFont_wght.ttf'
ITALIC = Path.home() / 'Library/Fonts/Newsreader-Italic-VariableFont_opsz,wght.ttf'


@lru_cache(maxsize=60)
def font(sz, italic=False, weight=760):
    path = ITALIC if italic else SANS
    if path.is_file():
        result = ImageFont.truetype(str(path), sz)
        result.set_variation_by_axes([weight, 54] if italic else [weight])
        return result
    if italic:
        return ImageFont.truetype('/System/Library/Fonts/Supplemental/Georgia Italic.ttf', sz)
    return ImageFont.truetype(
        '/System/Library/Fonts/Avenir Next.ttc', sz, index=0 if weight >= 670 else 5
    )


def lettering(
    img, text, center_x, center_y, width, size, color, italic=False, weight=760, align='center'
):
    # Render as a supersampled ink mask so ascenders and descenders are centered optically.
    sc = 3
    while True:
        f = font(round(size * sc), italic, weight)
        tracking = (-0.028 if not italic else -0.006) * sc * size
        lengths = [f.getlength(x) for x in text]
        extent = sum(lengths) + tracking * (len(text) - 1)
        if extent <= width * sc:
            break
        size -= 1
    tile = Image.new('L', (int(extent + size * sc * 2), round(size * sc * 2.2)))
    d = ImageDraw.Draw(tile)
    x = size * sc
    for ch, length in zip(text, lengths):
        d.text((x, size * sc * 1.3), ch, anchor='ls', font=f, fill=255)
        x += length + tracking
    mask = tile.crop(tile.getbbox())
    mask = mask.resize((round(mask.width / sc), round(mask.height / sc)), Image.Resampling.LANCZOS)
    pos = (
        round(center_x - (0 if align == 'left' else mask.width / 2)),
        round(center_y - mask.height / 2),
    )
    img.paste(color, (*pos, pos[0] + mask.width, pos[1] + mask.height), mask)
    return [*pos, pos[0] + mask.width, pos[1] + mask.height]


def gradient(w, h, start, end):
    return ImageOps.colorize(Image.linear_gradient('L').resize((w, h)), start, end)


def mark():
    # Preserve the launcher artwork. Extend its green ground to the four edges
    # to avoid a second baked-in corner mask under Google Play's device mask.
    source = Image.open(ROOT / 'assets/images/brand.png').convert('RGB')
    if source.size != (432, 432):
        raise RuntimeError('Check icon artwork framing')
    mask = Image.new('L', (360, 360))
    white = source.crop((78, 78, 354, 348)).getchannel('R')
    mask.paste(white.point(lambda v: max(0, min(255, (v - 18) * 255 / 232))), (42, 42))
    return ImageOps.colorize(
        mask.resize((512, 512), Image.Resampling.LANCZOS), '#0e8044', '#ffffff'
    ).convert('RGBA')


def save(im, path):
    dest = ASSETS / path
    dest.parent.mkdir(parents=True, exist_ok=True)
    im.save(dest, format='PNG', optimize=True)


def rays(image, x, y, angle, scale, c):
    tmp = Image.new('RGBA', (240, 240))
    d = ImageDraw.Draw(tmp)
    for a, r in [(-0.56, 79), (0, 105), (0.56, 79)]:
        p = [(120 + math.cos(a) * l, 120 + math.sin(a) * l) for l in (33, r)]
        d.line(p, c, width=13)
        for u, v in p:
            d.ellipse((u - 6, v - 6, u + 6, v + 6), fill=c)
    place(image, tmp, x, y, scale, angle)


def phone(i, raw, data):
    title, emphasis, pal, l, r, _ = data
    bg, end, ink, accent = PALETTES[pal]
    im = gradient(1080, 1920, bg, end)
    # Cropped edge illustrations frame the live interface without obscuring it.
    left, right = ART[l](), ART[r]()
    flip = i % 2 == 1
    place(im, left, -8, 1500 if flip else 420, 372 if l == 'leaves' else 315, -36 if flip else 19)
    place(im, right, 1080, 451 if flip else 1520, 357, -29 if r == 'carrot' else 37)
    place(im, leaf(True), 1047 if flip else 33, 302, 119, -38 if flip else 33)
    place(im, leaf(False), 50 if flip else 1034, 1723, 165, 46 if flip else -48)
    place(im, leaf(True), 10 if flip else 1072, 1787, 113, 73 if flip else -69)
    headline = lettering(im, title, 540, 105, 745, 101, ink, weight=755)
    rays(
        im,
        headline[0] - 24 if flip else headline[2] + 24,
        88,
        147 if flip else 33,
        117,
        ('#fcd467' if pal == 'pine' else '#258451'),
    )
    sub = lettering(im, emphasis, 540, 231, 834, 124, accent, italic=True, weight=590)
    # The UI is never redrawn or stretched. A 9:16 frame retains every row of the source.
    w, h = 864, 1536
    x, y = (1080 - w) // 2, 329
    border = 9
    rect = (x - border, y - border, x + w + border, y + h + border)
    shade = Image.new('L', im.size)
    ImageDraw.Draw(shade).rounded_rectangle(rect, 59, fill=62 if pal == 'pine' else 47)
    shade = shade.filter(ImageFilter.GaussianBlur(28))
    im.paste('#073526', (0, 23, 1080, 1943), shade)
    rim = Image.new('L', ((w + border * 2) * 2, (h + border * 2) * 2))
    ImageDraw.Draw(rim).rounded_rectangle((0, 0, rim.width - 1, rim.height - 1), 118, fill=255)
    im.paste(
        '#ffffff', rect, rim.resize((w + border * 2, h + border * 2), Image.Resampling.LANCZOS)
    )
    mask = Image.new('L', (w * 2, h * 2))
    ImageDraw.Draw(mask).rounded_rectangle((0, 0, w * 2 - 1, h * 2 - 1), 100, fill=255)
    im.paste(
        raw.resize((w, h), Image.Resampling.LANCZOS),
        (x, y),
        mask.resize((w, h), Image.Resampling.LANCZOS),
    )
    return im, {
        'bounds': [headline, sub],
        'ui': [x, y, w, h],
        'ink': [ink, accent],
        'background': [bg, end],
    }


def feature():
    im = gradient(1024, 500, '#074e39', '#0d7047')
    # Main content is inset on all sides. Only ornamentation touches the edge.
    place(im, leaf(True), -10, 40, 230, -45)
    place(im, leaf(), 33, -4, 206, -75)
    place(im, ART['orange'](), 1018, 448, 196, 10)
    place(im, leaf(True), 971, 356, 131, -48)
    place(im, leaf(), 28, 496, 127, 34)
    place(im, grocery_bag(), 745, 243, 362, -5)
    rays(im, 859, 132, 48, 102, '#feda71')
    lettering(im, 'Smart Family', 115, 173, 437, 64, '#fffdf1', weight=760, align='left')
    lettering(
        im, 'Grocery List', 111, 254, 438, 83, '#def89a', italic=True, weight=610, align='left'
    )
    lettering(
        im, 'Lists and budgets in one place', 117, 340, 430, 27, '#fffdf1', weight=530, align='left'
    )
    return im


def render():
    save(mark(), 'app_icon/app_icon_512x512.png')
    save(feature(), 'feature_graphic/feature_graphic_1024x500.png')
    details = {}
    for i, (name, data) in enumerate(zip(NAMES, CAMPAIGN, strict=True)):
        filename = f'{i + 1:02d}_{name}.png'
        with Image.open(ASSETS / 'screenshots/raw' / filename) as raw:
            if raw.size != (1080, 1920):
                raise ValueError('Unexpected capture dimensions')
            result, details[filename] = phone(i, raw, data)
            save(result, 'screenshots/phone/' + filename)
    (SOURCE / 'layout.json').write_text(json.dumps(details, indent=2) + '\n')


if __name__ == '__main__':
    render()
