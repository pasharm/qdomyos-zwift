"""Test only (T-1109): the elevation profile and the workout metrics over the map page, iOS simulator.

usage: ios_t1109.py <idb> <udid> <out_dir> <prefix> <look> <type> <side> <app data dir>
  look  classic | modern
  type  2d | 3d   (maps_type of the plist)
  side  base - master: the map page, no buttons of the panels | head - the PR
The way to the map - the fake treadmill at speed 0, Open GPX, Box Hill, More options > Map - is the one of
ios_t634.py (run 51010822865). Head: the buttons "Elevation profile" and "Workout metrics" by their names, the
profile at once; the metrics at once on 3D, after their button on 2D; the button of the profile hides it.
Whether the tree of idb has the elements of a WKWebView page is not known before the first run: a frame and the tree
are kept at each step, a miss is read by the frame; another walk takes the .app of this run (app_run).
SUMMARY line and exit code by the library (tools/ios/iosnav.py).
"""
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from iosnav import (init, shot, find, find_in, wait_for, tap, tap_point, press, page, summary, say, tree,  # noqa: E402
                    middle, _press)

init(*sys.argv[1:5])
LOOK, TYPE, SIDE, DATA = sys.argv[5:9]
if LOOK not in ("classic", "modern") or TYPE not in ("2d", "3d") or SIDE not in ("base", "head"):
    say(f"look {LOOK!r} type {TYPE!r} side {SIDE!r}: classic|modern, 2d|3d, base|head")
    sys.exit(2)
MENU = "Main menu" if LOOK == "modern" else "◄"
MORE = "More options"
PROFILE, METRICS = "Elevation profile", "Workout metrics"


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


def labels(t):
    return [(e.get("AXLabel") or "") for e in t if isinstance(e, dict)]


def ridden(t):
    """The first line of the profile: "0.0 / 16.8 km"."""
    return [x for x in labels(t) if " / " in x and x.endswith(" km")]


def cadence(t):
    return [x for x in labels(t) if x.startswith("Cadence")]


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
time.sleep(60 if TYPE == "3d" else 30)
shot("map")
t = tree()
say("labels: " + " | ".join(x.replace("\n", " ") for x in labels(t) if x)[:1500])

if SIDE == "base":
    # the page itself in the tree (OpenStreetMap, View Home): without it "no buttons" says nothing
    page("web page in the tree", any("OpenStreetMap" in x or "View Home" in x for x in labels(t)))
    page("no buttons on master", find_in(t, PROFILE) is None and find_in(t, METRICS) is None,
         needs="web page in the tree")
    sys.exit(summary())

page("both buttons", find_in(t, PROFILE) is not None and find_in(t, METRICS) is not None)
page("profile at first", bool(ridden(t)))
if TYPE == "3d":
    page("metrics at first", bool(cadence(t)))
    ok = press(METRICS, scrolls=0)
    time.sleep(5)
    shot("metrics-off")
    t = tree()
    page("metrics hidden", ok and not cadence(t), needs="metrics at first")
    page("profile stays", bool(ridden(t)))
else:
    page("no metrics at first", not cadence(t), needs="both buttons")
    ok = press(METRICS, scrolls=0)
    time.sleep(5)
    shot("both")
    t = tree()
    page("metrics shown", ok and bool(cadence(t)))
    page("profile next to them", bool(ridden(t)))
    ok = press(PROFILE, scrolls=0)
    time.sleep(5)
    shot("profile-off")
    t = tree()
    page("profile hidden", ok and not ridden(t), needs="profile at first")
    page("metrics stay", bool(cadence(t)))
sys.exit(summary())
