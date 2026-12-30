"""Original produce illustrations for this listing. All coordinates are in a 200-unit square."""

import math

from PIL import Image, ImageDraw

SIZE = 800
S = SIZE / 200


def make():
    return Image.new('RGBA', (SIZE, SIZE))


class Brush:
    def __init__(self, im):
        self.im = im
        self.d = ImageDraw.Draw(im)

    def oval(self, x, y, w, h, c):
        self.d.ellipse([round(t * S) for t in (x - w, y - h, x + w, y + h)], fill=c)

    def line(self, points, c, w=2):
        self.d.line(
            [(round(x * S), round(y * S)) for x, y in points],
            fill=c,
            width=round(S * w),
            joint='curve',
        )
        for x, y in (points[0], points[-1]):
            self.oval(x, y, w / 2, w / 2, c)

    def path(self, color, start, *segments, stroke=0):
        pts = [start]
        for seg in segments:
            if len(seg) == 2:
                pts.append(seg)
                continue
            x, y = pts[-1]
            x1, y1, x2, y2, x3, y3 = seg
            for i in range(1, 33):
                t = i / 32
                u = 1 - t
                pts.append(
                    (
                        u**3 * x + 3 * u * u * t * x1 + 3 * u * t * t * x2 + t**3 * x3,
                        u**3 * y + 3 * u * u * t * y1 + 3 * u * t * t * y2 + t**3 * y3,
                    )
                )
        if stroke:
            self.line(pts, color, stroke)
        else:
            self.d.polygon([(round(x * S), round(y * S)) for x, y in pts], fill=color)


def place(im, tile, x, y, size, angle=0):
    # Rotate before reducing size so curved edges remain smooth.
    obj = tile.rotate(angle, Image.Resampling.BICUBIC, expand=True) if angle else tile
    w = round(size * obj.width / tile.width)
    h = round(size * obj.height / tile.width)
    obj = obj.resize((w, h), Image.Resampling.LANCZOS)
    pos = (round(x - w / 2), round(y - h / 2))
    if im.mode == 'RGBA':
        im.alpha_composite(obj, pos)
    else:
        im.paste(obj, pos, obj)


def leaf(light=False):
    tile = make()
    d = Brush(tile)
    a, b, c = ('#a3d950', '#67b841', '#257548') if light else ('#41ae68', '#168759', '#07583b')
    d.path(a, (99, 188), (35, 149, 20, 56, 100, 9), (163, 43, 174, 124, 99, 188))
    d.path(b, (99, 188), (102, 143, 87, 74, 100, 9), (163, 43, 174, 124, 99, 188))
    d.path(c, (99, 195), (97, 143, 90, 90, 100, 47), stroke=4)
    for i in range(3):
        y = 92 + i * 29
        d.line([(96, y), (73 - i * 2, y - 24)], c, 3)
        d.line([(97, y + 8), (124 - i * 2, y - 19)], c, 3)
    return tile


def leaves():
    tile = make()
    for x, y, s, a in [(123, 123, 148, -60), (73, 96, 176, 26), (137, 64, 131, -39)]:
        place(tile, leaf(x == 73), x * S, y * S, s * S, a)
    return tile


def orange():
    tile = make()
    d = Brush(tile)
    for r, c in [(88, '#ff932a'), (78, '#fff1b2'), (71, '#ffbc38')]:
        d.oval(100, 100, r, r, c)
    for i in range(9):
        a = i * math.tau / 9 + 0.1

        def pt(ang, l):
            return (100 + math.cos(ang) * l, 100 + math.sin(ang) * l)

        d.line([pt(a, 4), pt(a, 72)], '#fff1b2', 4)
        if i % 2:
            d.line([pt(a + 0.32, 49), pt(a + 0.32, 59)], '#ffe4a0', 4)
            d.line([pt(a + 0.46, 43), pt(a + 0.46, 52)], '#ffe4a0', 3)
        else:
            d.line([pt(a + 0.34, 16), pt(a + 0.34, 24)], '#fff1b2', 4)
        d.line([pt(a + 0.14, 82), pt(a + 0.22, 82)], '#ffc840', 2)
    d.oval(100, 100, 11, 11, '#fff1b2')
    return tile


