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

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from iosnav import (init, shot, wait_for, tap, tap_point, page, summary, dismiss_alerts, tree, say,  # noqa: E402
                    find_in, middle, keyboard_top, keyboard_shown)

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


dismiss_alerts()
ok = wait_for("Lap", exact=True)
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
ok = ok and keyboard_shown(f"{CASE}: on-screen keyboard")
if ok:
    page(f"{CASE}: on-screen keyboard", True)
    base = shot(f"{CASE}-keyboard")
    with open(base + ".ui.json", encoding="utf-8") as f:
        t = json.load(f)
    top = keyboard_top(t)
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
