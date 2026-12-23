"""Test only (T-1024): what the compact Live Activity (Dynamic Island) shows for a treadmill, iOS simulator.

usage: ios_t1024.py <idb> <udid> <out_dir> <prefix>   prefix: <base|head>-<case>, the case only sets the plist keys
  The fake treadmill runs at 5 km/h (treadmill_step_speed 5: one press of "+"). QZ goes to the background twice: before
  0.5 km (360 s after the press) and after it (before 1.5 km, 1080 s), and the frames show the island. The case
  "miles" runs at 5 mph (a step of 8.0467 km/h: 0.5 mi at the same 360 s) and goes to the background once. The case
  "default" is the last one and ends on the lock screen: a locked simulator is no start for another case.
  The island itself is judged by the frames; QZ asleep in the background may leave old numbers there, so compare them
  with the seconds since the press at HOME. The walk checks that QZ is the same process and that an activity is alive.
SUMMARY line and exit code by the library (tools/ios/iosnav.py).
"""
import os
import subprocess
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from iosnav import (init, shot, wait_for, page, summary, say, tree, middle, press, idb, app_shown, _press)  # noqa: E402

UDID, PREFIX = sys.argv[2], sys.argv[4]
BID = os.environ["BID"]
MILES = PREFIX.endswith("-miles")
UNIT = "mi" if MILES else "km"
PLUS = f"Increase Speed ({UNIT}/h)"
RUNNING = f"Speed ({UNIT}/h): 5.0"
HALF_KM = 360  # s at 5 km/h: the rounded odometer goes from 0 to 1
ONE_AND_HALF_KM = 1080  # s: from 1 to 2
frames = {}  # visit -> local time of its last island frame, as "log show" writes it


def health():
    """The HealthKit sheet of a new install covers the app: Don't Allow (ios_t896.py)."""
    for _ in range(3):
        t = tree()
        hit = [e for e in t if isinstance(e, dict) and (e.get("AXLabel") or "") in ("Don’t Allow", "Don't Allow")]
        if not hit:
            return
        _press(*middle(hit[0]), "Don't Allow of the Health sheet")
        time.sleep(5)


def simctl(*args):
    try:
        r = subprocess.run(["xcrun", "simctl", *args], capture_output=True, text=True, errors="replace", timeout=900)
    except subprocess.TimeoutExpired:
        return 124, "", "no answer in 900 s"
    return r.returncode, r.stdout, r.stderr


def qz_pid():
    """The pid of QZ, "" when it does not run ("launchctl list": pid, status, label "UIKitApplication:<id>[...]"; "-" -
    no process). The id with the bracket: the id of the widget starts with the id of QZ."""
    for line in simctl("spawn", UDID, "launchctl", "list")[1].splitlines():
        words = line.split()
        if len(words) >= 3 and words[2].startswith(f"UIKitApplication:{BID}[") and words[0].isdigit():
            return words[0]
    return ""


def to_background(name, low, high):
    """The home button: the island shows the activity of an app in the background. No tree right before it: a tree of
    the home page takes 36-95 s, the distance runs on, and a main thread busy for 10 s ends the activity."""
    time.sleep(10)
    shot(name + "-qz", with_tree=False)
    before = time.time() - pressed
    code, _, err = idb("ui", "button", "HOME")
    after = time.time() - pressed
    say(f"HOME button: code {code}, {before:.0f}-{after:.0f} s after the press of +", (err or "").strip()[-300:])
    time.sleep(5)
    shot(name + "-island", with_tree=False)
    time.sleep(5)
    shot(name + "-island-2", with_tree=False)
    frames[name] = time.strftime("%Y-%m-%d %H:%M:%S")
    # by the last frame, not by HOME: 0.5 km may pass between them
    last = time.time() - pressed
    say(f"island frames until {last:.0f} s after the press")
    page(name + " distance", low < before and last < high)
    page(name + " same process", bool(pid) and qz_pid() == pid)
    t = tree()
    say(name, "labels in the background:", [e.get("AXLabel") for e in t if isinstance(e, dict) and e.get("AXLabel")])
    page(name, code == 0 and len(t) > 0 and not app_shown(t))


def activity_alive(lines, moment):
    """The last start or end of an activity before the moment is a start (lines of "log show --style compact")."""
    alive = False
    for line in lines:
        if line[:19] > moment:
            break
        if "] Creating activity: " in line:
            alive = True
        elif "] Ending activity: " in line:
            alive = False
    return alive


def main():
    global pressed, pid
    init(*sys.argv[1:5])
    health()
    if not page("home", wait_for(PLUS, 1500)):
        return summary()
    time.sleep(10)
    if not press(PLUS):
        page("speed 5", False)
        return summary()
    pressed = time.time()
    if not page("speed 5", wait_for(RUNNING, 200)):
        return summary()
    pid = qz_pid()
    say("pid of QZ:", pid or "none")
    to_background("near", 30, HALF_KM)
    if not MILES:
        code, out, err = simctl("launch", UDID, BID)
        say("back to QZ:", code, (out + err).strip()[-300:])
        # not "+": a QZ started anew has it too, at speed 0
        page("back in QZ", wait_for(RUNNING, 400))
        time.sleep(max(0, HALF_KM + 60 - (time.time() - pressed)))
        to_background("far", HALF_KM + 30, ONE_AND_HALF_KM)
    if PREFIX.endswith("-default"):
        for _ in range(2):  # off, then on again: the lock screen
            code, _, err = idb("ui", "button", "LOCK")
            say("LOCK button: code", code, (err or "").strip()[-300:])
            time.sleep(6)
        shot("lock-screen", with_tree=False)
    code, out, err = simctl("spawn", UDID, "log", "show", "--last", "60m", "--style", "compact", "--predicate",
                            "process CONTAINS[c] 'qdomyos' AND eventMessage CONTAINS 'activity: '")
    say("log show: code", code, err.strip()[-300:])
    log = [x for x in out.splitlines() if pid and f"[{pid}:" in x]
    for x in log:
        if "] Creating activity: " in x or "] Ending activity: " in x:
            say("syslog", x[:200])
    for name, moment in frames.items():
        page(name + " activity alive", activity_alive(log, moment))
    return summary(6 if MILES else 11)


if __name__ == "__main__":
    sys.exit(main())
