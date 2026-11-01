"""Paints the leaf atlas of Baum A after Weg B (docs/entscheidungen-look.md): loose tufts of simple leaves, built like the
leaf picture of the oak in "Toon Fantasy Nature" but drawn by this script (no generator, nothing taken from the pack).

  python tools/nachbau_blatt_b.py <textures>

Writes textures/leaves_b.png and leaves_b_n.png (2 x 2 cells of 512 x 512, four variants of the same tuft). A tuft is
about 20 small leaves, each a rounded square with slightly bulging sides, a little longer than wide, with one or two
round notches bitten out of its edge, spread over the cell with gaps between them, as dense as the
oak's (about 38 %). Each leaf is one green, a little lighter or darker than the next, and the whole tuft runs softly
from lighter at the top to darker at the bottom; no veins, no light painted in otherwise (the shader lights it). The
green is a true green (hue about 100 degrees), so the shader can keep more of it without the leaves turning yellow. Hard
edges, the shader cuts at alpha_cut. The normal map is flat: the light comes from the cards, not from single leaves.
Fixed seed: every run paints the same pictures.
"""
import math
import os
import random
import sys

import cv2
import numpy as np
from PIL import Image, ImageDraw

CELL = 512
SS = 2
LEAF = (0.36, 0.53, 0.29)        # the base green (sRGB, hue about 100 degrees, about as bright as before)
LEAVES = 20                      # leaves in a tuft
LENGTH = 92                      # length of a leaf in pixels of a cell (a card of 1.4 m: about 0.25 m)


def leaf_layer(length, rng, colour):
    """One leaf on a layer of its own: a rounded square with slightly bulging sides (a superellipse), a little longer
    than wide and a little irregular, with one or two round notches bitten out of its edge."""
    size = int(length * 1.5)
    layer = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    c = size / 2
    width = rng.uniform(0.78, 0.95)
    power = rng.uniform(2.6, 3.4)
    wobble = [rng.uniform(0.93, 1.05) for _ in range(4)]
    pts = []
    steps = 40
    for i in range(steps):
        t = 2 * math.pi * i / steps
        ct, st = math.cos(t), math.sin(t)
        x = math.copysign(abs(ct) ** (2 / power), ct) * length * 0.5
        y = math.copysign(abs(st) ** (2 / power), st) * length * 0.5 * width
        w = wobble[int((t + math.pi / 4) / (math.pi / 2)) % 4]
        pts.append((c + x * w, c + y * w))
    d.polygon(pts, fill=colour)
    for _ in range(rng.randint(1, 2)):
        t = rng.uniform(0, 2 * math.pi)
        rr = length * rng.uniform(0.13, 0.19)
        ct, st = math.cos(t), math.sin(t)
        x = c + math.copysign(abs(ct) ** (2 / power), ct) * length * 0.5
        y = c + math.copysign(abs(st) ** (2 / power), st) * length * 0.5 * width
        d.ellipse([x - rr, y - rr, x + rr, y + rr], fill=(0, 0, 0, 0))
    return layer


def tuft(rng):
    size = CELL * SS
    col = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    cx, cy = size * 0.5, size * 0.5
    placed = []
    tries = 0
    while len(placed) < LEAVES and tries < 6000:
        tries += 1
        a = rng.uniform(0, 2 * math.pi)
        r = size * 0.4 * math.sqrt(rng.random())
        x, y = cx + math.cos(a) * r, cy + math.sin(a) * r
        if any(math.hypot(x - px, y - py) < LENGTH * SS * 0.7 for px, py in placed):
            continue
        placed.append((x, y))
    for x, y in placed:
        length = LENGTH * SS * rng.uniform(0.85, 1.15)
        # a soft fall from lighter at the top of the tuft to darker at the bottom
        fall = 1.06 - 0.12 * (y / size)
        k = fall * rng.uniform(0.92, 1.08)
        warm = rng.uniform(-0.04, 0.04)
        c = (LEAF[0] * k * (1 + warm), LEAF[1] * k, LEAF[2] * k * (1 - warm))
        layer = leaf_layer(length, rng, tuple(int(min(1.0, v) * 255) for v in c) + (255,))
        layer = layer.rotate(math.degrees(-(math.atan2(y - cy, x - cx) + rng.uniform(-0.7, 0.7))), resample=Image.BICUBIC)
        col.alpha_composite(layer, (int(x - layer.width / 2), int(y - layer.height / 2)))
    return col


def bleed(img):
    """Gives every transparent pixel the colour of the nearest leaf, so the small mipmaps keep the green at the edges of
    the leaves; with black there, the crowns in the distance get a dark net of fine lines."""
    a = np.asarray(img, dtype=np.uint8)
    leaf = a[:, :, 3] > 8
    _, labels = cv2.distanceTransformWithLabels((~leaf).astype(np.uint8), cv2.DIST_L2, 5, labelType=cv2.DIST_LABEL_PIXEL)
    colours = a[:, :, :3][leaf]
    out = a.copy()
    out[:, :, :3] = colours[labels - 1]
    return Image.fromarray(out)


def main():
    if len(sys.argv) < 2:
        print(__doc__)
        sys.exit(1)
    tex = sys.argv[1]
    rng = random.Random(61)
    big = Image.new("RGBA", (2 * CELL * SS, 2 * CELL * SS), (0, 0, 0, 0))
    for k in range(4):
        c = tuft(rng)
        big.paste(c, ((k % 2) * CELL * SS, (k // 2) * CELL * SS), c)
    col = bleed(big.resize((2 * CELL, 2 * CELL), Image.LANCZOS))
    col.save(os.path.join(tex, "leaves_b.png"))
    Image.new("RGB", col.size, (128, 128, 255)).save(os.path.join(tex, "leaves_b_n.png"))
    a = np.asarray(col, dtype=np.float32) / 255.0
    seen = a[:, :, 3] > 0.45
    lum = a[:, :, :3] @ np.array([0.2126, 0.7152, 0.0722])
    print("deckend je Zelle:", ["%.0f %%" % ((a[(k // 2) * CELL:(k // 2 + 1) * CELL, (k % 2) * CELL:(k % 2 + 1) * CELL, 3] > 0.45).mean() * 100)
                                for k in range(4)], " Median-Helligkeit %.2f" % np.median(lum[seen]))


if __name__ == "__main__":
    main()
