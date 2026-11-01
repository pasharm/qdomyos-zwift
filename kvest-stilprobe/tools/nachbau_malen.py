"""Paints the leaf masses of Baum A (reconstruction lab, docs/nachbau-baum.md) like brush strokes, without Blender.

  python tools/nachbau_malen.py <textures>

Writes textures/leaves_a.png and leaves_a_n.png (2 x 2 cells of 512 x 512):
  0, 1  a broad mass of leaves seen from the side: wider than high, flat below, bumpy above
  2     a loose spray for the rim of the crown
  3     a mass seen from below, darker
Each mass is a cloud of overlapping ellipses filled with many small dabs, dark ones first and light ones on top. The
light lies in the picture already: the top of a mass is light, its underside dark, a little more light from the right
(the sun of the still). Towards the rim the dabs thin out, so the outline is leafy. The normals bulge each mass like a
dome. The colour is a warm grey; the shader tints it per tree. Fixed seed: every run paints the same pictures.
"""
import math
import os
import random
import sys

import cv2
import numpy as np
from PIL import Image, ImageFilter

CELL = 512
SS = 2  # painted at twice the size, then halved
DARK = 0.45     # brightness of the dabs at the bottom of a mass
LIGHT = 0.88    # and at its top


def cloud(rng, kind):
    """The ellipses of one mass in cell coordinates (-1 .. 1, y up): [cx, cy, rx, ry]."""
    blobs = []
    if kind == "spray":
        # three or four thin, ragged arms from low on the left
        for k in range(rng.randint(3, 4)):
            a = math.radians(30 + 120 * (k + rng.uniform(0.2, 0.8)) / 4)
            for t in (0.25, 0.5, 0.75):
                blobs.append([-0.2 + math.cos(a) * 0.85 * t, -0.6 + math.sin(a) * 1.2 * t, rng.uniform(0.12, 0.18), rng.uniform(0.09, 0.13)])
        return blobs
    count = rng.randint(6, 9)
    for _ in range(count):
        cx = rng.uniform(-0.5, 0.5)
        top = 0.5 - 0.5 * cx * cx
        blobs.append([cx, rng.uniform(-0.3, top * 0.75), rng.uniform(0.3, 0.46), rng.uniform(0.22, 0.34) * (1.2 if kind == "below" else 1.0)])
    return blobs


def inside(blobs, x, y):
    """How far into the cloud a point lies: above 0 inside an ellipse (up to 1 in its middle), below 0 outside."""
    best = -math.inf
    for cx, cy, rx, ry in blobs:
        d = ((x - cx) / rx) ** 2 + ((y - cy) / ry) ** 2
        best = max(best, 1.0 - d)
    return best


