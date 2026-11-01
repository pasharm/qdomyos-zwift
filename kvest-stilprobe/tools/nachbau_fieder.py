"""Paints the leaf atlas of Baum A after Weg C (docs/nachbau-baum.md, docs/entscheidungen-look.md): pinnate leaves of
small ovals on thin stalks, built like the trees of Wilderless without effects, but drawn by this script.

  python tools/nachbau_fieder.py <textures>

Writes textures/leaves_c.png and leaves_c_n.png (2 x 2 cells of 512 x 512):
  0, 1  a twig with five to seven pinnate leaves along it (the big cards, about 1.2 to 1.5 m, that close the crown)
  2, 3  a single pinnate leaf of 5 to 13 ovals (the small cards, about 0.5 to 0.7 m, at the rim and in gaps)
Each oval is one flat colour, a little lighter or darker than its neighbours, without veins and without light painted
in (the shader lights it). The colour is a middle green; the shader keeps only a share of it and takes the colours from
its three steps. The edges are hard (the shader cuts at alpha 0.45). The normals tilt each oval a little,
so the ovals of one leaf catch the light slightly differently. Fixed seed: every run paints the same pictures.
"""
import math
import os
import random
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

CELL = 512
SS = 2
LEAF = (0.42, 0.48, 0.28)        # the base colour of an oval (green, sRGB; as bright as the leaves the shader was set to)
STALK = (0.22, 0.17, 0.12)       # stalks and twigs


def rgb(c, k=1.0, a=255):
    return tuple(int(max(0.0, min(1.0, v * k)) * 255) for v in c) + (a,)


def normal_rgb(tx, ty):
    n = np.array([tx, ty, 1.0])
    n = n / np.linalg.norm(n)
    return tuple(int((v * 0.5 + 0.5) * 255) for v in n) + (255,)


def oval(cx, cy, length, width, angle, steps=28):
    ca, sa = math.cos(angle), math.sin(angle)
    pts = []
    for i in range(steps):
        t = 2 * math.pi * i / steps
        # an egg: a little narrower towards the tip (cos t > 0) than at the base
        x = math.cos(t) * length * 0.5
        y = math.sin(t) * width * 0.5 * (1.0 - 0.12 * math.cos(t))
        pts.append((cx + x * ca - y * sa, cy + x * sa + y * ca))
    return pts


def pinnate(dc, dn, rng, x0, y0, angle, length, pairs, scale=1.0):
    """One pinnate leaf from its base (x0, y0) along angle: a slightly bent stalk, pairs of ovals on both sides and one
    at the tip, the ovals smaller towards the tip."""
    bend = rng.uniform(-0.25, 0.25)
    pts = []
    for i in range(pairs + 2):
        t = i / (pairs + 1)
        a = angle + bend * t
        pts.append((x0 + math.cos(a) * length * t, y0 + math.sin(a) * length * t))
    dc.line(pts, fill=rgb(STALK), width=max(2, int(4 * scale * SS)))
    leaf_len = length / (pairs + 1) * 2.5
    for i in range(1, pairs + 1):
        t = i / (pairs + 1)
        px, py = pts[i]
        a = angle + bend * t
        size = 1.0 - 0.35 * t
        for side in (1, -1):
            la = a + side * rng.uniform(0.75, 1.15)
            ll = leaf_len * size * rng.uniform(0.85, 1.1)
            cx, cy = px + math.cos(la) * ll * 0.48, py + math.sin(la) * ll * 0.48
            draw_oval(dc, dn, rng, cx, cy, ll, ll * rng.uniform(0.52, 0.62), la)
    px, py = pts[-1]
    a = angle + bend
    ll = leaf_len * 0.75
    draw_oval(dc, dn, rng, px + math.cos(a) * ll * 0.45, py + math.sin(a) * ll * 0.45, ll, ll * 0.48, a)


def draw_oval(dc, dn, rng, cx, cy, length, width, angle):
    k = rng.uniform(0.84, 1.14)
    warm = rng.uniform(-0.05, 0.05)
    col = (LEAF[0] * k * (1 + warm), LEAF[1] * k, LEAF[2] * k * (1 - warm))
    poly = oval(cx, cy, length, width, angle)
    dc.polygon(poly, fill=rgb(col))
    dn.polygon(poly, fill=normal_rgb(rng.uniform(-0.35, 0.35), rng.uniform(-0.35, 0.35)))


def canvas():
    """A canvas twice the size of a cell, so nothing is cut off; fit() brings the drawing into the cell."""
    size = 2 * CELL * SS
    col = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    nrm = Image.new("RGBA", (size, size), (128, 128, 255, 0))
    return col, nrm, ImageDraw.Draw(col), ImageDraw.Draw(nrm), size


