"""Test only (T-853): the iOS floating metrics (Picture in Picture) - the frame drawn by ios_floating_metrics.mm.

usage: ios_t853.py <idb> <udid> <out_dir> <prefix> <look> <caches_dir>
  On the home page (the fake bike, "Lap") the toolbar button "Floating Metrics (Picture in Picture)" is pressed:
  iosFloatingMetrics::start() makes the controller and draws the first frame - the TEMP-LOG of the test branch saves
  every drawn frame (up to 8) as <caches_dir>/t853-pip-NN.png, that file is the landing of the press. The small
  inline preview (160x90 at the bottom left) is on the app frame; then the Home button: on an iPhone the PiP starts
  by itself when the app leaves the foreground - its frame is only looked at (the simulator may show no PiP).
Prints "SUMMARY ..."; exit code 1 when a step missed.
"""
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from iosnav import init, shot, say, wait_for, press, page, summary, idb  # noqa: E402

init(*sys.argv[1:5])
LOOK = sys.argv[5] if len(sys.argv) > 5 else "modern"
CACHES = sys.argv[6] if len(sys.argv) > 6 else ""
# main.qml toolButtonFloating, Accessible.name on iOS - the same in both looks (origin/master and PR 6072)
PIP = "Floating Metrics (Picture in Picture)"
FIRST = "t853-pip-00.png"


def frame_saved(timeout):
    path = os.path.join(CACHES, FIRST)
    end = time.time() + timeout
    while time.time() < end:
        if os.path.exists(path):
            say("saved:", sorted(f for f in os.listdir(CACHES) if f.startswith("t853-pip-")))
            return True
        time.sleep(3)
    say(f"!! no {path} in {timeout} s")
    return False


if not wait_for("Lap", 1500, exact=True):
    say("!! home page not shown")
shot("home")

ok = press(PIP, scrolls=0) and frame_saved(180)
page("pip-first-frame", ok)
# a few more frames: the values of the fake bike change every second
time.sleep(20)
shot("home-pip-armed")
page("pip-more-frames", frame_saved(5))

say("Home button: the PiP of an iPhone starts when the app leaves the foreground")
idb("ui", "button", "HOME")
time.sleep(15)
shot("background-pip", with_tree=False)
say("look at the frame background-pip: a PiP window or none (the simulator)")
time.sleep(30)
shot("background-pip-later", with_tree=False)
sys.exit(summary(2))
