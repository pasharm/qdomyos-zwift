"""Test only (T-969): the new setting "Android Live Update Metric (treadmill)" in the iOS simulator - its result
card in "Changed" in the classic and the modern look (the row of the page is the same ValueComboBox row as the
old setting above it; the card is what the search shows of it, with its description).

usage: ios_t969.py <idb> <udid> <out_dir> <prefix> <look> <side>
  look classic - Settings, the header button opens the search bar, "Changed"
  look modern  - Settings, "Changed" on the page at once
  side head    - t969-treadmill-chip: the card "Android Live Update Metric (treadmill): <value>" (the plist has
                 android_live_update_chip_metric_treadmill = Speed) and the card of the old setting (Date Time)
  side base    - master: only the card of the old setting - master does not know the treadmill key
Base: notes/emu/t785-46416121512/ios_t785.py (run 46416121512). SUMMARY line and exit code by the library
(tools/ios/iosnav.py).
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from iosnav import (init, shot, wait_for, tap, tap_at, page, summary, dismiss_alerts, tree, place, middle,  # noqa: E402
                    swipe, say)

init(*sys.argv[1:5])
LOOK = sys.argv[5] if len(sys.argv) > 5 else "classic"
SIDE = sys.argv[6] if len(sys.argv) > 6 else "head"
# the menu button of the toolbar: "Main menu" in the modern look, its text "◄" in the classic one
MENU = "◄" if LOOK == "classic" else "Main menu"
OLD = "Android Live Update Metric"
NEW = "Android Live Update Metric (treadmill)"


def press_exact(label, landing):
    """Tap the element whose label is exactly this one ("Changed" - "Changed settings (N)" starts with it too)."""
    t = tree()
    for e in t:
        if isinstance(e, dict) and (e.get("AXLabel") or "") == label and place(e, t) == "on":
            x, y = middle(e)
            return tap_at(x, y, landing, what=repr(label))
    say(f"not on the screen: {label!r}")
    return False


def is_card(text, title):
    """The result card of a setting: its label is the title alone or "<title>: <value>" ("(treadmill)" keeps the
    two titles apart: "Android Live Update Metric (treadmill): ..." does not start with "Android Live Update
    Metric: ")."""
    return text == title or text == title + ":" or text.startswith(title + ": ") or text.startswith(title + ":: ")


def labels(t):
    return [e.get("AXLabel") or "" for e in t if isinstance(e, dict)]


dismiss_alerts()
ok = wait_for("Lap", exact=True)
page("home", ok)
ok = ok and tap(MENU, "Settings") and tap("Settings", "General Options")
page("settings", ok)
if ok:
    if LOOK == "classic" or not wait_for("Changed", timeout=15, exact=True):
        ok = tap("Search settings", "Changed")
    ok = ok and press_exact("Changed", "Changed settings (")
    page("changed", ok)

# the whole list, top to bottom: the labels of the two cards wherever they are, a frame with each on the screen
seen = {OLD: None, NEW: None}
if ok:
    last = None
    for _ in range(12):
        t = tree()
        for e in t:
            if not isinstance(e, dict):
                continue
            text = e.get("AXLabel") or ""
            for title in (OLD, NEW):
                if seen[title] is None and is_card(text, title) and place(e, t) == "on":
                    seen[title] = text
                    shot("changed-" + ("new" if title == NEW else "old"))
        if all(seen.values()):
            break
        sig = labels(t)
        if sig == last:
            break  # the end of the list: a swipe moved nothing
        last = sig
        swipe("up")
    say(f"the card of {OLD!r}: {seen[OLD]!r}; the card of {NEW!r}: {seen[NEW]!r}")
    page("old card: Date Time", seen[OLD] is not None and seen[OLD].endswith(": Date Time"))
    if SIDE == "base":
        page("master: no treadmill card", seen[NEW] is None)
    else:
        page("treadmill card: Speed", seen[NEW] is not None and seen[NEW].endswith(": Speed"))

sys.exit(summary())
