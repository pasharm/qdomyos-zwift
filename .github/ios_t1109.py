"""Test only (T-1109): the elevation profile and the workout metrics over the map page, iOS simulator.

usage: ios_t1109.py <idb> <udid> <out_dir> <prefix> <look> <type> <side> <app data dir>
       ios_t1109.py --frame <png> <width of the screen, pt> <bottom of the map page, pt>    the panels of a frame
  look  classic | modern
  type  2d | 3d   (maps_type of the plist)
  side  base - master: the map page, no panels | head - the PR
The way to the map - the fake treadmill at speed 0, Open GPX, Box Hill, More options > Map - is the one of
ios_t634.py (run 51010822865). The tree of idb has nothing of a WKWebView page (QTBUG-138406; the trees of that run),
so the panels are read from the pixels of the frame and their buttons are tapped by points counted from the top of
the panels (map-panels.css: 8 pt under the panels, a button 40 pt, 8 pt between two). A panel is one colour in its
padding, at 8 pt from the edges of the page: panels() below.
Head: 2D opens with the profile, 3D with both; each button hides and shows its panel.
SUMMARY line and exit code by the library (tools/ios/iosnav.py).
"""
import os
import sys
import time

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))

# points of the iPhone of the simulator, 402x874: the map page ends at 840 in both looks (frames of run 51010822865)
WIDTH, PAGE_BOTTOM = 402, 840
EDGE = 8            # .qz-panels: right, bottom, left
INSIDE = 6          # in the padding of a panel (8 and 12 pt), clear of its border


def panels(path, width=WIDTH, bottom=PAGE_BOTTOM):
    """(state, top, left): state none | profile | metrics | both, top and left edge of the panel on the right, pt.
    One panel from edge to edge is the profile (the metrics alone are as wide as their text)."""
    image = Image.open(path).convert("RGB")
    scale = image.size[0] / width

    def pixel(x, y):
        return image.getpixel((min(int(x * scale), image.size[0] - 1), min(int(y * scale), image.size[1] - 1)))

    def run(x, y, dx, dy):
        """How far the colour of this point goes on, pt."""
        colour, step, n = pixel(x, y), 1 / scale, 0
        while 0 <= x + dx * n * step < width and 0 <= y + dy * n * step < bottom:
            if max(abs(a - b) for a, b in zip(pixel(x + dx * n * step, y + dy * n * step), colour)) > 2:
                break
            n += 1
        return n * step

    def panel(x):
        """The top of the panel whose padding is at x, or None: one colour up for 100 pt and more, and down to the
        round corner - not to the end of the page, as a lake of the map would go."""
        y = bottom - EDGE - 20
        if run(x, y, 0, -1) < 100 or not 14 <= run(x, y, 0, 1) <= 20:
            return None
        return y - run(x, y, 0, -1) - 4         # 4: the round corner at this x

    right, left = panel(width - EDGE - INSIDE), panel(EDGE + INSIDE)
    if right is None:
        return ("none" if left is None else "profile?"), left, EDGE
    edge = width - EDGE - INSIDE - run(width - EDGE - INSIDE, bottom - EDGE - INSIDE, -1, 0) - 4
    if edge < 30:
        return "profile", right, edge
    return ("metrics" if left is None else "both"), right, edge


if sys.argv[1:2] == ["--frame"]:
    print(*panels(sys.argv[2], float(sys.argv[3]), float(sys.argv[4])))
    sys.exit(0)

from iosnav import (init, shot, find, wait_for, tap, tap_point, press, page, summary, say, tree,  # noqa: E402
                    middle, _press)

init(*sys.argv[1:5])
LOOK, TYPE, SIDE, DATA = sys.argv[5:9]
if LOOK not in ("classic", "modern") or TYPE not in ("2d", "3d") or SIDE not in ("base", "head"):
    say(f"look {LOOK!r} type {TYPE!r} side {SIDE!r}: classic|modern, 2d|3d, base|head")
    sys.exit(2)
MENU = "Main menu" if LOOK == "modern" else "◄"
MORE = "More options"


