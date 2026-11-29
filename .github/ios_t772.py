"""Test only (T-772): the choice of the trainer from the search status, and the "not found" bar, on iOS.

usage: ios_t772.py <idb> <udid> <out_dir> <prefix> <look>
  look modern | classic. No device (bluetooth_lastdevice_name of no device keeps the wizard closed), the Manual
  Device T772-MISSING (filter_device) is not found: the search goes on, nothing is connected.
modern: the bar "T772-MISSING not found. Choose another device?" (DeviceNotFoundSuggestion.qml) -> Not now, the bar
  gone; "Choose your equipment" on the empty home page -> the window "Select Your Gym Device" (main.qml
  popupGymMode) -> Skip; Main menu -> the status line "<status>. Select a device" -> the window -> Skip.
classic: the bar -> Choose -> the window -> Skip; the status text under the home buttons "<status>. Select a device"
  -> the window -> Skip; no "Choose your equipment" in the classic look.
SUMMARY line of its own checks; exit code 1 when one failed.
"""
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from iosnav import init, shot, tap, press, say, tree, place, wait_for, tap_at, middle, find  # noqa: E402

init(*sys.argv[1:5])
LOOK = sys.argv[5] if len(sys.argv) > 5 else "modern"
GYM = "Select Your Gym Device"
BAR = "T772-MISSING not found. Choose another device?"
BUTTON = "Choose your equipment"
SUFFIX = ". Select a device"
FAILS = []


def fail(what):
    FAILS.append(what)
    say("!! " + what)


def status_button():
    """The status as a button: its name ends with '. Select a device' (the status text before it changes)."""
    t = tree()
    for e in t:
        if isinstance(e, dict) and "frame" in e and (e.get("AXLabel") or "").endswith(SUFFIX) and place(e, t) == "on":
            return e
    return None


def window_then_skip(name):
    if not wait_for(GYM, 30, exact=True):
        fail(f"{name}: the window '{GYM}' not shown")
        shot(name + "-no-window")
        return False
    shot(name + "-window")
    if not press("Skip"):
        fail(f"{name}: no Skip in the window")
        return False
    return True


def gone(label, secs=20):
    for _ in range(secs // 2):
        if find(label, exact=True) is None:
            return True
        time.sleep(2)
    return find(label, exact=True) is None


if not wait_for("Lap", 120, exact=True):
    fail("home page not shown")
shot("home")

# the first search ends (bluetooth::finished) and the bar comes
if wait_for(BAR, 150, exact=True):
    shot("bar")
    if LOOK == "modern":
        if not press("Not now"):
            fail("bar: no Not now")
        elif not gone(BAR):
            fail("bar: still shown after Not now")
        elif find(GYM, exact=True) is not None:
            fail("bar: Not now opened the window")
        shot("bar-not-now")
    else:
        if not tap("Choose", GYM, timeout=30):
            fail("bar: Choose did not open the window")
            shot("bar-no-window")
        else:
            window_then_skip("bar-choose")
            if not gone(BAR):
                fail("bar: still shown after Choose")
else:
    fail(f"the bar '{BAR}' not shown in 150 s")
    shot("no-bar")

if LOOK == "modern":
    if press(BUTTON):
        window_then_skip("button")
    else:
        fail(f"no '{BUTTON}' on the empty home page")
        shot("no-button")
    if tap("Main menu", "Settings", timeout=30):
        e = status_button()
        shot("drawer")
        if e is None:
            fail("drawer: no status line ending with '. Select a device'")
        elif tap_at(*middle(e), GYM, what="the drawer status line", timeout=30):
            window_then_skip("drawer")
        else:
            fail("drawer: the status line did not open the window")
    else:
        fail("the menu did not open")
else:
    if find(BUTTON, exact=True) is not None:
        fail(f"'{BUTTON}' in the classic look")
    e = status_button()
    if e is None:
        fail("classic: no status text ending with '. Select a device'")
        shot("no-status")
    elif tap_at(*middle(e), GYM, what="the classic status text", timeout=30):
        window_then_skip("status")
    else:
        fail("classic: the status text did not open the window")

say(f"T-772 {LOOK}: {len(FAILS)} failed" + ("" if not FAILS else ": " + "; ".join(FAILS)))
print("SUMMARY T-772", LOOK, "failed", len(FAILS), flush=True)
sys.exit(1 if FAILS else 0)