def fit(col, nrm, margin=0.03):
    """Cuts the drawing to its outline and scales it into a cell with a small margin, keeping its proportions."""
    box = col.getchannel("A").getbbox()
    col, nrm = col.crop(box), nrm.crop(box)
    inner = CELL * SS * (1.0 - 2.0 * margin)
    k = inner / max(col.width, col.height)
    w, h = max(1, round(col.width * k)), max(1, round(col.height * k))
    out_c = Image.new("RGBA", (CELL * SS, CELL * SS), (0, 0, 0, 0))
    out_n = Image.new("RGBA", (CELL * SS, CELL * SS), (128, 128, 255, 0))
    pos = ((CELL * SS - w) // 2, (CELL * SS - h) // 2)
    c, n = col.resize((w, h), Image.LANCZOS), nrm.resize((w, h), Image.LANCZOS)
    out_c.paste(c, pos, c)
    out_n.paste(n, pos, n)
    return out_c, out_n


def twig_cell(rng):
    """A twig with five to seven pinnate leaves along it, alternating left and right as on a branchlet of ash, the
    lower ones longer, and one at its tip."""
    col, nrm, dc, dn, size = canvas()
    angle = -math.pi / 2 + rng.uniform(-0.2, 0.2)
    twig_len = size * 0.42
    x0, y0 = size * 0.5, size * 0.78
    bend = rng.uniform(-0.2, 0.2)
    twig = []
    for i in range(7):
        t = i / 6
        a = angle + bend * t
        twig.append((x0 + math.cos(a) * twig_len * t, y0 + math.sin(a) * twig_len * t))
    dc.line(twig, fill=rgb(STALK), width=int(8 * SS))
    count = rng.randint(5, 7)
    leaves = []
    for k in range(count):
        t = 0.25 + 0.75 * k / count
        side = 1 if k % 2 == 0 else -1
        a = angle + bend * t + side * rng.uniform(0.6, 1.1)
        bx, by = twig[min(6, round(t * 6))]
        length = size * rng.uniform(0.24, 0.3) * (1.15 - 0.4 * t)
        leaves.append((bx, by, a, length, rng.randint(4, 6)))
    bx, by = twig[-1]
    leaves.append((bx, by, angle + bend + rng.uniform(-0.15, 0.15), size * rng.uniform(0.2, 0.24), rng.randint(3, 5)))
    # the lower leaves first, so the upper ones lie over them
    for bx, by, a, length, pairs in leaves:
        pinnate(dc, dn, rng, bx, by, a, length, pairs, 1.3)
    return fit(col, nrm)


def single_cell(rng, pairs):
    """One pinnate leaf of 2 * pairs + 1 ovals."""
    col, nrm, dc, dn, size = canvas()
    angle = -math.pi / 2 + rng.uniform(-0.3, 0.3)
    length = size * 0.4
    pinnate(dc, dn, rng, size * 0.5, size * 0.7, angle, length, pairs, 1.6)
    return fit(col, nrm, 0.05)


def bleed(img, radius=9):
    """Gives transparent pixels the colour of nearby painted pixels, so mipmaps keep the colour (as make_textures)."""
    rgb_img = img.convert("RGB").filter(ImageFilter.MaxFilter(radius))
    alpha = img.getchannel("A")
    out = Image.composite(img.convert("RGB"), rgb_img, alpha.point(lambda v: 255 if v > 8 else 0))
    out.putalpha(alpha)
    return out


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)
    tex = sys.argv[1]
    rng = random.Random(23)
    big_c = Image.new("RGBA", (2 * CELL * SS, 2 * CELL * SS), (0, 0, 0, 0))
    big_n = Image.new("RGBA", (2 * CELL * SS, 2 * CELL * SS), (128, 128, 255, 0))
    # two twigs, a short leaf (5 to 7 ovals) and a long one (9 to 13 ovals)
    makers = [twig_cell, twig_cell, lambda r: single_cell(r, r.randint(2, 3)), lambda r: single_cell(r, r.randint(4, 6))]
    for k, make in enumerate(makers):
        c, n = make(rng)
        pos = ((k % 2) * CELL * SS, (k // 2) * CELL * SS)
        big_c.paste(c, pos, c)
        big_n.paste(n, pos, n)
    col = bleed(big_c.resize((2 * CELL, 2 * CELL), Image.LANCZOS), 9)
    col.save(os.path.join(tex, "leaves_c.png"))
    nrm = big_n.resize((2 * CELL, 2 * CELL), Image.LANCZOS)
    flat = Image.new("RGB", nrm.size, (128, 128, 255))
    Image.composite(nrm.convert("RGB"), flat, nrm.getchannel("A").point(lambda v: 255 if v > 8 else 0)).save(
        os.path.join(tex, "leaves_c_n.png"))
    a = np.asarray(col)[:, :, 3] / 255.0
    print("deckend je Zelle:", ["%.0f %%" % ((a[(k // 2) * CELL:(k // 2 + 1) * CELL, (k % 2) * CELL:(k % 2 + 1) * CELL] > 0.45).mean() * 100)
                                for k in range(4)])


if __name__ == "__main__":
    main()
