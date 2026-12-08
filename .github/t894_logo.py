#!/usr/bin/env python3
"""Test only (T-894): the QZ logo under the display cutout on a screencap frame. The logo is the round app icon:
pink #F73387 and lime #B8FF01 on black. The cutout rectangle at the top comes from dumpsys window displays
(boundingRect, the second Rect - the top edge).

t894_logo.py <frame.raw> <displays.txt> <logo|none>

logo - logo pixels inside the cutout rectangle (at least MIN_INSIDE) and none in the top strip outside it (the
       rectangle grown by 4 px): drawn under the cutout and nowhere else;
none - no logo pixels in the top strip (the top 15 % of the frame) at all.
Prints one line; exit 0 - ok, 1 - wrong, 2 - not measured (no frame, no cutout rectangle for "logo").
"""
import re
import struct
import sys

MIN_INSIDE = 20
GROW = 4


def read_raw(path):
    try:
        with open(path, "rb") as f:
            data = f.read()
    except OSError:
        return None
    if len(data) < 12:
        return None
    w, h = struct.unpack("<II", data[:8])
    head = len(data) - w * h * 4
    if w <= 0 or h <= 0 or head < 12:
        return None
    return w, h, head, data


def top_rect(path):
    try:
        text = open(path, encoding="utf-8", errors="replace").read()
    except OSError:
        return None
    m = re.search(r"boundingRect=\{Bounds=\[([^\]]*)\]", text)
    if not m:
        return None
    rects = re.findall(r"Rect\((-?\d+), (-?\d+) - (-?\d+), (-?\d+)\)", m.group(1))
    if len(rects) < 2:
        return None
    l, t, r, b = (int(v) for v in rects[1])
    if r <= l or b <= t:
        return None
    return l, t, r, b


def is_logo(r, g, b):
    pink = r > 200 and 20 < g < 110 and 90 < b < 180
    lime = r > 140 and g > 200 and b < 90
    return pink or lime


def main(argv):
    if len(argv) != 3 or argv[2] not in ("logo", "none"):
        print(__doc__)
        return 2
    frame = read_raw(argv[0])
    if frame is None:
        print("no frame %s" % argv[0])
        return 2
    w, h, head, data = frame
    rect = top_rect(argv[1])
    if argv[2] == "logo" and rect is None:
        print("no top cutout rectangle in %s" % argv[1])
        return 2
    strip = int(h * 0.15)
    inside = outside = 0
    for y in range(strip):
        row = head + y * w * 4
        for x in range(w):
            i = row + x * 4
            if not is_logo(data[i], data[i + 1], data[i + 2]):
                continue
            if rect and rect[0] - GROW <= x < rect[2] + GROW and rect[1] - GROW <= y < rect[3] + GROW:
                inside += 1
            else:
                outside += 1
    if argv[2] == "logo":
        ok = inside >= MIN_INSIDE and outside == 0
    else:
        ok = inside + outside == 0
    print("logo pixels: inside %d outside %d (rect %s, strip %d of %dx%d) want %s result %s"
          % (inside, outside, rect, strip, w, h, argv[2], "ok" if ok else "wrong"))
    return 0 if ok else 1


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
