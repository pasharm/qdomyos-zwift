#!/usr/bin/env python3
# emu-lib: tools/emu/modal_bg.py sha 5cc9c1d65a3d - edit there, then tools/emu/sync.py (T-505)
# Test only (T-1074): what a screen reader can still reach under an open modal window.
# Qt 5.15 leaves the items under a modal Popup in the accessibility tree (QTBUG-140200, fixed only
# in Qt 6.11/6.12): TalkBack focuses them by touch and double tap presses them through the
# accessibility action - past the modality (T-1069: the calendar of the workouts history open, a
# double tap opened the workout under it). One file for every emu branch, delivered by
# tools/emu/sync.py as .github/modal_bg.py next to uifind.py.
#
#   modal_bg.py dump.xml 'regex' [--header] [--json]
#       'regex' - the whole text or content-desc of a node inside the open window (as uifind.py);
#       the window is the top-level QML layer that holds it (uifind.Screen: header, page, over).
#       Prints a line per node outside that layer that the user can act on (clickable,
#       long-clickable, checkable) or that TalkBack stops on (focusable with a name):
#           <kind> <layer> <bounds> <name>
#       kind: "action" - can be pressed; "text" - read only. Exit 0 - none; 1 - action nodes
#       (findings); 2 - no node matches the regex or the match is in two layers (the window is not
#       known - the run proves nothing; also a bad regex, a broken dump, an unknown --flag); 4 - only
#       text nodes.
#       --header counts the app header of main.qml too: by default its nodes are listed with the
#       layer "header" but do not change the exit code - in master nothing hides the header under
#       a window (PR 4645 adds window.modalOpen for it).
#       --json - the same as a JSON list of {kind, layer, bounds, name}.
#       The match in the ONLY top-level layer of the dump - exit 0: the tree holds the window alone (a
#       build with the modality of T-265 in main.cpp), so nothing is under it. The regex must then name a
#       control of the window only: a label of the page would pass too, when no window opened (T-265).
# Not counted: Android containers around Qt's view, nodes of zero size, nodes of the window itself.
# Limit: the window is ONE top-level layer, every other layer is "under" it - the dump does not tell the
# drawing order (uifind.py). A window made of two layers (a card whose buttons come as a layer of their own,
# fixtures/card-before-page.xml) or a non-modal popup or toast opened over the modal one would be listed
# as under it: read such a finding on the frame. A card under a menu over it is a true finding (Qt blocks
# the touch, TalkBack presses it).
# No regular expressions in the logic beyond the label match of uifind (FLAGS), to read easily.
import json
import os
import re
import sys
import xml.etree.ElementTree as ET

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import uifind  # noqa: E402


def _flag(n, k):
    return n.get(k) == "true"


def leaks(root, pattern):
    """(window layer or None, why, [(kind, layer, bounds, name)])"""
    sc = uifind.Screen(root)
    rx = re.compile(pattern, uifind.FLAGS)
    hits = [n for n in sc.nodes if n in sc.top_of and rx.fullmatch(uifind.label_of(n) or "")]
    if not hits:
        return None, "no node named %r in the QML window" % pattern, []
    tops = {sc.top_of[n] for n in hits}
    if len(tops) > 1:
        return None, "%r is in %d layers - the window is not known" % (pattern, len(tops)), []
    win = tops.pop()
    if set(sc.top_of.values()) == {win}:
        # the only top-level layer: the app's own modality (T-265, main.cpp reachableChildren) gives
        # TalkBack the open window alone, nothing under it; uifind names that one layer "page"
        return win, "", []
    if sc.layer.get(win) in ("page", "header"):
        return None, "%r is in the %s layer, not in a window over it" % (pattern, sc.layer[win]), []
    out = []
    for n in sc.nodes:
        t = sc.top_of.get(n)
        if t is None or t is win:
            continue
        r = uifind.parse_bounds(n.get("bounds"))
        if uifind.empty(r):
            continue
        name = uifind.label_of(n)
        if _flag(n, "clickable") or _flag(n, "long-clickable") or _flag(n, "checkable"):
            kind = "action"
        elif _flag(n, "focusable") and name:
            kind = "text"
        else:
            continue
        out.append((kind, sc.layer.get(t, "?"), n.get("bounds"), name))
    return win, "", out


USAGE = "usage: modal_bg.py dump.xml 'regex' [--header] [--json]"


def main(argv):
    args = [a for a in argv if not a.startswith("--")]
    flags = [a for a in argv if a.startswith("--")]
    bad = [a for a in flags if a not in ("--header", "--json")]
    if len(args) != 2 or bad:
        print(USAGE + (" - unknown %s" % " ".join(bad) if bad else ""), file=sys.stderr)
        return 2
    header = "--header" in argv
    try:
        re.compile(args[1], uifind.FLAGS)
        root = ET.parse(args[0]).getroot()
    except (re.error, ET.ParseError, OSError) as e:
        print("%s: %s" % (type(e).__name__, e), file=sys.stderr)
        return 2
    win, why, found = leaks(root, args[1])
    if win is None:
        print(why, file=sys.stderr)
        return 2
    if "--json" in argv:
        print(json.dumps([dict(kind=k, layer=l, bounds=b, name=nm) for k, l, b, nm in found],
                         ensure_ascii=False))
    else:
        for k, l, b, nm in found:
            print(k, l, b, nm)
    counted = [f for f in found if header or f[1] != "header"]
    if any(f[0] == "action" for f in counted):
        return 1
    return 4 if counted else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