def paint_cell(rng, kind):
    size = CELL * SS
    col = np.zeros((size, size, 4), dtype=np.uint8)
    nrm = np.zeros((size, size, 4), dtype=np.uint8)
    blobs = cloud(rng, kind)
    ys = [b[1] for b in blobs]
    lo = min(b[1] - b[3] for b in blobs)
    hi = max(b[1] + b[3] for b in blobs)
    cx0 = sum(b[0] for b in blobs) / len(blobs)
    cy0 = sum(ys) / len(ys)
    dabs = []
    want = 800 if kind == "spray" else 2400
    tries = 0
    while len(dabs) < want and tries < want * 40:
        tries += 1
        x, y = rng.uniform(-0.98, 0.98), rng.uniform(-0.98, 0.98)
        depth = inside(blobs, x, y)
        # inside the cloud full, towards its rim and in a ragged fringe outside it ever thinner
        if depth < -0.5:
            continue
        keep = 1.0 if depth > 0.15 else (0.55 + depth * 3.0 if depth > 0.0 else 0.5 * (1.0 + depth / 0.5))
        if rng.random() > keep:
            continue
        h = min(1.0, max(0.0, (y - lo) / max(hi - lo, 1e-3)))
        shade = DARK + (LIGHT - DARK) * (0.08 + 0.92 * h ** 1.6)
        shade += 0.12 * (x - cx0) + rng.uniform(-0.09, 0.09)
        if kind == "below":
            shade *= 0.75
        # a few dark gaps inside the lower half: the inside of the mass shows through
        if depth > 0.35 and h < 0.55 and rng.random() < 0.08:
            shade = DARK * 0.55
        dabs.append((shade, x, y, depth))
    # dark dabs first, light ones on top
    dabs.sort()
    for shade, x, y, depth in dabs:
        px = int((x * 0.5 + 0.5) * size)
        py = int((0.5 - y * 0.5) * size)
        length = rng.uniform(26, 44) * (0.8 if kind == "spray" else 1.0)
        width = length * rng.uniform(0.45, 0.65)
        ang = rng.uniform(-35, 35) + (rng.choice([0, 180]))
        warm = rng.uniform(-0.04, 0.04)
        s = max(0.0, min(1.0, shade))
        c = (int(255 * min(1.0, s * (1 + warm))), int(255 * s), int(255 * max(0.0, s * (1 - warm * 1.5))), 255)
        # the normal of the dab: away from the middle of the mass, a little up, like a dome
        nx = (x - cx0) * 1.1 + rng.uniform(-0.25, 0.25)
        ny = (y - cy0) * 1.1 + 0.25 + rng.uniform(-0.25, 0.25)
        nz = 1.0
        ln = math.sqrt(nx * nx + ny * ny + nz * nz)
        n = (int((nx / ln * 0.5 + 0.5) * 255), int((ny / ln * 0.5 + 0.5) * 255), int((nz / ln * 0.5 + 0.5) * 255), 255)
        axes = (int(length / 2), int(width / 2))
        cv2.ellipse(col, (px, py), axes, ang, 0, 360, c, -1, cv2.LINE_AA)
        cv2.ellipse(nrm, (px, py), axes, ang, 0, 360, n, -1, cv2.LINE_AA)
    return col, nrm


def bleed(img, radius=9):
    """Gives transparent pixels the colour of nearby painted pixels, so mipmaps keep the colour (as make_textures)."""
    rgb = img.convert("RGB").filter(ImageFilter.MaxFilter(radius))
    alpha = img.getchannel("A")
    out = Image.composite(img.convert("RGB"), rgb, alpha.point(lambda v: 255 if v > 8 else 0))
    out.putalpha(alpha)
    return out


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)
    tex = sys.argv[1]
    rng = random.Random(11)
    big_c = Image.new("RGBA", (2 * CELL * SS, 2 * CELL * SS), (0, 0, 0, 0))
    big_n = Image.new("RGBA", (2 * CELL * SS, 2 * CELL * SS), (128, 128, 255, 0))
    for k, kind in enumerate(["side", "side", "spray", "below"]):
        c, n = paint_cell(rng, kind)
        pos = ((k % 2) * CELL * SS, (k // 2) * CELL * SS)
        ci = Image.fromarray(c)
        ni = Image.fromarray(n)
        big_c.paste(ci, pos, ci)
        big_n.paste(ni, pos, ni)
    col = bleed(big_c.resize((2 * CELL, 2 * CELL), Image.LANCZOS), 9)
    col.save(os.path.join(tex, "leaves_a.png"))
    nrm = big_n.resize((2 * CELL, 2 * CELL), Image.LANCZOS)
    flat = Image.new("RGB", nrm.size, (128, 128, 255))
    nrm = Image.composite(nrm.convert("RGB"), flat, nrm.getchannel("A").point(lambda v: 255 if v > 8 else 0))
    nrm.save(os.path.join(tex, "leaves_a_n.png"))
    a = np.asarray(col)[:, :, 3] / 255.0
    print("deckend je Zelle:", ["%.0f %%" % ((a[(k // 2) * CELL:(k // 2 + 1) * CELL, (k % 2) * CELL:(k % 2 + 1) * CELL] > 0.45).mean() * 100) for k in range(4)])


if __name__ == "__main__":
    main()
