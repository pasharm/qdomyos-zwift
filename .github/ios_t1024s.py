"""Test only (T-1024): the two rows "iOS Live Activity Left/Right Metric (treadmill)" of General UI Options, iOS
simulator, the classic and the modern look.

usage: ios_t1024s.py <idb> <udid> <out_dir> <prefix> <look> <side>
  side head - both rows with the defaults of a treadmill (Heart Rate, Odometer), their labels whole
  side base - master: only the pair for all machines, no treadmill row of the Live Activity anywhere in the tree
  the classic look - first a video of the island too: the fake treadmill at 5 km/h (treadmill_step_speed 5, one press
  of "+"), QZ goes to the background with the default settings
  both sides - the row "Android Live Update Metric (treadmill)": its label is cut in the classic look of master
Whether a label is cut the frames show: the tree has the whole text either way, only its height is printed.
SUMMARY line and exit code by the library (tools/ios/iosnav.py).
"""
import os
import subprocess
import sys
import threading
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from iosnav import (init, shot, wait_for, page, summary, say, tree, middle, tap, swipe, bring, find_in, place,  # noqa: E402
                    screen, press, idb, _press)

init(*sys.argv[1:5])
UDID, OUT, PREFIX = sys.argv[2:5]
LOOK, SIDE = sys.argv[5:7]
if SIDE not in ("base", "head") or LOOK not in ("classic", "modern"):
    say(f"look {LOOK!r} side {SIDE!r}: classic|modern and base|head")
    sys.exit(2)
# main.qml: the name of the button is "Main menu" in the modern look, its text in the classic one
MENU = "◄" if LOOK == "classic" else "Main menu"
OLD_LEFT = "iOS Live Activity Left Metric:"
OLD_RIGHT = "iOS Live Activity Right Metric:"
LEFT = "iOS Live Activity Left Metric (treadmill):"
RIGHT = "iOS Live Activity Right Metric (treadmill):"
ANDROID = "Android Live Update Metric (treadmill):"


def health():
    """The HealthKit sheet of a new install covers the app: Don't Allow (ios_t896.py)."""
    for _ in range(3):
        t = tree()
        hit = [e for e in t if isinstance(e, dict) and (e.get("AXLabel") or "") in ("Don’t Allow", "Don't Allow")]
        if not hit:
            return
        _press(*middle(hit[0]), "Don't Allow of the Health sheet")
        time.sleep(5)


def closer(label):
    """The section is some thousand points long and a tree takes 30 s: the swipes toward the row by its y, no tree
    between them; the last screen is left to bring()."""
    t = tree()
    e = find_in(t, label, True)
    if e is None:
        say(f"closer: {label!r} not in the tree")
        return
    _, h = screen(t)
    y = middle(e)[1]
    n = max(0, min(40, int((y - h) / 300)))
    say(f"closer: {label!r} at y {y:.0f} of {h:.0f}: {n} swipes")
    for _ in range(n):
        swipe("up")


def record_start(path):
    """Start `simctl io recordVideo` (code of ios_t645.py, T-645); the process, None when it did not start in 60 s."""
    rec = subprocess.Popen(["xcrun", "simctl", "io", UDID, "recordVideo", "--codec", "h264", "--force", path],
                           stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
    lines = []

    def read():
        for line in rec.stdout:
            lines.append(line.strip())

    threading.Thread(target=read, daemon=True).start()
    t_end = time.time() + 60
    while time.time() < t_end and rec.poll() is None and not any("started" in x.lower() for x in lines):
        time.sleep(0.2)
    for line in lines:
        say("recordVideo: " + line[-200:])
    rec.lines = lines
    if not any("started" in x.lower() for x in lines):
        say("recordVideo did not start")
        rec.kill()
        return None
    return rec


def record_stop(rec):
    """recordVideo writes the file on SIGINT (ios_t537.py). True - it ended by itself, the file is whole."""
    rec.send_signal(2)
    try:
        rec.wait(timeout=60)
    except subprocess.TimeoutExpired:
        rec.kill()
        say("recordVideo did not stop")
        return False
    say("recordVideo stop: " + " | ".join(rec.lines[-3:])[-300:])
    return True


def island_video():
    """The app, the home button, the island: one video. recordVideo writes the file on SIGINT and loses some seconds of
    the end (notes/ios-simulator-ci-2026-10-22.md), so it runs longer than needed."""
    if not press("Increase Speed (km/h)"):
        return False
    if not wait_for("Speed (km/h): 5.0", 200):
        return False
    time.sleep(60)
    video = f"{OUT}/{PREFIX}-island.mov"
    rec = record_start(video)
    if rec is None:
        return False
    time.sleep(10)
    code, _, err = idb("ui", "button", "HOME")
    say("HOME button: code", code, (err or "").strip()[-300:])
    time.sleep(45)
    stopped = record_stop(rec)
    shot("island", with_tree=False)
    size = os.path.getsize(video) if os.path.exists(video) else 0
    say(f"video {video}: {size} bytes")
    r = subprocess.run(["xcrun", "simctl", "launch", UDID, os.environ["BID"]], capture_output=True, text=True,
                       errors="replace")
    say("back to QZ:", r.returncode, (r.stdout + r.stderr).strip()[-300:])
    return stopped and code == 0 and size > 50000 and wait_for("Speed (km/h): 5.0", 400)


def on_screen(t, label):
    e = find_in(t, label, True)
    if e is None or place(e, t) != "on":
        say(f"{label!r}: {'not in the tree' if e is None else place(e, t)}")
        return False
    say(f"{label!r}: on the screen, frame {e.get('frame')}")
    return True


health()
ok = wait_for("Lap", 1500, exact=True)
page("home", ok)
if ok and LOOK == "classic":
    time.sleep(10)
    page("island video", island_video())  # a missed video does not stop the settings
ok = ok and tap(MENU, "Settings") and tap("Settings", "General Options")
page("settings", ok)
ok = ok and tap("General UI Options", OLD_LEFT)
page("General UI Options open", ok)
if ok:
    row = LEFT if SIDE == "head" else OLD_RIGHT
    closer(row)
    brought = bring(row, low=0.5, tries=14)
    shot("rows")
    if not brought:
        # an old y in the tree (T-760, lesson 6): the check stays red, the frames may still show the labels
        for _ in range(5):
            swipe("up")
            shot("rows-more", with_tree=False)
    t = tree()
    page("the old pair on the page", find_in(t, OLD_LEFT, True) is not None and find_in(t, OLD_RIGHT, True) is not None)
    if SIDE == "head":
        page("both treadmill rows on the screen", brought and on_screen(t, LEFT) and on_screen(t, RIGHT))
        page("left: Heart Rate", find_in(t, LEFT + " Heart Rate") is not None)
        page("right: Odometer", find_in(t, RIGHT + " Odometer") is not None)
    else:
        page("the old right row on the screen", brought and on_screen(t, OLD_RIGHT))
        page("master: no treadmill rows", find_in(t, LEFT) is None and find_in(t, RIGHT) is None,
             needs="the old pair on the page")
    brought = bring(ANDROID, low=0.8, tries=14)
    shot("android-row")
    page("the Android row on the screen", brought and on_screen(tree(), ANDROID))

sys.exit(summary((8 if SIDE == "head" else 7) + (LOOK == "classic")))
