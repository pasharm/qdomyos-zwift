"""Paints the leaf atlas of Baum A after Weg (d) (docs/nachbau-baum.md): the crown of "Lagen" with a leaf picture of
pinnate leaves as on the trees of Wilderless without effects (design/welt/nachbau/wilderless/w1_1-03_kronenrand.jpg,
w2_1-36_fiederbueschel-nah.jpg). Drawn by this script, no Blender, no generator.

  python tools/nachbau_fieder_d.py <textures>

Writes textures/leaves_d.png and leaves_d_n.png in the layout of leaves_a (2 x 2 cells of 512 x 512, the crown of
"Lagen" picks the cells):
  0, 1  a dense tuft: many pinnate leaves lying over each other, between them dark gaps
  2     a loose spray for the rim of the crown, single pinnate leaves sticking out
  3     a dense tuft seen from below, the leaves radiating from its middle
A card of "Lagen" is about 1.4 m across, so an oval of OVAL pixels is about 0.14 m long: twice the leaves of "Lagen",
clearly smaller than those of Weg C. Each oval is one flat colour, a little lighter or darker than its neighbours,
without veins and without light painted in; the leaves further back are darker, and the gaps inside a tuft are dark,
as deeper in the crown. The edges are hard (the shader cuts at alpha 0.45). The normals tilt each pinnate leaf as a
whole, so the light changes from leaf to leaf, not from oval to oval. Fixed seed: every run paints the same pictures.
"""
import math
import os
import random
import sys

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

CELL = 512
SS = 2
OVAL = 52                        # length of an oval in pixels of a cell
LEAF = (0.43, 0.49, 0.28)        # the base colour of an oval (green, sRGB; as bright as the leaves the shader was set to)
STALK = (0.2, 0.19, 0.1)         # the stalks, as dark as the gaps
GAP = 0.42                       # the gaps inside a tuft: the base colour times this


def rgb(c, k=1.0, a=255):
    return tuple(int(max(0.0, min(1.0, v * k)) * 255) for v in c) + (a,)


def normal_rgb(tx, ty):
    n = np.array([tx, ty, 1.0])
    n = n / np.linalg.norm(n)
    return tuple(int((v * 0.5 + 0.5) * 255) for v in n) + (255,)


def oval(cx, cy, length, width, angle, steps=24):
    ca, sa = math.cos(angle), math.sin(angle)
    pts = []
    for i in range(steps):
        t = 2 * math.pi * i / steps
        # an egg: a little narrower towards the tip (cos t > 0) than at the base
        x = math.cos(t) * length * 0.5
        y = math.sin(t) * width * 0.5 * (1.0 - 0.12 * math.cos(t))
        pts.append((cx + x * ca - y * sa, cy + x * sa + y * ca))
    return pts


def outline(rng, size):
    """A ragged outline over the angle: a sum of a few waves, so the tuft is not a round ball."""
    waves = [(k, rng.uniform(0.05, 0.11), rng.uniform(0, 2 * math.pi)) for k in (2, 3, 5)]

    def radius(a):
        return size * (1.0 + sum(amp * math.sin(k * a + ph) for k, amp, ph in waves))
    return radius


def pinnate(dc, dn, rng, x0, y0, angle, pairs, depth):
    """One pinnate leaf from its base (x0, y0) along angle: a thin, slightly bent stalk, pairs of ovals on both sides
    and one at the tip. depth 0 lies at the back of the tuft (darker), 1 at the front."""
    ll = OVAL * SS * rng.uniform(0.9, 1.1)
    step = ll * 0.52
    length = step * (pairs + 0.4)
    bend = rng.uniform(-0.35, 0.35)
    # a short bare stalk at the base (a third of a step), then the pairs
    pts = []
    for i in range(pairs + 2):
        t = (max(0.0, i - 0.67)) / (pairs + 0.33)
        a = angle + bend * t
        pts.append((x0 + math.cos(a) * length * t, y0 + math.sin(a) * length * t))
    dc.line(pts, fill=rgb(STALK), width=int(2.5 * SS))
    shade = 0.6 + 0.44 * depth
    tilt = (rng.uniform(-0.45, 0.45), rng.uniform(-0.45, 0.45))
    spread = rng.uniform(0.8, 1.1)
    for i in range(1, pairs + 1):
        t = i / (pairs + 1)
        px, py = pts[i]
        a = angle + bend * t
        size = 1.0 - 0.18 * t
        for side in (1, -1):
            la = a + side * spread * rng.uniform(0.9, 1.1)
            le = ll * size * rng.uniform(0.9, 1.08)
            draw_oval(dc, dn, rng, px + math.cos(la) * le * 0.46, py + math.sin(la) * le * 0.46, le, le * rng.uniform(0.44, 0.52),
                      la, shade, tilt)
    px, py = pts[-1]
    a = angle + bend
    le = ll * 0.85
    draw_oval(dc, dn, rng, px + math.cos(a) * le * 0.42, py + math.sin(a) * le * 0.42, le, le * 0.46, a, shade, tilt)
    return length + le


def draw_oval(dc, dn, rng, cx, cy, length, width, angle, shade, tilt):
    k = shade * rng.uniform(0.88, 1.12)
    warm = rng.uniform(-0.05, 0.05)
    col = (LEAF[0] * k * (1 + warm), LEAF[1] * k, LEAF[2] * k * (1 - warm))
    poly = oval(cx, cy, length, width, angle)
    dc.polygon(poly, fill=rgb(col))
    dn.polygon(poly, fill=normal_rgb(tilt[0] + rng.uniform(-0.08, 0.08), tilt[1] + rng.uniform(-0.08, 0.08)))


