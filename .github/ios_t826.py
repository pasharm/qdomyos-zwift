"""Test only (T-826): the lists of metrics of the iOS Live Activity show translated names in the iOS simulator.

usage: ios_t826.py <idb> <udid> <out_dir> <prefix> <case>
  case classic - the classic look: Settings, the header button opens the search bar, "Geändert" (Changed)
  case modern  - the modern look: Settings, "Geändert" on the page at once
German UI (app_language=de in the plist); saved English names as every old install has them:
ios_live_activity_compact_leading_metric=Speed, ios_live_activity_compact_trailing_metric=Cadence (both differ from
the defaults Heart Rate / Watt, so both are in "Changed"). Checks: the result cards name the values in German
("<title>: Geschwindigkeit", "<title>: Trittfrequenz", searchValueText of settings.qml), a tap on the left card
lands on its row, and the box there shows "Geschwindigkeit". Frames: the cards, the row. SUMMARY line and exit code
by the library (tools/ios/iosnav.py).
"""
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from iosnav import (init, shot, wait_for, tap, tap_at, page, summary, dismiss_alerts, tree, place, middle,  # noqa: E402
                    swipe, say, find, press)

init(*sys.argv[1:5])
CASE = sys.argv[5] if len(sys.argv) > 5 else "classic"
# the menu button of the toolbar: its text "◄" in the classic look, "Hauptmenü" (Main menu) in the modern one
MENU = "◄" if CASE == "classic" else "Hauptmenü"
HOME = "Runde"  # Lap
SETTINGS = "Einstellungen"
SET_PAGE = "Allgemeine Optionen"  # General Options
SEARCH = "Einstellungen suchen"  # Search settings (main.qml header)
CHANGED = "Geändert"
CHANGED_TITLE = "Geänderte Einstellungen ("
LEFT = "iOS Live Activity Linke Metrik"
RIGHT = "iOS Live Activity Rechte Metrik"
SPEED = "Geschwindigkeit"
CADENCE = "Trittfrequenz"



def press_exact(label, landing):
    """Tap the element whose label is exactly this one ("Geändert" - the title of the list starts alike)."""
    t = tree()
    for e in t:
        if isinstance(e, dict) and (e.get("AXLabel") or "") == label and place(e, t) == "on":
            x, y = middle(e)
            return tap_at(x, y, landing, what=repr(label))
    say(f"not on the screen: {label!r}")
    return False


def card(t, title):
    """The result card of the setting: its label is the title (with or without ':') and maybe ': <value>'."""
    for e in t:
        if not isinstance(e, dict):
            continue
        text = e.get("AXLabel") or ""
        if text.startswith(title):
            return e
    return None


def card_on_screen(title):
    """The card brought onto the screen by swipes: its element or None."""
    for _ in range(10):
        t = tree()
        e = card(t, title)
        if e is not None and place(e, t) == "on":
            return e
        swipe("down" if e is not None and place(e, t) == "above" else "up")
    return None


dismiss_alerts()
ok = wait_for(HOME, exact=True)
page("home", ok)
ok = ok and tap(MENU, SETTINGS) and tap(SETTINGS, SET_PAGE)
page("settings", ok)
if ok:
    if CASE == "classic" or not wait_for(CHANGED, timeout=15, exact=True):
        ok = tap(SEARCH, CHANGED)
    ok = ok and press_exact(CHANGED, CHANGED_TITLE)
    page("changed", ok)

left = None
if ok:
    for title, want in ((LEFT, SPEED), (RIGHT, CADENCE)):
        e = card_on_screen(title)
        label = (e.get("AXLabel") or "") if e is not None else None
        say(f"the card of {title}: {label!r}")
        page(f"card {title} on the screen", e is not None)
        if e is not None:
            shot("changed-" + ("left" if title == LEFT else "right"))
            page(f"card {title} names the value {want!r}", label.endswith(want))
            page(f"card {title} without the English name", not label.endswith(("Speed", "Cadence")))
            if title == LEFT:
                left = label
if left:
    # the card opens the setting on its page: the box shows the saved value translated
    # landing: the label of the row on the page, exact (the card starts with it too; the hint is the card's
    # description in the classic look - on the screen before the tap)
    ok = press(left) and wait_for(LEFT + ":", timeout=30, exact=True)
    page("the row of the left metric", ok)
    if ok:
        box = wait_for(SPEED, timeout=30, exact=True)
        e = find(SPEED, exact=True)
        page(f"the box shows {SPEED!r} on the screen", box and e is not None and place(e, tree()) == "on")
        page("no box with the English 'Speed'", find("Speed", exact=True) is None)
        shot("row-left")

sys.exit(summary())
