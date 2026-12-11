"""Test only (T-990): the top bar in the iOS simulator - the left side keeps the menu button, the right side auto
resistance and "More options" (⋮); the tile lock (and the floating metrics, where iOS supports them) moves into the
"⋮" menu.

usage: ios_t990.py <idb> <udid> <out_dir> <prefix> <look> <side>
  look classic - the classic look: the bar, the menu open - frames only (the items of a QML Menu are not in the
                 describe-all of iOS - check_emu_script menu-item-anchor)
  look modern  - the modern look: the bar, the menu (UiPopup of AbstractButtons) with Unlock tiles; Unlock tiles
                 opens the edit mode - Done on the bar, no "More options"; Done brings "More options" back
  side head    - feat/topbar-more-menu: the checks above
  side base    - master: the frame of the bar; modern - the Unlock tiles button on the bar, its Done
Base: the scenario of T-969 (side as an argument). SUMMARY line and exit code by the library (tools/ios/iosnav.py).
"""
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from iosnav import (init, shot, wait_for, tap, page, summary, dismiss_alerts, tree, place, middle,  # noqa: E402
                    say, find, gone, tap_point)

init(*sys.argv[1:5])
LOOK = sys.argv[5] if len(sys.argv) > 5 else "classic"
SIDE = sys.argv[6] if len(sys.argv) > 6 else "head"
if SIDE not in ("base", "head") or LOOK not in ("classic", "modern"):
    say(f"look {LOOK!r} side {SIDE!r}: classic|modern and base|head")
    sys.exit(2)
MORE = "More options"
LOCK = "Unlock tiles"
DONE = "Done"


def on_screen(label):
    """The element of exactly this label is on the screen (not only in the tree)."""
    t = tree()
    for e in t:
        if isinstance(e, dict) and (e.get("AXLabel") or "") == label:
            return place(e, t) == "on"
    return False


dismiss_alerts()
ok = wait_for("Lap", exact=True)
page("home", ok)
if not ok:
    sys.exit(summary())
# the bar settles (the auto resistance and lock buttons come with the device)
time.sleep(5)
shot("01-bar")

if SIDE == "base":
    if LOOK == "modern":
        lock = on_screen(LOCK)
        page("master: the Unlock tiles button on the bar", lock)
        if lock:
            ok = tap(LOCK, DONE)
            page("master: Unlock tiles -> Done", ok)
            shot("03-edit")
            if ok:
                page("master: Done -> Unlock tiles", tap(DONE, LOCK))
                shot("05-done")
    else:
        say("before classic: the bar of master - frame 01-bar")
    sys.exit(summary())

more = on_screen(MORE)
page("the '⋮' button on the bar", more)
page("no Unlock tiles button on the bar", not on_screen(LOCK))
if more:
    if LOOK == "modern":
        ok = tap(MORE, LOCK)
        page("the menu: Unlock tiles", ok)
        shot("02-menu")
        if ok:
            ok = tap(LOCK, DONE)
            page("the edit mode: Done", ok)
            shot("03-edit")
            if ok:
                page("the edit mode: no '⋮' on the bar", gone(MORE, secs=10), needs="the '⋮' button on the bar")
                ok = tap(DONE, MORE)
                page("Done: the '⋮' back", ok)
                shot("05-done")
                page("Done: no Done", gone(DONE, secs=10), needs="the edit mode: Done")
    else:
        # the classic Menu: no landing in the tree - tapped by its place, the frame shows the open menu
        e = find(MORE, exact=True)
        x, y = middle(e)
        page("the '⋮' tapped", tap_point(x, y, what=repr(MORE)))
        time.sleep(3)
        shot("02-menu")

sys.exit(summary())