def tomato():
    tile = make()
    d = Brush(tile)
    d.path(
        '#f35035',
        (99, 45),
        (148, 24, 193, 63, 182, 121),
        (177, 155, 141, 186, 100, 181),
        (48, 188, 11, 150, 17, 95),
        (21, 51, 60, 29, 99, 45),
    )
    d.path('#db3826', (168, 62), (214, 129, 145, 212, 57, 173), (128, 179, 183, 110, 168, 62))
    d.path('#ff9a72', (35, 99), (37, 76, 46, 65, 60, 61), stroke=8)
    d.oval(34, 114, 4, 5, '#ff9a72')
    d.path(
        '#136339',
        (94, 47),
        (84, 33, 69, 20, 58, 20),
        (63, 34, 68, 46, 79, 49),
        (54, 49, 48, 55, 39, 62),
        (67, 66, 88, 56, 89, 56),
        (78, 67, 80, 80, 81, 87),
        (95, 76, 103, 66, 101, 56),
        (110, 64, 125, 69, 143, 66),
        (134, 51, 116, 49, 111, 48),
        (127, 44, 137, 36, 145, 24),
        (121, 25, 105, 35, 94, 47),
    )
    d.path('#218548', (97, 50), (98, 31, 102, 20, 111, 13), stroke=9)
    return tile


def pear():
    tile = make()
    d = Brush(tile)
    d.path(
        '#f3cf3e',
        (100, 38),
        (127, 37, 124, 68, 145, 90),
        (206, 151, 134, 206, 95, 184),
        (49, 198, 1, 143, 52, 92),
        (79, 63, 66, 38, 100, 38),
    )
    d.path('#e5a72a', (138, 83), (215, 154, 133, 213, 79, 185), (129, 178, 157, 141, 138, 83))
    d.path('#fff296', (53, 135), (52, 119, 67, 110, 78, 94), stroke=8)
    d.path('#6b4825', (99, 46), (95, 37, 100, 20, 112, 10), stroke=6)
    place(tile, leaf(), 70 * S, 25 * S, 56 * S, 65)
    for x, y in [(74, 152), (85, 156), (83, 143), (92, 148), (107, 165)]:
        d.oval(x, y, 2, 2, '#bc8d27')
    return tile


def carrot():
    tile = make()
    d = Brush(tile)
    for x, y, a in [(82, 43, 43), (121, 46, -54), (101, 35, -4)]:
        place(tile, leaf(x == 101), x * S, y * S, 75 * S, a)
    d.path(
        '#ff8a2b',
        (65, 85),
        (61, 57, 136, 55, 135, 85),
        (132, 115, 115, 171, 99, 195),
        (87, 181, 67, 121, 65, 85),
    )
    d.path('#ef611f', (126, 70), (156, 82, 108, 189, 99, 195), (110, 158, 129, 108, 126, 70))
    for pts in [
        [(68, 93), (83, 93)],
        [(115, 109), (129, 108)],
        [(81, 130), (95, 129)],
        [(106, 149), (116, 148)],
    ]:
        d.line(pts, '#d64c1c', 4)
    d.path('#ffcb69', (76, 82), (75, 76, 88, 73, 96, 73), stroke=4)
    return tile


def loaf():
    tile = make()
    d = Brush(tile)
    d.path('#d58b31', (68, 100), (68, -25, 133, -25, 133, 100), (133, 230, 68, 230, 68, 100))
    d.path('#f6ba60', (68, 100), (68, -17, 125, -34, 125, 100), (125, 220, 68, 220, 68, 100))
    for y in [40, 77, 114, 151]:
        d.path(
            '#ac6029',
            (77, y + 11),
            (80, y - 2, 105, y - 17, 117, y - 10),
            (113, y + 3, 91, y + 14, 77, y + 11),
        )
        d.path(
            '#ffe2a0',
            (77, y + 11),
            (88, y + 13, 112, y, 117, y - 10),
            (120, y - 2, 105, y + 23, 77, y + 11),
        )
    return tile


ART = {'leaves': leaves, 'carrot': carrot, 'pear': pear, 'tomato': tomato, 'orange': orange}


def grocery_bag():
    tile = make()
    d = Brush(tile)
    d.oval(100, 181, 83, 8, '#073d30')
    d.path('#ce8b3f', (35, 82), (167, 82), (153, 170), (42, 175))
    for item, x, y, w, a in [
        (loaf, 57, 61, 134, 21),
        (leaf, 123, 52, 97, -20),
        (leaf, 145, 69, 80, -51),
        (carrot, 99, 62, 113, -6),
        (tomato, 80, 82, 66, -4),
        (pear, 141, 86, 73, -18),
    ]:
        place(tile, item(), x * S, y * S, w * S, a)
    d.path('#e1aa5e', (35, 82), (151, 86), (167, 82), (160, 172), (143, 181), (45, 181))
    d.path('#ffdd99', (35, 82), (150, 85), (143, 181), (45, 181))
    d.path('#c28645', (156, 123), (160, 172), (143, 181))
    d.line([(37, 94), (149, 96)], '#edb96c', 2)
    d.path('#ba7c38', (66, 106), (64, 157, 125, 158, 123, 106), stroke=6)
    d.path('#fff6d7', (66, 104), (64, 154, 125, 154, 123, 104), stroke=5)
    for x in (66, 123):
        d.oval(x, 104, 3.4, 3.4, '#87532a')
    return tile
