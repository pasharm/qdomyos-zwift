"""Measures light and dark in pictures of the reconstruction lab (Nachbau-Labor) and puts them side by side.

  python tools/nachbau_messen.py messen <bild> [<bild> ...] [--box x0,y0,x1,y1] [--qr]
  python tools/nachbau_messen.py nebeneinander <links> <rechts> <ziel> [--box x0,y0,x1,y1] [--weich]
  python tools/nachbau_messen.py flecken <vorlage> <bild> [<bild> ...] --box x0,y0,x1,y1
  python tools/nachbau_messen.py fleckenbild <vorlage> <bild> <ziel> --box x0,y0,x1,y1
  python tools/nachbau_messen.py krone <bild> [<bild> ...] --box x0,y0,x1,y1

krone: inside the crown outline only, dark / mid / bright, the colours of the brightest tenth and darkest fifth, and
the fall of brightness from top to bottom (light above dark on each tuft); see crown().

flecken: where light and dark lie, patch by patch (16 x 12 in the box), and the overlap of the crown outlines (IoU);
see patches(). flecken32 does the same with 32 x 24 finer patches (single tufts). fleckenbild draws it.

Brightness is the luma of the sRGB values (0.2126 R + 0.7152 G + 0.0722 B, 0 .. 1). Dark is below 0.2, bright above
0.6, mid in between. "Schatten" and "Licht" are the mean colours of the darkest and the brightest fifth.
--box takes fractions of the picture (0 .. 1), so pictures of different sizes measure the same part.
--qr leaves out the QR code in the lower left of the trailer stills (x < 0.29, y > 0.59).
--laub measures only the leaves (and bark): pixels where green is clearly above blue, so sky and clouds drop out.
--weich (nebeneinander): the right picture is first brought to the size of the left one and blurred until it is as
sharp as the left one in the box (the trailer stills are 720p video frames, soft and compressed). Sharpness is the mean
absolute Laplacian of the brightness; the blur is the Gaussian sigma that matches it, printed.
"""
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

DARK = 0.2
BRIGHT = 0.6


def load(path):
    return np.asarray(Image.open(path).convert("RGB"), dtype=np.float32) / 255.0


def region(img, box, qr, leaves=False):
    h, w, _ = img.shape
    ys, xs = np.mgrid[0:h, 0:w]
    fx, fy = xs / w, ys / h
    keep = (fx >= box[0]) & (fx < box[2]) & (fy >= box[1]) & (fy < box[3])
    if qr:
        keep &= ~((fx < 0.29) & (fy > 0.59))
    if leaves:
        keep &= img[:, :, 1] > img[:, :, 2] + 0.05
    return img[keep]


