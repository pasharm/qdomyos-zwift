"""Turns the painted leaf masses from Recraft (design/welt/nachbau/recraft, see recraft-auftrag.md and quellen.md there)
into the leaf atlas of Baum A in the reconstruction lab (docs/nachbau-baum.md).

  python tools/nachbau_recraft.py <recraft folder> <textures>

Writes textures/leaves_a.png and leaves_a_n.png (2 x 2 cells of 512 x 512): 0 masse_a, 1 masse_b, 2 rand, 3 unten.
For each picture:
  - the white seam left by taking out the white background goes: the colour at the soft rim is freed from the white,
    and the faintest rim is cut away;
  - the mass is cut to its outline and fills its cell (a small margin stays, so mipmaps do not bleed into the next cell);
  - the colours are mapped onto the palette of the still (dark olive, gold, warm yellow) by brightness, keeping a little
    of the picture's own colour, so the four pictures fit together;
  - the normals come from the outline (each mass bulges like a dome) and a little from the brightness (the leaves).
The shader multiplies the colour with the tint of each tree; for these pictures the tint is nearly white.
"""
import os
import sys

import cv2
import numpy as np
from PIL import Image, ImageFilter

CELL = 512
MARGIN = 0.03
FILES = ["masse_a.png", "masse_b.png", "rand.png", "unten.png"]
# the palette by brightness (sRGB): from the measurements of the still (shadow #222310, light #847A31, highlights #A8A056)
PALETTE = [(0.0, (0x12, 0x13, 0x08)), (0.25, (0x26, 0x28, 0x10)), (0.5, (0x55, 0x55, 0x1C)), (0.75, (0x80, 0x78, 0x2C)),
           (1.0, (0xB0, 0xA4, 0x46))]
OWN_COLOUR = 0.25
RIM_CUT = 0.15
# pictures that come out pale and hazy get their brightness stretched before the palette (rand.png)
STRETCH = {"rand.png": (2.0, 99.5)}


def free_from_white(rgb, alpha):
    """The soft rim was mixed with the white background: take the white out again."""
    a = alpha[..., None]
    clean = (rgb - (1.0 - a)) / np.maximum(a, 1e-3)
    rgb = np.where(a > 0.02, np.clip(clean, 0.0, 1.0), rgb)
    alpha = np.clip((alpha - RIM_CUT) / (1.0 - RIM_CUT), 0.0, 1.0)
    return rgb, alpha


def fit(rgba):
    """Cuts the mass to its outline and scales it into a cell, keeping its proportions."""
    ys, xs = np.nonzero(rgba[:, :, 3] > 0.05)
    crop = rgba[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
    h, w = crop.shape[:2]
    inner = CELL * (1.0 - 2.0 * MARGIN)
    s = inner / max(h, w)
    nh, nw = max(1, round(h * s)), max(1, round(w * s))
    small = cv2.resize(crop, (nw, nh), interpolation=cv2.INTER_AREA)
    cell = np.zeros((CELL, CELL, 4), dtype=np.float32)
    y0, x0 = (CELL - nh) // 2, (CELL - nw) // 2
    cell[y0:y0 + nh, x0:x0 + nw] = small
    return cell


def palette(lum):
    stops = np.array([p[0] for p in PALETTE])
    cols = np.array([p[1] for p in PALETTE], dtype=np.float32) / 255.0
    out = np.zeros(lum.shape + (3,), dtype=np.float32)
    for c in range(3):
        out[..., c] = np.interp(lum, stops, cols[:, c])
    return out


def grade(rgb):
    lum = rgb @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    mapped = palette(np.clip(lum, 0.0, 1.0))
    # keep a little of the picture's own colour, at the brightness of the palette
    own = rgb - lum[..., None] + (mapped @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32))[..., None]
    return np.clip(mapped * (1.0 - OWN_COLOUR) + own * OWN_COLOUR, 0.0, 1.0)


def normals(rgb, alpha):
    """A dome from the outline and fine relief from the brightness, as a height; its slopes give the normal (x right,
    y up, z towards the viewer)."""
    inside = (alpha > 0.5).astype(np.uint8)
    dist = cv2.distanceTransform(inside, cv2.DIST_L2, 5)
    dome = np.sqrt(np.clip(dist / max(dist.max(), 1.0), 0.0, 1.0))
    lum = cv2.GaussianBlur(rgb @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32), (0, 0), 1.5)
    height = cv2.GaussianBlur(dome * 40.0, (0, 0), 6.0) + lum * 6.0
    gx = cv2.Sobel(height, cv2.CV_32F, 1, 0, ksize=3)
    gy = cv2.Sobel(height, cv2.CV_32F, 0, 1, ksize=3)
    n = np.dstack([-gx, gy, np.full_like(gx, 8.0)])
    n /= np.linalg.norm(n, axis=2, keepdims=True)
    return n * 0.5 + 0.5


def bleed(rgb, alpha, radius=9):
    """Gives transparent pixels the colour of nearby painted pixels, so mipmaps keep the colour (as make_textures)."""
    img = Image.fromarray((rgb * 255).astype(np.uint8))
    grown = np.asarray(img.filter(ImageFilter.MaxFilter(radius)), dtype=np.float32) / 255.0
    return np.where((alpha > 0.03)[..., None], rgb, grown)


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        sys.exit(1)
    src, tex = sys.argv[1], sys.argv[2]
    atlas = np.zeros((2 * CELL, 2 * CELL, 4), dtype=np.float32)
    nrm = np.zeros((2 * CELL, 2 * CELL, 3), dtype=np.float32)
    nrm[:] = (0.5, 0.5, 1.0)
    for k, name in enumerate(FILES):
        img = np.asarray(Image.open(os.path.join(src, name)).convert("RGBA"), dtype=np.float32) / 255.0
        rgb, alpha = free_from_white(img[:, :, :3], img[:, :, 3])
        cell = fit(np.dstack([rgb, alpha]))
        rgb, alpha = cell[:, :, :3], cell[:, :, 3]
        if name in STRETCH:
            lum = rgb @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
            lo, hi = np.percentile(lum[alpha > 0.5], STRETCH[name])
            rgb = np.clip((rgb - lo) / max(hi - lo, 1e-3), 0.0, 1.0).astype(np.float32)
        rgb = grade(rgb)
        y0, x0 = (k // 2) * CELL, (k % 2) * CELL
        atlas[y0:y0 + CELL, x0:x0 + CELL, :3] = bleed(rgb, alpha)
        atlas[y0:y0 + CELL, x0:x0 + CELL, 3] = alpha
        nrm[y0:y0 + CELL, x0:x0 + CELL] = np.where((alpha > 0.03)[..., None], normals(rgb, alpha), (0.5, 0.5, 1.0))
    Image.fromarray((atlas * 255 + 0.5).astype(np.uint8)).save(os.path.join(tex, "leaves_a.png"))
    Image.fromarray((nrm * 255 + 0.5).astype(np.uint8)).save(os.path.join(tex, "leaves_a_n.png"))
    a = atlas[:, :, 3]
    print("deckend je Zelle:", ["%.0f %%" % ((a[(k // 2) * CELL:(k // 2 + 1) * CELL, (k % 2) * CELL:(k % 2 + 1) * CELL] > 0.45).mean() * 100)
                                for k in range(4)])


if __name__ == "__main__":
    main()
