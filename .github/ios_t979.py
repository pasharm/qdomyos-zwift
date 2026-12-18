"""Test only (T-1070, on the harness of T-979): the console type bar of a Matrix bike connected as a treadmill in the
iOS simulator. The simulator has no Bluetooth device: the head build carries the test hook of T-979 - with
t979_fake_hint=3 in the plist homeform gets the hint of horizontreadmill (kind 3, a CTM... console that sends only
bike data) for t979_fake_hint_name 15 s after it starts, and from there the real path runs: the first-setup check
(log_debug_first_setup in the plist), the bar, its buttons.

usage: ios_t979.py <idb> <udid> <out_dir> <prefix> <look> <side>
look: classic or modern; side: head (the bar, its controls on the screen, no iConsole tip, Open settings opens the
settings page at FTMS Bike). Prints a SUMMARY line; exit code 1 when a step failed.
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from iosnav import find_in, gone, init, page, place, say, shot, summary, tap, tree, wait_for  # noqa: E402

init(*sys.argv[1:5])
SIDE = sys.argv[6]
NAME = "CTM550TESTSIM01"
TITLE = f"{NAME} sends bike data, not treadmill data. If it is a bike, choose it in FTMS Bike."
CONTROLS = ("Open settings", "Not now", "Don't ask again")
# the iConsole lines of the bar (ConsoleTypeHint.qml, kinds 1 and 2) must not come with kind 3
NOT_SHOWN = ("Bike", "Elliptical", "Try JLL IC400 Bike.", "Try JLL IC400 Bike, then Toorx FTMS Bike.",
             "No data with Bike? Then try Toorx FTMS Bike.")
# settings.qml:6713 - the label over the FTMS Bike list
LANDING = "FTMS Bike:"

if SIDE != "head":
    say(f"side {SIDE!r}: only head is scripted for T-1070")
    page("side head", False)
    sys.exit(summary())

page("bar", bool(wait_for(TITLE, timeout=1500, exact=True)))
shot("bar")
t = tree()
for label in CONTROLS:
    e = find_in(t, label, exact=True)
    where = place(e, t) if e else "none"
    say(f"{label!r}: {where}")
    page(f"on the screen: {label}", where == "on", needs="bar")
for label in NOT_SHOWN:
    e = find_in(t, label, exact=True)
    where = place(e, t) if e else "none"
    say(f"{label!r} (must not be on the screen): {where}")
    page(f"not on the screen: {label}", where != "on", needs="bar")
page("Open settings opens FTMS Bike", tap("Open settings", LANDING), needs="bar")
shot("settings")
# the landing is found anywhere in the tree: the jump must bring the row onto the screen
t = tree()
e = find_in(t, LANDING, exact=True)
where = place(e, t) if e else "none"
say(f"{LANDING!r} after the jump: {where}")
page("FTMS Bike on the screen", where == "on", needs="Open settings opens FTMS Bike")
page("the bar gone on the settings page", gone(TITLE, 10), needs="Open settings opens FTMS Bike")
sys.exit(summary())
