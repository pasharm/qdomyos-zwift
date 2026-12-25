"""T-1212: the overlay windows of QZ from "dumpsys window windows" (stdin), one per line:
window|bubble|target W H X Y alpha=A touch=yes|no shown=yes|no
bubble and target are the 64dp squares (target: NOT_TOUCHABLE), window - the floating window.
python overlays.py <density dpi>
"""
import sys

PACKAGE = "org.cagnulen.qdomyoszwift"
side = round(64 * int(sys.argv[1]) / 160)
blocks, current = [], []
for line in sys.stdin.read().splitlines():
    if line.startswith("  Window #"):
        blocks.append(current)
        current = []
    current.append(line)
blocks.append(current)
found = []
for block in blocks:
    text = "\n".join(block)
    if PACKAGE not in text or "ty=APPLICATION_OVERLAY" not in text:
        continue
    frame = None
    for mark in ("mFrame=[", " frame=["):
        if frame is None and mark in text:
            part = text.split(mark, 1)[1]
            a, b = part.split("]", 2)[0], part.split("[", 1)[1].split("]", 1)[0]
            x1, y1 = (int(v) for v in a.split(","))
            x2, y2 = (int(v) for v in b.split(","))
            frame = (x2 - x1, y2 - y1, x1, y1)
    if frame is None:
        continue
    attrs = text.split("mAttrs={", 1)[1].split("Requested ", 1)[0]
    alpha = attrs.split("alpha=", 1)[1].split()[0].rstrip("}") if "alpha=" in attrs else "1.0"
    touch = "NOT_TOUCHABLE" not in attrs
    small = frame[0] == side and frame[1] == side
    kind = "window" if not small else ("bubble" if touch else "target")
    shown = "yes" if "isOnScreen=true" in text else "no"
    found.append((kind, "%s %d %d %d %d alpha=%s touch=%s shown=%s"
                  % ((kind,) + frame + (alpha, "yes" if touch else "no", shown))))
for _, line in sorted(found, reverse=True):
    print(line)
