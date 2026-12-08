"""Test only (T-323): is the saved password of a password field in the accessibility tree of the iOS simulator.

usage: ios_t323.py <idb> <udid> <out_dir> <prefix> <case>
  case classic | modern - the look (the workflow sets ui_modern in the plist)
The workflow puts garmin_password = SECRET in the plist. Settings, Garmin Options: the Garmin Password field
(SettingsTextField, echoMode Password) shows dots; VoiceOver must not get the password. Qt 5.15.2 gives the field
value to accessibilityValue unmasked (quiaccessibilityelement.mm v5.15.2:109-128) - by the code the tree has
SECRET without its last character (text(0, characterCount() - 1)). The tree is read whole: describe-all gives the
elements off the screen too (tools/ios/iosnav.py), so no scroll to the field.
Every element whose any field holds a part of SECRET is printed (LEAK ...); the page "password not in the tree" is
reached only when there is none. SUMMARY line and exit code by the library.
"""
import json
import os
import sys

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from iosnav import init, shot, wait_for, tap, page, summary, dismiss_alerts, tree, say, find  # noqa: E402

init(*sys.argv[1:5])
CASE = sys.argv[5] if len(sys.argv) > 5 else "classic"
# the menu button of the toolbar: "Main menu" in the modern look; in the classic one it depends on the build -
# "◄" (run 46989057716 on 30dec68d0, ios_t785.py), "Main menu" with master merged (ios_t851.py; run 48020355042:
# "not found: '◄'") - so the one in the tree, looked up once the home page is there (below)
MENU = "Main menu"
# as the workflow writes it into the plist; a part of it is enough (the bridge cuts the last character)
SECRET = "T323SECRETXY"
PART = SECRET[:8]


def leaks(t):
    """The elements of the tree with a part of the password in any field (AXValue, AXLabel, AXHint...)."""
    found = []
    for e in t:
        if not isinstance(e, dict):
            continue
        for key, value in e.items():
            if isinstance(value, str) and PART in value:
                found.append((e.get("type"), e.get("AXLabel"), key, value, (e.get("frame") or {}).get("y")))
    return found


dismiss_alerts()
ok = wait_for("Lap", exact=True)
page("home", ok)
if ok and CASE == "classic" and find(MENU, exact=True) is None and find("◄", exact=True) is not None:
    MENU = "◄"
say(f"menu button: {MENU!r}")
ok = ok and tap(MENU, "Settings") and tap("Settings", "General Options")
page("settings", ok)
# the accordion opens; its fields are in the tree at once (on the screen or below it)
ok = ok and tap("Garmin Options", "Garmin Password", scrolls=10)
page("garmin options", ok)
if ok:
    base = shot("garmin")
    with open(base + ".ui.json", encoding="utf-8") as f:
        t = json.load(f)
    # the row of the field: the bridge makes no TextField type (quiaccessibilityelement.mm v5.15.2 has no trait of
    # a text field), and it gives an element only with a name, a value or a description
    # (quiview_accessibility.mm v5.15.2:47-50) - the empty Garmin Email field of run 45101352184 is not in the tree
    row = next((e for e in t if isinstance(e, dict) and (e.get("AXLabel") or "").startswith("Garmin Password")), None)
    if row is not None:
        y0 = row["frame"]["y"]
        for e in t:
            if isinstance(e, dict) and e is not row and abs((e.get("frame") or {}).get("y", -999) - y0) <= 40:
                say(f"ROW {e.get('type')} label={e.get('AXLabel')!r} value={e.get('AXValue')!r} "
                    f"frame={e.get('frame')}")
    found = leaks(t)
    for kind, label, key, value, y in found:
        say(f"LEAK {kind} label={label!r} {key}={value!r} y={y}")
    page("tree read (fields listed)", len(t) > 1)
    page("password not in the tree", not found)

sys.exit(summary())
