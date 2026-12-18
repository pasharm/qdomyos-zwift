"""Test only (T-1076): "Console weight in kg" (sole_elliptical_weight_kg = true in the plist) in the iOS simulator.

usage: ios_t1076.py <idb> <udid> <out_dir> <prefix> <look> <side>
  look classic|modern - the look of the run (the workflow writes ui_modern)
  side head - fix/sole-elliptical-weight-kg: the card of the setting in "Changed" ("Console weight in kg: <value>",
              settings.qml, the MouseArea of a result), a tap on it opens Sole Elliptical Options at the switch
              (settingsPane.jumpToSetting) - the switch and its hint on the screen, a frame
  side base - master: the key is unknown there (no catalog entry), "Changed" swiped to its end without that card
SUMMARY line and exit code by the library (tools/ios/iosnav.py).
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from iosnav import (init, shot, wait_for, tap, tap_at, page, summary, dismiss_alerts, tree, place, middle,  # noqa: E402
                    swipe, say, find_in, tree_empty, tap_point, gone)

init(*sys.argv[1:5])
LOOK = sys.argv[5] if len(sys.argv) > 5 else "classic"
SIDE = sys.argv[6] if len(sys.argv) > 6 else "head"
if SIDE not in ("base", "head") or LOOK not in ("classic", "modern"):
    say(f"look {LOOK!r} side {SIDE!r}: classic|modern and base|head")
    sys.exit(2)
# the menu button of the toolbar: "Main menu" in the modern look, its text "◄" in the classic one (ios_t785.py)
MENU = "◄" if LOOK == "classic" else "Main menu"
TITLE = "Console weight in kg"
HINT = "Turn on if the console shows your weight in kg."


def press_exact(label, landing):
    """Tap the element whose label is exactly this one ("Changed" - "Changed settings (N)" starts with it too)."""
    t = tree()
    for e in t:
        if isinstance(e, dict) and (e.get("AXLabel") or "") == label and place(e, t) == "on":
            x, y = middle(e)
            return tap_at(x, y, landing, what=repr(label))
    say(f"not on the screen: {label!r}")
    return False


def card(t):
    """The result card of the setting: its label is the title alone or "<title>: <value>"."""
    for e in t:
        if not isinstance(e, dict):
            continue
        text = e.get("AXLabel") or ""
        if text == TITLE or text == TITLE + ":" or text.startswith(TITLE + ": "):
            return e
    return None


def _labels(t):
    """The labels and y of the tree: the same twice after a swipe - the end of the list."""
    return [((e.get("AXLabel") or ""), round((e.get("frame") or {}).get("y", 0))) for e in t if isinstance(e, dict)]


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
if not ok:
    sys.exit(summary())
shot("01-changed")

if SIDE == "base":
    # the list swiped up to its end: the card in none of the trees
    prev, seen, end = None, [], False
    for i in range(11):
        t = tree()
        if card(t) is not None:
            seen.append(i)
        sig = _labels(t)
        if prev is not None and sig == prev and not tree_empty(t):
            end = True
            break
        prev = sig
        if i < 10:
            swipe("up")
    shot("02-end")
    say(f"master: the card in the tree at looks {seen}, the end {end}")
    page("master: the end of Changed reached", end)
    page("master: no 'Console weight in kg' card in Changed", not seen, needs="master: the end of Changed reached")
    sys.exit(summary())

label, e, t = None, None, []
for _ in range(10):
    t = tree()
    e = card(t)
    # "on" counts from y 50: below 160 the card may lie under the header and the search bar - swiped down
    if e is not None and place(e, t) == "on" and middle(e)[1] > 160:
        label = e.get("AXLabel") or ""
        break
    if e is not None and place(e, t) == "on":
        swipe("down")
        continue
    if e is not None and place(e, t) == "above":
        swipe("down")
    else:
        swipe("up")
say(f"the card of {TITLE}: {label!r}")
page("the card in Changed on the screen", label is not None)
if label is None:
    sys.exit(summary())
shot("02-card")
# the value of the plist on the card: a bool setting shows "On" (settings.qml searchValueText)
page("the card named On", label == TITLE + ": On")
x, y = middle(e)
# the jump opens Sole Elliptical Options and scrolls to the switch (settingsPane.jumpToSetting). The classic card
# shows the title and the catalog description as texts of their own, and the description begins with HINT: the
# landing is Changed closed first, then the hint (review of the scenario - else a jump that did nothing passed)
page("the card tapped", tap_point(x, y, what="the card"))
page("Changed closed", gone("Changed settings (", secs=60, exact=False), needs="the card tapped")
page("the card tapped: the switch shown", wait_for(HINT, 60), needs="Changed closed")
t = tree()
sw = find_in(t, TITLE, exact=True)
# the switch, not a text of the same name: a switch gives AXValue checked/unchecked in both looks (t850 dumps);
# checked - the true of the plist read by the page
page("the switch on the screen, on", sw is not None and place(sw, t) == "on" and sw.get("AXValue") == "checked",
     needs="the card tapped: the switch shown")
hint = next((h for h in t if isinstance(h, dict) and (h.get("AXLabel") or "").startswith(HINT)), None)
page("the hint on the screen", hint is not None and place(hint, t) == "on", needs="the card tapped: the switch shown")
if sw is not None:
    say(f"the switch element: {dict((k, v) for k, v in sw.items() if k != 'frame')}")
shot("03-switch")
sys.exit(summary())
