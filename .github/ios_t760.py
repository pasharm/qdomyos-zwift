"""Test only (T-760): the on-screen keyboard of a number field - is there a minus key.

usage: ios_t760.py <idb> <udid> <out_dir> <prefix> <case>
  case offset - Settings, Peloton Options, Conversion Offset (SettingsNumberField, signed: true): the minus is needed
       age    - Settings, General Options, Player Age (no sign): the decimal pad stays
Qt 5.15.2 maps Qt.ImhFormattedNumbersOnly to UIKeyboardTypeDecimalPad (qiostextresponder.mm v5.15.2:229-230, no
minus) and Qt.ImhPreferNumbers to UIKeyboardTypeNumbersAndPunctuation (:235-236). Base (master): offset - the
decimal pad, no minus; head (the PR): offset - the numbers and punctuation keys with the minus; age - the decimal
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
                    find_in, middle, keyboard_top)

init(*sys.argv[1:5])
CASE = sys.argv[5] if len(sys.argv) > 5 else "offset"
if CASE == "offset":
    SECTION, LABEL, WANT_MINUS = "Peloton Options", "Conversion Offset:", True
else:
    SECTION, LABEL, WANT_MINUS = "General Options", "Player Age:", False
MINUS = ("-", "−", "minus", "hyphen", "dash", "hyphen-minus")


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
    keys = [e for e in t[1:] if isinstance(e, dict) and "frame" in e and middle(e)[1] >= top]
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
