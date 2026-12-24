"""Test only (T-1162): the bar about an FTMS machine QZ does not know, in the iOS simulator. The simulator has no
machine: the build carries the test hook of T-1162 - with t1162_fake_hint=<kind> in the plist homeform gets the hint
for t1162_fake_hint_name 15 s after it starts, and from there the real path runs: the first-setup check
(log_debug_first_setup in the plist), the bar, its buttons.

usage: ios_t1162.py <idb> <udid> <out_dir> <prefix> <look>
look: classic - kind 4 (nothing connected), Bike; modern - kind 5 (connected, no data), Rower.
Prints a SUMMARY line; exit code 1 when a step failed.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from iosnav import find_in, gone, init, page, place, say, shot, summary, tap, tree, wait_for  # noqa: E402

init(*sys.argv[1:5])
if sys.argv[5] == "classic":
    TITLE = "QZ found TITAN-1234 but doesn't know it. What is it?"
    BUTTON, SETTING = "Bike", "FTMS Bike:"
else:
    TITLE = "TITAN-1234 is connected but sends no data. If you are already exercising, what is it?"
    BUTTON, SETTING = "Rower", "FTMS Rower:"
CONTROLS = ("Your choice opens the setting to turn on. QZ changes nothing by itself.",
            "Bike", "Treadmill", "Rower", "Elliptical", "Help", "Not now", "Don't ask again")
OPENS = f"{BUTTON} opens {SETTING}"

# the tree of the home page comes in 188-1442 s on x86_64
page("bar", bool(wait_for(TITLE, timeout=1500, exact=True)))
shot("bar")
t = tree()
for label in CONTROLS:
    e = find_in(t, label, exact=True)
    where = place(e, t) if e else "none"
    say(f"{label!r}: {where} {e.get('frame') if e else ''}")
    page(f"on the screen: {label}", where == "on", needs="bar")
page("no ? button under the bar", gone("Contact QZ support", 10), needs="bar")
page(OPENS, tap(BUTTON, SETTING), needs="bar")
shot("settings")
# the landing is found anywhere in the tree: the jump must bring the row onto the screen
t = tree()
e = find_in(t, SETTING)
where = place(e, t) if e else "none"
say(f"{SETTING!r} after the jump: {where}")
page(f"{SETTING} on the screen", where == "on", needs=OPENS)
page("the bar gone on the settings page", gone(TITLE, 10), needs=OPENS)
sys.exit(summary())
