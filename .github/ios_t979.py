"""Test only (T-979): the iConsole console type bar in the iOS simulator. The simulator has no console: the head
build carries the test hook of T-979 - with t979_fake_hint=1 in the plist homeform gets the console answer (meter 01,
bike or elliptical) for t979_fake_hint_name 15 s after it starts, and from there the real path runs: the first-setup
check (log_debug_first_setup in the plist), the bar, its buttons.

usage: ios_t979.py <idb> <udid> <out_dir> <prefix> <look> <side>
look: classic or modern; side: head (the bar, its controls on the screen, Bike opens the settings page at
Toorx/iConsole Bike) or base (master: the home page, no bar). Prints a SUMMARY line; exit code 1 when a step failed.
"""
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from iosnav import find_in, gone, init, page, place, say, shot, summary, tap, tree, wait_for  # noqa: E402

init(*sys.argv[1:5])
SIDE = sys.argv[6]
TITLE = "TOORX-1234 says it is a bike or an elliptical, not a treadmill. Which one is it?"
CONTROLS = ("No data with Bike? Then try Toorx FTMS Bike.", "Bike", "Elliptical", "Not now", "Don't ask again")
# the home page with no device: Start (both looks); the tree of the home page comes in 188-1442 s on x86_64
HOME = "Start"

if SIDE == "base":
    page("home", bool(wait_for(HOME, timeout=1500, exact=True)))
    # the head shows the bar 15 s after homeform starts: 60 s more on the home page, then none of it on master
    time.sleep(60)
    shot("home")
    page("no console type bar", gone(TITLE, 10), needs="home")
    sys.exit(summary())

page("bar", bool(wait_for(TITLE, timeout=1500, exact=True)))
shot("bar")
t = tree()
for label in CONTROLS:
    e = find_in(t, label, exact=True)
    where = place(e, t) if e else "none"
    say(f"{label!r}: {where}")
    page(f"on the screen: {label}", where == "on", needs="bar")
page("Bike opens Toorx/iConsole Bike", tap("Bike", "Toorx/iConsole Bike"), needs="bar")
shot("settings")
# the landing is found anywhere in the tree: the jump must bring the row onto the screen
t = tree()
e = find_in(t, "Toorx/iConsole Bike")
where = place(e, t) if e else "none"
say(f"'Toorx/iConsole Bike' after the jump: {where}")
page("Toorx/iConsole Bike on the screen", where == "on", needs="Bike opens Toorx/iConsole Bike")
page("the bar gone on the settings page", gone(TITLE, 10), needs="Bike opens Toorx/iConsole Bike")
sys.exit(summary())
