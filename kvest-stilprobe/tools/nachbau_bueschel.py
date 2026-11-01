"""Leaf clusters for Baum A of the reconstruction lab (docs/nachbau-baum.md), before and after Blender.

  python tools/nachbau_bueschel.py umriss <scan>_Opacity.png <blaetter.json>
      finds the single leaves in a scanned leaf set (ambientCG, CC0) and writes their outlines as polygons in UV space
      (0 .. 1, v up as in Blender), the stem pointing down: blender builds each leaf as a flat face of that outline.
  blender -b --factory-startup --python-exit-code 1 --python tools/nachbau_bueschel_blender.py -- <scan>_Color.png <blaetter.json> <renders>
      renders the four clusters (farbe_<n>.png: colour times occlusion, normal_<n>.png: normals seen from the camera)
  python tools/nachbau_bueschel.py stil <renders> <textures>
      paints them: the leaves melt into dabs (blurred outline), a Kuwahara filter and a few levels of brightness give
      flat areas like brush strokes; the colour is
      mostly taken out (the shader tints the leaves per tree) and the brightness set like that of textures/leaves.png.
      Writes textures/leaves_a.png and leaves_a_n.png (2 x 2 cells of 512 x 512).

Needs numpy, OpenCV (cv2) and Pillow.
"""
import json
import os
import sys

import cv2
import numpy as np
from PIL import Image, ImageFilter

CELL = 512
# brightness of the painted leaves: the median of textures/leaves.png is 0.87, its leaves are light grey
TARGET_MEDIAN = 0.84
# how much of the colour of the scans stays (the rest is grey, the shader tints it)
KEEP_COLOUR = 0.3
KUWAHARA = 8
LEVELS = 7
# the outline of the leaves is blurred by this much (pixels of the render) and cut again between these two values: leaves
# that lie close together melt into one dab, small gaps close, the rim gets round like a brush stroke
ALPHA_SOFT = 6.0
ALPHA_CUT = (0.33, 0.58)
# contrast of brightness inside a cluster: below 1 the leaves of a cluster come closer together, so light and shade in
# the crown come from the pads (kit.gd) and not from leaf to leaf
CONTRAST = 0.6
# above the first value, brightness grows only by the second share
SHOULDER = (0.82, 0.35)


