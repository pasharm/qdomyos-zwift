"""Test only (T-760): the on-screen keyboard of a number field - is there a minus key.

usage: ios_t760.py <idb> <udid> <out_dir> <prefix> <case>
  case offset - Settings, Peloton Options, Conversion Offset (SettingsNumberField, signed: true): the minus is needed
       age    - Settings, General Options, Player Age (no sign): the decimal pad stays
       ant    - Settings, Ant+ Options, ANT+ Speed Offset (signed, set Qt.ImhDigitsOnly itself on master, like four
                more fields): the minus is needed
Qt 5.15.2 maps Qt.ImhDigitsOnly to UIKeyboardTypeNumberPad (qiostextresponder.mm v5.15.2:228-229, no minus, no
point), Qt.ImhFormattedNumbersOnly to UIKeyboardTypeDecimalPad (:230-231, no minus) and Qt.ImhPreferNumbers to
UIKeyboardTypeNumbersAndPunctuation (:236-237). Base (master): offset - the decimal pad, ant - the number pad, no
minus in both; head (the PR): offset and ant - the numbers and punctuation keys with the minus; age - the decimal
pad on both sides.
No idb ui key in this scenario: it switches the simulator to the hardware keyboard for the rest of the run
(tools/ios/iosnav.py hide_keyboard, T-701 lesson 2). Every key of the keyboard is printed (KEY lines) - the labels
of the keys of the decimal pad are not known yet (the first run is the survey).
"""
import json
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from iosnav import (init, shot, wait_for, tap, tap_point, page, summary, dismiss_alerts, tree, say,  # noqa: E402
                    find_in, middle, keyboard_top, place, screen, swipe)

init(*sys.argv[1:5])
CASE = sys.argv[5] if len(sys.argv) > 5 else "offset"
if CASE == "offset":
    SECTION, LABEL, WANT_MINUS = "Peloton Options", "Conversion Offset:", True
elif CASE == "ant":
    # not Zwift Inclination Offset of Advanced Settings: in run 48029316761 its row stayed at y 1220 in the tree
    # while the page moved; the Ant+ section is short, the row is on the screen when it opens (6T: y 949 of 2340)
    SECTION, LABEL, WANT_MINUS = "Ant+ Options (only for some Android)", "ANT+ Speed Offset", True
else:
    SECTION, LABEL, WANT_MINUS = "General Options", "Player Age:", False
MINUS = ("-", "−", "minus", "hyphen", "dash", "hyphen-minus")


SWIPE_COL = 100  # the column of the row labels: x 200 lies on the fields (x 196-316), which may take the drag


ROW_LOW = 0.62  # the lowest row middle, share of the screen: in run 47001677005 the keyboard of Player Age began at
# y 583 of 874 (0.667); in run 47964506774 Player Age stopped at y 506 (0.58) - the page end, no swipe moves it


def bring_up(label, tries=8):
    """Swipe the page until the row label is on the screen above the place of the keyboard (ROW_LOW).
    The tree holds rows off the screen too: in run 47001677005 the row of Conversion Offset was found at y 1450 of
    874, the tap went below the screen and no keyboard came (T-760). A swipe that does not move the row means the
    page end: stop there, the row is then judged where it stands."""
    prev = None
    for i in range(tries + 1):
        t = tree()
        lab = find_in(t, label, exact=True)
        if lab is None:
            say(f"bring_up: {label!r} not in the tree")
            return False
        _, h = screen(t)
        y = middle(lab)[1]
        if place(lab, t) == "on" and 120 <= y <= h * ROW_LOW:
            say(f"bring_up: {label!r} at y {y:.0f} of {h:.0f}")
            return True
        if i == tries or (prev is not None and abs(y - prev) < 2):
            break
        prev = y
        if y > h * 0.35:
            swipe("up", x=SWIPE_COL, dist=min(300, max(80, y - h * 0.35)))
        else:
            swipe("down", x=SWIPE_COL, dist=min(300, max(80, h * 0.35 - y)))
    say(f"bring_up: {label!r} not brought above y {h * ROW_LOW:.0f} in {i} swipes (y {y:.0f}; page end if unmoved)")
    return False


def keyboard_keys(t, top):
    """The keys: the run of elements at the end of the tree from top - 60 down (the keyboard comes last in the tree,
    with its full-width holder a little above the keys). Rows of the page under the keyboard come earlier in the tree
    and stay out (run 47001677005: Gender, FTP value and their OK buttons were listed as keys)."""
    _, h = screen(t)
    run = []
    for e in reversed(t[1:]):
        if not isinstance(e, dict) or "frame" not in e:
            continue
        if top - 60 <= e["frame"]["y"] < h:
            run.append(e)
        else:
            break
    return run[::-1]


