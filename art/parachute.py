#!/usr/bin/env python3
"""Glenda falling with a parachute: the bunny in her helmet is Renée French's own
drawing (https://9p.io/plan9/glenda.html), only turned a little; the parachute and
its pack are drawn here, with a pen too.
    parachute.py spaceglenda300.jpg OUT.png        needs Pillow and numpy"""
import sys
import numpy as np
from PIL import Image, ImageDraw, ImageChops, ImageFilter, ImageOps

rng = np.random.default_rng(9)
W, H, S = 1700, 2560, 2  # drawn at twice the size
src = Image.open(sys.argv[1]).convert("L")

# her silhouette: what the white outside doesn't reach, with the gaps of the fur closed
f = src.point(lambda v: 255 if v > 150 else 0).filter(ImageFilter.MinFilter(17))
f = ImageOps.expand(f, 20, 255)
ImageDraw.floodfill(f, (0, 0), 128)
out = np.array(f)[20:-20, 20:-20] == 128
mask = Image.fromarray(np.where(out, 0, 255).astype("uint8"))
mask = mask.filter(ImageFilter.MinFilter(41)).filter(ImageFilter.MaxFilter(41))  # specks of the scan
mask = mask.filter(ImageFilter.MinFilter(9))
src = src.point(lambda v: 255 if v > 235 else v)

# the pack on her back, and its straps; in the places of the drawing
Z = 1910 / 1792
pack, pmask = Image.new("L", src.size, 255), Image.new("L", src.size, 0)


def curve(*p):
    """The Bézier curve with these points."""
    t = np.linspace(0, 1, 120)[:, None]
    p = [np.array(a, "float64")[None] * Z for a in p]
    while len(p) > 1:
        p = [a * (1 - t) + b * t for a, b in zip(p, p[1:])]
    return p[0]


def pen(img, p, wide, v=14):
    d = ImageDraw.Draw(img)
    wide = wide * (1 + np.interp(np.arange(len(p)), np.linspace(0, len(p), 9), rng.normal(0, .12, 9)))
    for (a, b), (a2, b2), c in zip(p, p[1:], wide):
        d.line((a, b, a2, b2), fill=v, width=max(1, round(c)))
        d.ellipse((a - c / 2, b - c / 2, a + c / 2, b + c / 2), fill=v)


def ticks(img, p, way, lo, hi, step=1):
    """Short strokes from a line inwards."""
    for a in p[2:-2:step]:
        l = rng.uniform(lo, hi)
        w_ = np.array(way) + rng.normal(0, .08, 2)
        pen(img, np.linspace(a, a + w_ * l, 5), np.linspace(1, .5, 5) * 0 + 3.2)


top = curve((330, 1392), (420, 1350), (560, 1352), (640, 1372))
left = curve((330, 1392), (262, 1440), (262, 1590), (318, 1668))
bottom = curve((318, 1668), (400, 1722), (560, 1716), (650, 1690))
body = np.concatenate([left[::-1], top, bottom[::-1]])
for img, v in ((pack, 255), (pmask, 255)):
    ImageDraw.Draw(img).polygon([tuple(a) for a in body], fill=v)
pmask = pmask.filter(ImageFilter.MaxFilter(13))
flap = curve((292, 1470), (400, 1512), (540, 1512), (640, 1492))
ticks(pack, left, (1, .12), 26, 74)
ticks(pack, bottom, (.05, -1), 14, 52)
ticks(pack, flap, (-.03, 1), 10, 40)
for l in (top, left, bottom):
    pen(pack, l, 9)
pen(pack, flap, 7)
pin = np.array((420, 1540)) * Z  # the flap's button
ImageDraw.Draw(pack).ellipse((*(pin - 17), *(pin + 17)), fill=255, outline=14, width=6)
src = Image.composite(src, pack, mask)
mask = ImageChops.lighter(mask, pmask)


def strap(upper, lower, seam):
    d = ImageDraw.Draw(src)
    d.polygon([tuple(a) for a in np.concatenate([upper, lower[::-1]])], fill=255)
    for k in range(3, len(upper) - 3):  # woven: a stroke across, broken in the middle
        a, b = upper[k], lower[k]
        x_ = rng.uniform(.2, .36)
        pen(src, np.linspace(a, a + (b - a) * x_, 4), np.full(4, 2.8))
        if k % 2:
            pen(src, np.linspace(b, b + (a - b) * rng.uniform(.12, .3), 4), np.full(4, 2.8))
    pen(src, upper, 7)
    pen(src, lower, 7)


# one from under the collar to the pack's foot, one round her belly, with a buckle
strap(curve((760, 1432), (742, 1540), (668, 1610), (575, 1640)), curve((838, 1444), (822, 1590), (716, 1672), (592, 1702)), 0)
strap(curve((566, 1600), (780, 1690), (1130, 1712), (1365, 1590)), curve((590, 1662), (790, 1752), (1130, 1772), (1342, 1652)), 0)
q = [np.array(a) * Z for a in ((945, 1652), (1062, 1656), (1060, 1758), (941, 1752))]
d = ImageDraw.Draw(src)
d.polygon([tuple(a) for a in q], fill=255)
for a, b in zip(q, q[1:] + q[:1]):
    pen(src, np.linspace(a, b, 30), 9)
m = sum(q) / 4
inner = [m + (a - m) * .56 for a in q]
for a, b in zip(inner, inner[1:] + inner[:1]):
    pen(src, np.linspace(a, b, 30), 5)
