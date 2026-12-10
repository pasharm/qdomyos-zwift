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
                    swipe, say, _signature)

init(*sys.argv[1:5])
LOOK = sys.argv[5] if len(sys.argv) > 5 else "classic"
SIDE = sys.argv[6] if len(sys.argv) > 6 else "head"
if SIDE not in ("base", "head"):
    say(f"side {SIDE!r}: base or head")
    sys.exit(2)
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

# the whole list, top to bottom: the labels of the two cards, a frame with each on the screen. The tree of Qt on
# iOS has the elements off the screen too (iosnav place(): "below"), so a card anywhere in any tree counts for
# "it is there" (any_new), and the end of the list is the signature with the positions (iosnav survey()), not
# the labels alone; an empty tree is no end
seen = {OLD: None, NEW: None}
any_new = None
ended = False
if ok:
    prev = None
    for _ in range(25):
        t = tree()
        for e in t:
            if not isinstance(e, dict):
                continue
            text = e.get("AXLabel") or ""
            if any_new is None and is_card(text, NEW):
                any_new = text
            for title in (OLD, NEW):
                if seen[title] is None and is_card(text, title) and place(e, t) == "on":
                    seen[title] = text
                    shot("changed-" + ("new" if title == NEW else "old"))
        if SIDE != "base" and all(seen.values()):
            break
        sig = _signature(t) if isinstance(t, list) and len(t) > 1 else None
        if prev and sig == prev:
            ended = True  # the end of the list: a swipe moved nothing
            break
        prev = sig
        swipe("up")
    say(f"the card of {OLD!r}: {seen[OLD]!r}; the card of {NEW!r}: {seen[NEW]!r}; in a tree at all: {any_new!r};"
        f" the end of the list reached: {ended}")
    page("old card: Date Time", seen[OLD] is not None and seen[OLD].endswith(": Date Time"))
    if SIDE == "base":
        # an absence counts only with the old card seen and the list scrolled to its end (iosnav page, needs)
        page("master: no treadmill card", ended and any_new is None, needs="old card: Date Time")
    else:
        page("treadmill card: Speed", seen[NEW] is not None and seen[NEW].endswith(": Speed"))

sys.exit(summary())