def stats(px):
    y = px @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    order = np.argsort(y)
    fifth = max(1, len(y) // 5)
    return {
        "dunkel": float((y < DARK).mean()),
        "mittel": float(((y >= DARK) & (y <= BRIGHT)).mean()),
        "hell": float((y > BRIGHT).mean()),
        "median": float(np.median(y)),
        "schatten": px[order[:fifth]].mean(axis=0),
        "licht": px[order[-fifth:]].mean(axis=0),
    }


def hexcol(c):
    return "#%02X%02X%02X" % tuple(int(round(v * 255)) for v in c)


def line(name, s):
    return "%-28s dunkel %4.1f %%  mittel %4.1f %%  hell %4.1f %%  Median %.2f  Schatten %s  Licht %s" % (
        name, s["dunkel"] * 100, s["mittel"] * 100, s["hell"] * 100, s["median"], hexcol(s["schatten"]), hexcol(s["licht"]))


def parse(args):
    box = (0.0, 0.0, 1.0, 1.0)
    qr = False
    leaves = False
    soft = False
    rest = []
    i = 0
    while i < len(args):
        if args[i] == "--box":
            box = tuple(float(v) for v in args[i + 1].split(","))
            i += 2
        elif args[i] == "--qr":
            qr = True
            i += 1
        elif args[i] == "--laub":
            leaves = True
            i += 1
        elif args[i] == "--weich":
            soft = True
            i += 1
        else:
            rest.append(args[i])
            i += 1
    return box, qr, leaves, soft, rest


def sharpness(img, box):
    """Mean absolute Laplacian of the brightness inside the box (img: PIL RGB)."""
    import cv2
    y = np.asarray(img.convert("L"), dtype=np.float32) / 255.0
    h, w = y.shape
    lap = np.abs(cv2.Laplacian(y, cv2.CV_32F, ksize=3))
    return float(lap[int(box[1] * h):int(box[3] * h), int(box[0] * w):int(box[2] * w)].mean())


def soften(ref, img, box):
    """img at the size of ref, blurred to the sharpness of ref inside the box; returns it and the sigma."""
    from PIL import ImageFilter
    img = img.resize(ref.size, Image.LANCZOS)
    goal = sharpness(ref, box)
    lo, hi = 0.0, 6.0
    for _ in range(18):
        mid = (lo + hi) * 0.5
        if sharpness(img.filter(ImageFilter.GaussianBlur(mid)), box) > goal:
            lo = mid
        else:
            hi = mid
    sigma = (lo + hi) * 0.5
    return img.filter(ImageFilter.GaussianBlur(sigma)), sigma


def side_by_side(left, right, target, box, soft=False):
    a = Image.open(left).convert("RGB")
    b = Image.open(right).convert("RGB")
    if soft:
        b, sigma = soften(a, b, box)
        print("weichgezeichnet: sigma %.2f Bildpunkte, Schärfe %.4f (Vorlage %.4f)" % (sigma, sharpness(b, box), sharpness(a, box)))
    h = max(a.height, b.height)
    a = a.resize((round(a.width * h / a.height), h), Image.LANCZOS)
    b = b.resize((round(b.width * h / b.height), h), Image.LANCZOS)
    gap = 12
    out = Image.new("RGB", (a.width + b.width + gap, h + 34), (24, 24, 24))
    out.paste(a, (0, 34))
    out.paste(b, (a.width + gap, 34))
    d = ImageDraw.Draw(out)
    try:
        font = ImageFont.truetype("arial.ttf", 20)
    except OSError:
        font = ImageFont.load_default()
    for img, x0, path in ((a, 0, left), (b, a.width + gap, right)):
        s = stats(region(np.asarray(img, dtype=np.float32) / 255.0, box, False))
        label = "%s   dunkel %d %% · Median %.2f" % (path.replace("\\", "/").split("/")[-1], round(s["dunkel"] * 100), s["median"])
        d.text((x0 + 8, 6), label, fill=(235, 235, 235), font=font)
        if box != (0.0, 0.0, 1.0, 1.0):
            d.rectangle([x0 + box[0] * img.width, 34 + box[1] * h, x0 + box[2] * img.width - 1, 34 + box[3] * h - 1],
                        outline=(255, 80, 200), width=2)
    out.save(target)


GRID = (16, 12)


def crown_mask(rgb):
    """The crown inside the box: leaves (green clearly above blue) and the dark parts (trunk, deep shade), not the sky."""
    import cv2
    lum = rgb @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    m = ((rgb[:, :, 1] > rgb[:, :, 2] + 0.03) | (lum < 0.15)).astype(np.uint8)
    # close small gaps and drop specks, so the outline is that of the crown and not of single leaves
    k = np.ones((7, 7), np.uint8)
    return cv2.morphologyEx(cv2.morphologyEx(m, cv2.MORPH_CLOSE, k), cv2.MORPH_OPEN, k).astype(bool)


def patches(target_path, image_path, box, picture=None, grid=None):
    """Where light and dark lie: both pictures (the second brought to the size of the first) cut to the box and averaged
    into GRID patches of brightness. Prints the mean distance of the patches (0 .. 1) and how well they go together
    (correlation, 1 = the same pattern), and the overlap of the crown outlines (IoU). picture: a file that shows the
    patches of both, their difference (red: the picture darker than the target, blue: lighter) and the outlines (white:
    both, red: only the target, blue: only the picture)."""
    import cv2
    global GRID
    if grid:
        GRID = grid
    a = Image.open(target_path).convert("RGB")
    b = Image.open(image_path).convert("RGB").resize(a.size, Image.LANCZOS)
    w, h = a.size
    x0, y0, x1, y1 = int(box[0] * w), int(box[1] * h), int(box[2] * w), int(box[3] * h)
    ra = np.asarray(a, dtype=np.float32)[y0:y1, x0:x1] / 255.0
    rb = np.asarray(b, dtype=np.float32)[y0:y1, x0:x1] / 255.0
    la = cv2.resize(ra @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32), GRID, interpolation=cv2.INTER_AREA)
    lb = cv2.resize(rb @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32), GRID, interpolation=cv2.INTER_AREA)
    dist = float(np.abs(la - lb).mean())
    corr = float(np.corrcoef(la.ravel(), lb.ravel())[0, 1])
    ma, mb = crown_mask(ra), crown_mask(rb)
    iou = float((ma & mb).sum() / max(1, (ma | mb).sum()))
    print("%-28s Fleckenabstand %.3f  Korrelation %.2f  Umriss-IoU %.2f" % (
        image_path.replace("\\", "/").split("/")[-1], dist, corr, iou))
    if picture:
        cell = 24
        gw, gh = GRID
        out = Image.new("RGB", (4 * gw * cell + 30, gh * cell), (24, 24, 24))

        def grid_img(l):
            return Image.fromarray((np.clip(l, 0, 1) * 255).astype(np.uint8)).resize((gw * cell, gh * cell), Image.NEAREST).convert("RGB")
        out.paste(grid_img(la), (0, 0))
        out.paste(grid_img(lb), (gw * cell + 10, 0))
        d = np.clip((lb - la) * 4.0, -1.0, 1.0)
        diff = np.zeros(la.shape + (3,), dtype=np.float32)
        diff[..., 0] = np.clip(-d, 0, 1)
        diff[..., 2] = np.clip(d, 0, 1)
        out.paste(Image.fromarray((diff * 255).astype(np.uint8)).resize((gw * cell, gh * cell), Image.NEAREST), (2 * (gw * cell + 10), 0))
        ov = np.zeros(ma.shape + (3,), dtype=np.uint8)
        ov[ma & mb] = (230, 230, 230)
        ov[ma & ~mb] = (220, 60, 60)
        ov[~ma & mb] = (60, 90, 230)
        out.paste(Image.fromarray(ov).resize((gw * cell, gh * cell), Image.NEAREST), (3 * (gw * cell + 10), 0))
        out.save(picture)


