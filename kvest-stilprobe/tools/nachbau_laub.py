"""The leaf atlas of Baum A (reconstruction lab, docs/nachbau-baum.md) from the neutral leaf pictures out of Blender.

  python tools/nachbau_laub.py <renders> <textures>

Takes laub_<n>.png and normal_<n>.png (tools/nachbau_laub_blender.py) and writes textures/leaves_a.png and
leaves_a_n.png (2 x 2 cells of 512 x 512). The colour stays as rendered: tiny leaves in a few greens, no light painted in.
Cycles writes normals with z pointing into the picture; they are turned so z points to the viewer (x right, y up).
"""
import os
import sys

import cv2
import numpy as np
from PIL import Image, ImageFilter

CELL = 512


def camera_normals(rgb):
    n = rgb * 2.0 - 1.0
    n[..., 2] = -n[..., 2]
    n = np.where((n[..., 2] < 0.0)[..., None], -n, n)
    length = np.linalg.norm(n, axis=2, keepdims=True)
    n = np.where(length > 1e-4, n / np.maximum(length, 1e-4), (0.0, 0.0, 1.0))
    return (n * 0.5 + 0.5).astype(np.float32)


def bleed(rgb, alpha, radius=9):
    """Gives transparent pixels the colour of nearby painted pixels, so mipmaps keep the colour (as make_textures)."""
    img = Image.fromarray((np.clip(rgb, 0.0, 1.0) * 255).astype(np.uint8))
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
    for k in range(4):
        col = np.asarray(Image.open(os.path.join(src, "laub_%d.png" % k)).convert("RGBA"), dtype=np.float32) / 255.0
        nn = np.asarray(Image.open(os.path.join(src, "normal_%d.png" % k)).convert("RGB"), dtype=np.float32) / 255.0
        size = (CELL, CELL)
        rgb = cv2.resize(col[:, :, :3], size, interpolation=cv2.INTER_AREA)
        alpha = cv2.resize(col[:, :, 3], size, interpolation=cv2.INTER_AREA)
        nn = cv2.resize(camera_normals(nn), size, interpolation=cv2.INTER_AREA)
        y0, x0 = (k // 2) * CELL, (k % 2) * CELL
        atlas[y0:y0 + CELL, x0:x0 + CELL, :3] = bleed(rgb, alpha)
        atlas[y0:y0 + CELL, x0:x0 + CELL, 3] = alpha
        nrm[y0:y0 + CELL, x0:x0 + CELL] = np.where((alpha > 0.03)[..., None], nn, (0.5, 0.5, 1.0))
    Image.fromarray((atlas * 255 + 0.5).astype(np.uint8)).save(os.path.join(tex, "leaves_a.png"))
    Image.fromarray((nrm * 255 + 0.5).astype(np.uint8)).save(os.path.join(tex, "leaves_a_n.png"))
    a = atlas[:, :, 3]
    seen = a > 0.45
    lum = atlas[:, :, :3] @ np.array([0.2126, 0.7152, 0.0722])
    print("deckend je Zelle:", ["%.0f %%" % ((a[(k // 2) * CELL:(k // 2 + 1) * CELL, (k % 2) * CELL:(k % 2 + 1) * CELL] > 0.45).mean() * 100)
                                for k in range(4)], " Median-Helligkeit %.2f" % np.median(lum[seen]))


if __name__ == "__main__":
    main()
