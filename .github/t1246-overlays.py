"""T-1212: the overlay windows of QZ from "dumpsys window windows" (stdin), one per line:
window|bubble|target W H X Y alpha=A touch=yes|no shown=yes|no
bubble and target are the 64dp squares (target: NOT_TOUCHABLE), window - the floating window.
python overlays.py <density dpi>
"""
import sys

PACKAGE = "org.cagnulen.qdomyoszwift"
# below API 26 the window is a TYPE_TOAST (2005) one or, on API 25 after the change, TYPE_PHONE (2002)
TYPES = ("APPLICATION_OVERLAY", "2038", "TOAST", "2005", "PHONE", "2002")


def word(text, key):
    """the value after key up to a space or a brace, "" without the key"""
    return text.split(key, 1)[1].split()[0].rstrip("}") if key in text else ""


def not_touchable(attrs):
    """FLAG_NOT_TOUCHABLE 0x10: by name, or in the hex flags of the old dumps (fl=#1000118)"""
    flags = word(attrs, " fl=#")
    return bool(int(flags, 16) & 0x10) if flags else "NOT_TOUCHABLE" in attrs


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
    if PACKAGE not in text or word(text, " ty=") not in TYPES or (block and " Toast}" in block[0]):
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
    attrs = text.split("mAttrs=", 1)[1].split("Requested ", 1)[0]
    alpha = word(attrs, " alpha=") or "1.0"
    touch = not not_touchable(attrs)
    small = frame[0] == side and frame[1] == side
    kind = "window" if not small else ("bubble" if touch else "target")
    hidden = any(k in text for k in ("mPolicyVisibility=false", "mAppOpVisibility=false", "mPermanentlyHidden=true"))
    # Android 7 and 8 do not print isOnScreen
    on = "isOnScreen=true" in text or ("isOnScreen=" not in text and "mHasSurface=true" in text and not hidden)
    shown = "yes" if on else "no"
    found.append((kind, "%s %d %d %d %d alpha=%s touch=%s shown=%s"
                  % ((kind,) + frame + (alpha, "yes" if touch else "no", shown))))
for _, line in sorted(found, reverse=True):
    print(line)