def crown(path, box, size=None):
    """Inside the crown outline only (crown_mask; leaves and dark parts, not the sky in its gaps): the share of dark, mid and bright pixels, the mean colour of the
    brightest tenth and of the darkest fifth, and the fall from top to bottom: the mean brightness of a pixel minus that
    of the pixel 2 % of the picture height below it, where both are crown. Positive means light lies above dark, as on
    tufts lit from above."""
    img = Image.open(path).convert("RGB")
    if size:
        img = img.resize(size, Image.LANCZOS)
    a = np.asarray(img, dtype=np.float32) / 255.0
    h, w, _ = a.shape
    x0, y0, x1, y1 = int(box[0] * w), int(box[1] * h), int(box[2] * w), int(box[3] * h)
    r = a[y0:y1, x0:x1]
    lum = r @ np.array([0.2126, 0.7152, 0.0722], dtype=np.float32)
    # inside the outline, but only leaves and dark parts: the sky in gaps and at the rim does not count
    # (warm clouds and haze are a little greener than blue too: leaves have clearly more green than blue)
    m = crown_mask(r) & ((r[:, :, 1] > r[:, :, 2] + 0.08) | (lum < 0.15))
    px, ly = r[m], lum[m]
    order = np.argsort(ly)
    top = px[order[-max(1, len(ly) // 10):]].mean(axis=0)
    low = px[order[:max(1, len(ly) // 5)]].mean(axis=0)
    d = max(1, round(h * 0.02))
    both = m[:-d] & m[d:]
    fall = float((lum[:-d] - lum[d:])[both].mean())
    print("%-28s dunkel %4.1f %%  mittel %4.1f %%  hell %4.1f %%  hellste 10 %% %s  dunkelstes Fünftel %s  Gefälle oben-unten %+.4f" % (
        path.replace("\\", "/").split("/")[-1], (ly < DARK).mean() * 100, ((ly >= DARK) & (ly <= BRIGHT)).mean() * 100,
        (ly > BRIGHT).mean() * 100, "/".join(str(int(round(v * 255))) for v in top),
        "/".join(str(int(round(v * 255))) for v in low), fall))


def main():
    if len(sys.argv) < 3:
        print(__doc__)
        sys.exit(1)
    if sys.argv[1] == "krone":
        box, _, _, _, rest = parse(sys.argv[2:])
        for path in rest:
            crown(path, box, (1030, 720))
        return
    if sys.argv[1] in ("flecken", "flecken32"):
        box, _, _, _, rest = parse(sys.argv[2:])
        for path in rest[1:]:
            patches(rest[0], path, box, None, (32, 24) if sys.argv[1] == "flecken32" else None)
        return
    if sys.argv[1] == "fleckenbild":
        box, _, _, _, rest = parse(sys.argv[2:])
        patches(rest[0], rest[1], box, rest[2])
        return
    box, qr, leaves, soft, rest = parse(sys.argv[2:])
    if sys.argv[1] == "messen":
        for path in rest:
            img = load(path)
            px = region(img, box, qr, leaves)
            share = len(px) / max(1, len(region(img, box, qr)))
            print(line(path.replace("\\", "/").split("/")[-1], stats(px)) + ("  Anteil Laub %d %%" % round(share * 100) if leaves else ""))
    elif sys.argv[1] == "nebeneinander":
        side_by_side(rest[0], rest[1], rest[2], box, soft)
    else:
        print(__doc__)
        sys.exit(1)


if __name__ == "__main__":
    main()