def health():
    """The HealthKit sheet of a new install covers the app: Don't Allow (ios_t896.py)."""
    for _ in range(3):
        hit = [e for e in tree() if isinstance(e, dict) and (e.get("AXLabel") or "") in ("Don’t Allow", "Don't Allow")]
        if not hit:
            return
        _press(*middle(hit[0]), "Don't Allow of the Health sheet")
        time.sleep(5)


def log_text():
    text = ""
    for root, _, files in os.walk(DATA):
        for f in sorted(files):
            if f.startswith("debug-") and f.endswith(".log"):
                with open(os.path.join(root, f), encoding="utf-8", errors="replace") as fh:
                    text += fh.read()
    return text


def in_log(words, timeout):
    end = time.time() + timeout
    while True:
        if words in log_text():
            return True
        if time.time() > end:
            say(f"not in the log in {timeout} s: {words}")
            return False
        time.sleep(2)


def look_at(name):
    try:
        state = panels(shot(name) + ".png")
    except OSError as e:        # no frame from simctl: the step is missed, the walk goes on
        say(f"no frame {name}: {e}")
        state = ("no frame", None, None)
    say(f"panels on {name}: {state[0]}, top {state[1]}, left edge {state[2]}")
    return state


def button(which, state):
    """A tap on a button of the page: the metrics button is right above the panels, the profile button above it."""
    top = state[1]
    if top is None:
        say(f"no panel on the frame - nothing to count the {which} button from")
        return False
    return tap_point(EDGE + 20, top - (28 if which == "metrics" else 76), f"the {which} button")


def step(name, which, before, wanted):
    """Tap a button once; the panels must become the wanted ones. idb brings a touch to a busy page late, up to 27 s
    (T-721): the frame is taken again, up to four times - never the tap, it would switch the panel back."""
    ok = button(which, before)
    now = before
    for i in range(4 if ok else 1):
        time.sleep(8)
        now = look_at(name if i == 0 else f"{name}-{i + 1}")
        if now[0] == wanted:
            break
    page(name, ok and now[0] == wanted)
    return now


health()
ok = wait_for(MENU, 1500, exact=True)
shot("home")
page("home", ok)
if not ok:
    sys.exit(summary())

ok = tap(MENU, "Open GPX") and tap("Open GPX", "Other folders")
shot("gpx")
page("gpx page", ok)
if not ok:
    sys.exit(summary())
if LOOK == "modern":
    # Box Hill is the first route and is selected when the page opens
    ok = wait_for("Box Hill", 60) and press("Open")
elif find("Box Hill", exact=True):
    ok = press("Box Hill")
else:
    # the rows have no name in the tree: the first one is right under the arrow button of the filter row
    arrow = find("←", exact=True)
    ok = arrow is not None and tap_point(60, middle(arrow)[1] + 40, "the first row of the list")
ok = ok and in_log("gpx_open_clicked", 60)
time.sleep(5)
shot("opened")
page("route opened", ok)
if not ok:
    sys.exit(summary())
if LOOK == "classic":
    # the notice "Program has been loaded correctly" (UiNotice): modal, no button, a tap outside closes it
    tap_point(200, 700, "outside the notice")
    time.sleep(3)

# the second time only after the wait ran out: a tap on an open menu would close it
ok = tap(MORE, "Map") or tap(MORE, "Map")
page("menu with Map", ok)
ok = ok and press("Map") and in_log("googleMapUI loaded", 180)
page("map page loaded", ok)
if not ok:
    sys.exit(summary())
# the tiles, the GPX and the first metrics (Cesium draws by the CPU here)
time.sleep(90 if TYPE == "3d" else 60)
now = look_at("map")

if SIDE == "base":
    page("no panels on master", now[0] == "none")
    if TYPE == "2d":
        # do the taps reach the web page at all: the zoom button of OpenLayers, under the header of the page
        tap_point(28, 140, "the + of the map")
        time.sleep(6)
        shot("zoomed")
    sys.exit(summary())

if TYPE == "3d":
    page("both at first", now[0] == "both")
    now = step("metrics hidden", "metrics", now, "profile")
    now = step("metrics back", "metrics", now, "both")
else:
    page("profile at first", now[0] == "profile")
    now = step("metrics shown", "metrics", now, "both")
now = step("profile hidden", "profile", now, "metrics")
now = step("profile back", "profile", now, "both")
sys.exit(summary())