def outlines(opacity_path, json_path):
    op = np.asarray(Image.open(opacity_path).convert("L"))
    h, w = op.shape
    count, labels, stats, _ = cv2.connectedComponentsWithStats((op > 128).astype(np.uint8))
    leaves = []
    for i in range(1, count):
        x, y, bw, bh, area = stats[i]
        if area < 500:
            continue
        mask = (labels == i).astype(np.uint8)
        contours, _ = cv2.findContours(mask, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
        c = max(contours, key=cv2.contourArea)
        c = cv2.approxPolyDP(c, 1.5, True)[:, 0, :]
        # the stem is the narrow end: compare the width of the leaf near its top and its bottom
        top = mask[y:y + bh // 8, x:x + bw].sum()
        bottom = mask[y + bh - bh // 8:y + bh, x:x + bw].sum()
        leaves.append({
            "box": [int(x) / w, 1.0 - int(y + bh) / h, int(bw) / w, int(bh) / h],
            "stem_down": bool(bottom < top),
            "outline": [[float(px) / w, 1.0 - float(py) / h] for px, py in c],
        })
    with open(json_path, "w") as f:
        json.dump({"leaves": leaves}, f)
    print("Blätter:", len(leaves), "Punkte je Umriss:", [len(l["outline"]) for l in leaves])


def kuwahara(img, r):
    """The classic Kuwahara filter: each pixel takes the mean of the one of its four quadrants (r x r) with the least
    variance in brightness. Edges stay sharp, the inside of each area becomes flat like a brush stroke."""
    lum = img @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    k = (r + 1, r + 1)
    mean = cv2.blur(img, k, borderType=cv2.BORDER_REFLECT)
    lmean = cv2.blur(lum, k, borderType=cv2.BORDER_REFLECT)
    lsq = cv2.blur(lum * lum, k, borderType=cv2.BORDER_REFLECT)
    var = lsq - lmean * lmean
    h, w = lum.shape
    best = np.full((h, w), np.inf, dtype=np.float32)
    out = np.zeros_like(img)
    # the box of size r+1 centred at the pixel shifted by r/2 into each quadrant
    s = r // 2
    for dy in (-s, s):
        for dx in (-s, s):
            m = np.roll(mean, (dy, dx), axis=(0, 1))
            v = np.roll(var, (dy, dx), axis=(0, 1))
            take = v < best
            best[take] = v[take]
            out[take] = m[take]
    return out


def soften(colour, alpha):
    """Melts the leaves into dabs: a blurred and cut again outline, and colour from nearby leaves where gaps close."""
    soft = cv2.GaussianBlur(alpha, (0, 0), ALPHA_SOFT)
    lo, hi = ALPHA_CUT
    t = np.clip((soft - lo) / (hi - lo), 0.0, 1.0)
    new_alpha = np.maximum(t * t * (3.0 - 2.0 * t), alpha * (soft > lo))
    # colour for the closed gaps: the mean of the leaves around, weighted by their cover
    w = cv2.GaussianBlur(alpha, (0, 0), ALPHA_SOFT * 2.0)
    fill = cv2.GaussianBlur(colour * alpha[..., None], (0, 0), ALPHA_SOFT * 2.0) / np.maximum(w, 1e-4)[..., None]
    rgb = np.where((alpha > 0.5)[..., None], colour, fill)
    return rgb.astype(np.float32), new_alpha.astype(np.float32)


def paint(colour, alpha):
    """Colour times occlusion from Blender -> light grey dabs with a little of the leaf colour."""
    # Blender writes PNG with straight (not premultiplied) alpha. The noise of the occlusion is smoothed first, and the
    # blocks the simple Kuwahara filter leaves (small crosses inside the leaves) are taken out by a median after it.
    rgb = cv2.GaussianBlur(colour, (0, 0), 1.2)
    rgb = kuwahara(rgb, KUWAHARA)
    rgb = cv2.medianBlur((np.clip(rgb, 0.0, 1.0) * 255).astype(np.uint8), 5).astype(np.float32) / 255.0
    lum = rgb @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    # a few levels of brightness, half way: flat areas with soft steps between them
    stepped = np.round(lum * LEVELS) / LEVELS
    lum2 = lum * 0.5 + stepped * 0.5
    seen = alpha > 0.5
    med = np.median(lum2[seen]) if seen.any() else 0.5
    lum2 = med + (lum2 - med) * CONTRAST
    grey = np.repeat(lum2[..., None], 3, axis=2)
    hue = rgb - lum[..., None]
    out = grey + hue * KEEP_COLOUR
    out = out * (TARGET_MEDIAN / max(med, 1e-3))
    # a soft shoulder: the brightest dabs stay below white, so the sunlit tops of the pads do not glare
    top = SHOULDER[0]
    out = np.where(out > top, top + (out - top) * SHOULDER[1], out)
    return np.clip(out, 0.0, 1.0)


def camera_normals(rgb):
    """Cycles writes normals in its camera space, with z pointing into the picture. The game wants z towards the camera
    (x right, y up). A leaf seen from behind shows its other side: then the whole normal turns round."""
    n = rgb * 2.0 - 1.0
    n[..., 2] = -n[..., 2]
    n = np.where((n[..., 2] < 0.0)[..., None], -n, n)
    length = np.linalg.norm(n, axis=2, keepdims=True)
    n = np.where(length > 1e-4, n / np.maximum(length, 1e-4), (0.0, 0.0, 1.0))
    return (n * 0.5 + 0.5).astype(np.float32)


def bleed(rgb, alpha, radius=9):
    """Gives transparent pixels the colour of nearby painted pixels, so mipmaps keep the colour (as make_textures)."""
    img = Image.fromarray((rgb * 255).astype(np.uint8))
    grown = np.asarray(img.filter(ImageFilter.MaxFilter(radius)), dtype=np.float32) / 255.0
    return np.where((alpha > 0.03)[..., None], rgb, grown)


def style(render_dir, tex_dir):
    atlas = np.zeros((2 * CELL, 2 * CELL, 4), dtype=np.float32)
    normals = np.zeros((2 * CELL, 2 * CELL, 3), dtype=np.float32)
    normals[:] = (0.5, 0.5, 1.0)
    for n in range(4):
        col = np.asarray(Image.open(os.path.join(render_dir, "farbe_%d.png" % n)).convert("RGBA"), dtype=np.float32) / 255.0
        nrm = np.asarray(Image.open(os.path.join(render_dir, "normal_%d.png" % n)).convert("RGB"), dtype=np.float32) / 255.0
        rgb, alpha = soften(col[:, :, :3], col[:, :, 3])
        rgb = paint(rgb, alpha)
        size = (CELL, CELL)
        rgb = cv2.resize(rgb, size, interpolation=cv2.INTER_AREA)
        alpha = cv2.resize(alpha, size, interpolation=cv2.INTER_AREA)
        nrm = cv2.resize(camera_normals(nrm), size, interpolation=cv2.INTER_AREA)
        y0, x0 = (n // 2) * CELL, (n % 2) * CELL
        atlas[y0:y0 + CELL, x0:x0 + CELL, :3] = bleed(rgb, alpha)
        atlas[y0:y0 + CELL, x0:x0 + CELL, 3] = alpha
        normals[y0:y0 + CELL, x0:x0 + CELL] = np.where((alpha > 0.03)[..., None], nrm, (0.5, 0.5, 1.0))
    Image.fromarray((atlas * 255 + 0.5).astype(np.uint8)).save(os.path.join(tex_dir, "leaves_a.png"))
    Image.fromarray((normals * 255 + 0.5).astype(np.uint8)).save(os.path.join(tex_dir, "leaves_a_n.png"))
    seen = atlas[:, :, 3] > 0.45
    print("deckend %.0f %%, Median-Helligkeit %.2f" % (seen.mean() * 100, np.median(atlas[seen][:, :3] @ [0.2126, 0.7152, 0.0722])))


def main():
    if len(sys.argv) < 4:
        print(__doc__)
        sys.exit(1)
    if sys.argv[1] == "umriss":
        outlines(sys.argv[2], sys.argv[3])
    elif sys.argv[1] == "stil":
        style(sys.argv[2], sys.argv[3])
    else:
        print(__doc__)
        sys.exit(1)


if __name__ == "__main__":
    main()