def canvas():
    size = CELL * SS
    col = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    nrm = Image.new("RGBA", (size, size), (128, 128, 255, 0))
    return col, nrm, ImageDraw.Draw(col), ImageDraw.Draw(nrm), size


def gaps(col, nrm, share):
    """The dark inside of a tuft behind its leaves: the area of the leaves with the gaps closed, shrunk by share of an
    oval from the outline, so the dark shows only between leaves, never as a smooth rim of its own."""
    alpha = (np.asarray(col.getchannel("A")) > 8).astype(np.uint8)
    close = int(OVAL * SS * 0.5) | 1
    shrink = int(OVAL * SS * share) | 1
    inside = cv2.dilate(alpha, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (close, close)))
    inside = cv2.erode(inside, cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (close + shrink, close + shrink)))
    back = Image.new("RGBA", col.size, rgb(LEAF, GAP))
    back.putalpha(Image.fromarray(inside * 255))
    back.alpha_composite(col)
    flat = Image.new("RGBA", nrm.size, (128, 128, 255, 0))
    flat.putalpha(Image.fromarray(inside * 255))
    flat.alpha_composite(nrm)
    return back, flat


def tuft_cell(rng, below=False):
    """A dense tuft: the dark inside, then pinnate leaves from the back to the front, the inner ones every way, the
    outer ones pointing out, so the outline is made of ovals. below: seen from below, all leaves radiate from the
    middle and the inside is a little larger."""
    col, nrm, dc, dn, size = canvas()
    cx, cy = size * 0.5, size * 0.52
    radius = outline(rng, size * 0.4)
    leaves = []
    for k in range(34):
        depth = k / 33
        phi = rng.uniform(0, 2 * math.pi)
        edge = radius(phi)
        if below:
            r = edge * rng.uniform(0.0, 0.35)
            angle = phi + rng.uniform(-0.35, 0.35)
        elif depth > 0.55 and rng.random() < 0.6:
            # the outer leaves: from inside the tuft out to its rim
            r = edge * rng.uniform(0.35, 0.6)
            angle = phi + rng.uniform(-0.5, 0.5)
        else:
            r = edge * math.sqrt(rng.random()) * 0.6
            angle = rng.uniform(0, 2 * math.pi)
        x0, y0 = cx + math.cos(phi) * r, cy + math.sin(phi) * r
        # as many pairs as fit between the base and the rim in the direction of the leaf
        room = max(OVAL * SS, radius(angle) - r * math.cos(angle - phi))
        pairs = max(2, min(6, int(room / (OVAL * SS * 0.52)) - 1))
        leaves.append((x0, y0, angle, pairs, depth))
    for x0, y0, angle, pairs, depth in leaves:
        pinnate(dc, dn, rng, x0, y0, angle, pairs, depth)
    return gaps(col, nrm, 1.0 if below else 1.4)


def rim_cell(rng):
    """A loose spray for the rim: a few pinnate leaves fanning out from a twig at the bottom, a few longer ones sticking
    out, the gaps open."""
    col, nrm, dc, dn, size = canvas()
    x0, y0 = size * 0.5, size * 0.86
    dc.line([(x0, y0 + size * 0.08), (x0, y0)], fill=rgb(STALK), width=int(4 * SS))
    for k in range(13):
        depth = k / 12
        angle = -math.pi / 2 + rng.uniform(-1.25, 1.25)
        r = size * rng.uniform(0.02, 0.22)
        bx, by = x0 + math.cos(angle) * r * 0.6, y0 + math.sin(angle) * r
        dc.line([(x0, y0), (bx, by)], fill=rgb(STALK), width=int(2.5 * SS))
        pinnate(dc, dn, rng, bx, by, angle + rng.uniform(-0.25, 0.25), rng.randint(4, 7), depth)
    return col, nrm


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
    rng = random.Random(41)
    big_c = Image.new("RGBA", (2 * CELL * SS, 2 * CELL * SS), (0, 0, 0, 0))
    big_n = Image.new("RGBA", (2 * CELL * SS, 2 * CELL * SS), (128, 128, 255, 0))
    makers = [tuft_cell, tuft_cell, rim_cell, lambda r: tuft_cell(r, True)]
    for k, make in enumerate(makers):
        c, n = make(rng)
        pos = ((k % 2) * CELL * SS, (k // 2) * CELL * SS)
        big_c.paste(c, pos, c)
        big_n.paste(n, pos, n)
    col = bleed(big_c.resize((2 * CELL, 2 * CELL), Image.LANCZOS), 9)
    col.save(os.path.join(tex, "leaves_d.png"))
    nrm = big_n.resize((2 * CELL, 2 * CELL), Image.LANCZOS)
    flat = Image.new("RGB", nrm.size, (128, 128, 255))
    Image.composite(nrm.convert("RGB"), flat, nrm.getchannel("A").point(lambda v: 255 if v > 8 else 0)).save(
        os.path.join(tex, "leaves_d_n.png"))
    a = np.asarray(col, dtype=np.float32) / 255.0
    seen = a[:, :, 3] > 0.45
    lum = a[:, :, :3] @ np.array([0.2126, 0.7152, 0.0722])
    print("deckend je Zelle:", ["%.0f %%" % ((a[(k // 2) * CELL:(k // 2 + 1) * CELL, (k % 2) * CELL:(k % 2 + 1) * CELL, 3] > 0.45).mean() * 100)
                                for k in range(4)], " Median-Helligkeit %.2f" % np.median(lum[seen]))


if __name__ == "__main__":
    main()
