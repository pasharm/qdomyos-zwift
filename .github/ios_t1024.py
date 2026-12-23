"""Test only (T-1024): what the compact Live Activity (Dynamic Island) shows for a treadmill, iOS simulator.

usage: ios_t1024.py <idb> <udid> <out_dir> <prefix>   prefix: <base|head>-<case>, the case only sets the plist keys
  The fake treadmill runs at 10 km/h (treadmill_step_speed 10: one press of "+"). QZ goes to the background twice, at
  about 0.3 km and about 0.7 km, and the frames show the island; then the lock screen with the whole activity.
  The island itself is judged by the frames: nothing here says that its text is right.
SUMMARY line and exit code by the library (tools/ios/iosnav.py).
"""
import os
import subprocess
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from iosnav import (init, shot, wait_for, page, summary, say, tree, middle, press, idb, app_shown, _press)  # noqa: E402

init(*sys.argv[1:5])
UDID = sys.argv[2]
BID = os.environ["BID"]
PLUS = "Increase Speed (km/h)"


def health():
    """The HealthKit sheet of a new install covers the app: Don't Allow (ios_t896.py)."""
    for _ in range(3):
        t = tree()
        hit = [e for e in t if isinstance(e, dict) and (e.get("AXLabel") or "") in ("Don’t Allow", "Don't Allow")]
        if not hit:
            return
        _press(*middle(hit[0]), "Don't Allow of the Health sheet")
        time.sleep(5)


def labels(name):
    """The labels of the tree: the tiles (distance, watts) before the home button, the island after it."""
    say(name, "labels:", [e.get("AXLabel") for e in tree() if isinstance(e, dict) and e.get("AXLabel")])


def to_background(name):
    """The home button: the island shows the activity of an app in the background."""
    labels(name + " in QZ")
    shot(name + "-qz")
    code, _, err = idb("ui", "button", "HOME")
    say("HOME button: code", code, (err or "").strip()[-300:])
    time.sleep(8)
    shot(name + "-island")
    time.sleep(5)
    shot(name + "-island-2", with_tree=False)
    labels(name + " in the background")
    return page(name, code == 0 and not app_shown())


health()
if not page("home", wait_for(PLUS, 1500)):
    sys.exit(summary())
time.sleep(10)
if not page("speed 10", press(PLUS) and wait_for("Speed (km/h): 10.0", 120)):
    sys.exit(summary())
started = time.time()
time.sleep(110)  # 10 km/h = 2.8 m/s: about 0.3 km
to_background("near")
r = subprocess.run(["xcrun", "simctl", "launch", UDID, BID], capture_output=True, text=True, timeout=300)
say("back to QZ:", r.returncode, (r.stdout + r.stderr).strip()[-300:])
page("back in QZ", wait_for(PLUS, 600))
time.sleep(max(0, 260 - (time.time() - started)))  # over 0.5 km: the rounded odometer goes from 0 to 1
to_background("far")
for _ in range(2):  # off, then on again: the lock screen
    code, _, err = idb("ui", "button", "LOCK")
    say("LOCK button: code", code, (err or "").strip()[-300:])
    time.sleep(6)
shot("lock-screen")
sys.exit(summary(5))