ticks(src, np.linspace(q[1], q[2], 26), (-1, 0), 8, 20)
# where the lines are tied on
tied = [np.array((372, 1385)) * Z, np.array((520, 1375)) * Z]

box = mask.getbbox()
k = 1180 * S / (box[3] - box[1])
size = (round((box[2] - box[0]) * k), round((box[3] - box[1]) * k))
bunny = Image.merge("LA", (src.crop(box), mask.crop(box))).resize(size, Image.LANCZOS).rotate(7, Image.BICUBIC, expand=True)
bx, by = round(W * S * .52 - bunny.width / 2), H * S - bunny.height - 40 * S

w, h = W * S, H * S
cx, cy, rx, ry, dip, N = w * .5, 800 * S, 770 * S, 720 * S, 120 * S, 7


def at(theta, phi):  # a place on the canopy: round it, and down from the top
    return cx + rx * np.sin(theta) * np.sin(phi), cy - ry * np.cos(phi) + dip * np.cos(theta) * np.sin(phi) ** 3


edge = np.linspace(-np.pi / 2, np.pi / 2, N + 1)
poly, seams = [], []
for t in edge:
    seams.append([at(t, p) for p in np.linspace(0, np.pi / 2, 160)])
hems = []
for a, b in zip(edge, edge[1:]):
    (x0, y0), (x1, y1) = at(a, np.pi / 2), at(b, np.pi / 2)
    u = np.linspace(0, 1, 60)
    hems.append(list(zip(x0 + (x1 - x0) * u, y0 + (y1 - y0) * u - 4 * u * (1 - u) * (x1 - x0) * .2)))
rim = [p for l in hems for p in l]
shape = Image.new("L", (w, h), 0)
ImageDraw.Draw(shape).polygon(seams[0] + rim + seams[-1][::-1], fill=255)

page, alpha = Image.new("L", (w, h), 255), Image.new("L", (w, h), 0)


def stroke(points, width, halo=0):
    """As by hand: it wavers and swells a little. halo: white around it, for dark pages."""
    p = np.array(points, "float64")
    s = np.concatenate([[0], np.cumsum(np.hypot(*np.diff(p, axis=0).T))])
    n = max(2, int(s[-1] / 2))
    q = np.stack([np.interp(np.linspace(0, s[-1], n), s, p[:, j]) for j in (0, 1)], 1)
    slow = lambda a: np.interp(np.arange(n), np.linspace(0, n, n // 45 + 3), rng.normal(0, a, n // 45 + 3))
    q += np.stack([slow(1.1 * S / 2), slow(1.1 * S / 2)], 1)
    r = width / 2 * (1 + slow(.13))
    for img, extra, v in ((alpha, halo, 255), (page, halo, 255), (page, 0, 12)):
        if v == 255 and not halo and img is page:
            continue
        d = ImageDraw.Draw(img)
        for (a, b), c in zip(q, r):
            c += extra
            d.ellipse((a - c, b - c, a + c, b + c), fill=v)


# the lines go behind her, to the pack
a = np.radians(7)
hold = []
for t in tied:
    v = (t - np.array(box[:2])) * k - np.array(size) / 2
    hold.append((bx + bunny.width / 2 + v[0] * np.cos(a) + v[1] * np.sin(a), by + bunny.height / 2 - v[0] * np.sin(a) + v[1] * np.cos(a)))
for i, t in enumerate(edge):
    stroke([at(t, np.pi / 2), hold[i > N / 2]], 4.4 * S, 5 * S)
page.paste(255, (0, 0), shape)
alpha.paste(255, (0, 0), shape)
ink = ImageDraw.Draw(page)


def hatch(i, phi, frm, to, width):
    """A stroke of the pen across panel i, round the canopy: it thins to its end."""
    n = 14
    for m in range(n):
        g = frm + (to - frm) * m / (n - 1)
        a, b = at(edge[i] + (edge[i + 1] - edge[i]) * g, phi + .012 * m / n)
        c = width / 2 * (1 - .8 * (m / (n - 1)) ** 2)
        if m:
            ink.line((la, lb, a, b), fill=12, width=max(1, round(2 * c)))
        la, lb = a, b


for i in range(N):
    right = max(0, i - N / 2 + .5) / N
    for side in (0, 1):
        if i % 2:  # the dark panels: close strokes, light along the middle
            for phi in np.arange(.05, np.pi / 2 - .01, .0052):
                l = rng.normal(.40, .055)
                hatch(i, phi, side, abs(side - l), rng.uniform(3.2, 5.2) * S / 1.6)
        else:
            for phi in np.arange(.10, np.pi / 2 - .01, .0125):
                l = max(.03, rng.normal(.13 + .22 * right + .12 * (phi < .4), .04))
                hatch(i, phi + rng.normal(0, .002), side, abs(side - l), rng.uniform(2.4, 3.8) * S / 1.6)
for l in seams[1:-1]:
    stroke(l, 5 * S)
stroke(seams[0][::-1] + seams[-1], 9 * S)
for l in hems:
    stroke(l, 8 * S)
b, a = bunny.split()
page.paste(b, (bx, by), a)
alpha.paste(255, (bx, by), a)
img = Image.merge("LA", (page, alpha)).resize((W, H), Image.LANCZOS)
img.crop(img.getchannel("A").getbbox()).save(sys.argv[2], optimize=True)