def field_of(t, label):
    """The field of the row: the element right of the label, its middle within 25 pt of the label's (tree of run
    43772107240: the field of Player Age is a GenericElement with an empty label and the value)."""
    lab = find_in(t, label, exact=True)
    if lab is None:
        return None
    lx, ly = middle(lab)
    best = None
    for e in t[1:]:
        if not isinstance(e, dict) or "frame" not in e or e is lab:
            continue
        x, y = middle(e)
        if x > lx and abs(y - ly) <= 25 and e.get("AXLabel") in ("", None) and e.get("type") != "Button":
            if best is None or x < middle(best)[0]:
                best = e
    return best


DIGITS = tuple("0123456789")


def keys_top(t):
    """The y of the top of the keyboard, None - no keyboard. keyboard_top() knows the keyboard by its shift / delete /
    space keys, and the decimal pad has no shift and no space (run 46997480845: age, the field tapped, "no on-screen
    keyboard 15 s"); so also 9+ digit keys in the lower half of the screen - the top of the highest of them."""
    top = keyboard_top(t)
    if top is not None:
        return top
    if not t or "frame" not in t[0]:
        return None
    h = t[0]["frame"]["height"]
    digits = [e for e in t[1:] if isinstance(e, dict) and "frame" in e and (e.get("AXLabel") or "").strip() in DIGITS
              and e["frame"]["y"] > h / 2]
    return min(e["frame"]["y"] for e in digits) if len(digits) >= 9 else None


def keys_shown(timeout=20):
    end = time.monotonic() + timeout
    while keys_top(tree()) is None:
        if time.monotonic() >= end:
            say(f"no keyboard {timeout} s (neither shift/delete/space nor 9 digit keys)")
            return False
        time.sleep(1)
    return True


dismiss_alerts()
# the first launch of a fresh install: in run 46997480845 the home page came 80 s after Allow (age) and was not there
# in 90 s (offset) - a longer wait, the walk is the same
ok = wait_for("Lap", timeout=240, exact=True)
if not ok:
    shot(f"{CASE}-no-home")
page("home", ok)
ok = ok and tap("◄", "Settings") and tap("Settings", "General Options")
page("settings", ok)
if ok and find_in(tree(), LABEL, exact=True) is None:
    # the section opens on a tap of its title; General Options may be open already
    ok = tap(SECTION, LABEL, scrolls=12)
elif ok:
    ok = tap(LABEL, LABEL, scrolls=12)
page(f"{CASE}: row {LABEL}", ok)
ok = ok and bring_up(LABEL)
page(f"{CASE}: row on the screen", ok)
field = field_of(tree(), LABEL) if ok else None
if ok:
    say(f"field: {field and {k: field.get(k) for k in ('type', 'AXLabel', 'AXValue', 'frame')}}")
ok = ok and field is not None and tap_point(*middle(field), what=f"the field of {LABEL}")
page(f"{CASE}: field tapped", ok)
if ok:
    ok = keys_shown()
    page(f"{CASE}: on-screen keyboard", ok)
elif field is None:
    shot(f"{CASE}-no-field")
base = shot(f"{CASE}-keyboard") if field is not None else None
if ok:
    with open(base + ".ui.json", encoding="utf-8") as f:
        t = json.load(f)
    top = keys_top(t)
    if top is None:
        # the keyboard went away between the wait and the frame: the frame shows what is there
        say("keyboard gone in the frame")
        page(f"{CASE}: keys listed", False)
        sys.exit(summary())
    keys = keyboard_keys(t, top)
    has_minus = False
    for e in keys:
        lab, uid = e.get("AXLabel") or "", e.get("AXUniqueId") or ""
        say(f"KEY type={e.get('type')} label={lab!r} id={uid!r} value={e.get('AXValue')!r} frame={e.get('frame')}")
        if lab.strip().lower() in MINUS or uid.strip().lower() in MINUS:
            has_minus = True
    say(f"KEYS {len(keys)} from y {top}; MINUS {'yes' if has_minus else 'no'}")
    page(f"{CASE}: keys listed", len(keys) > 0)
    if WANT_MINUS:
        page(f"{CASE}: minus key (head only - base has none, QTBUG-91455)", has_minus)
    else:
        page(f"{CASE}: no minus key (decimal pad as before)", not has_minus)

sys.exit(summary())
