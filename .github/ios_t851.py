"""Test only (T-851): measure in the iOS simulator what the VoiceOver report of 07.12 (PR 4645, TestFlight 2.22
(1766) = the commit of this branch) is about. No VoiceOver here: what VoiceOver gets - the order and the objects of
the elements, its notifications, the answers of the element to its gestures - comes from .github/t851_probe.m in the
app (request file <app data>/tmp/t851_req.txt, lines A11Y* on the stderr file of the app).

usage: ios_t851.py <idb> <udid> <out_dir> <prefix> <look> <app data dir> <stderr file of the app>

Parts, in both looks (the look of the tester is not known):
  health  - the HealthKit sheet at the start ("Santé" of the report): is it there, does it go away by itself, what
            the app did about it (A11YHK / A11YVC lines); then "Don't Allow" so that the walk can go on
  summary - Stop after some seconds of the fake bike, the summary page (ChartJsTest.qml): the elements of the tree
            and the views - is the WKWebView with the statistics and the charts in the tree of VoiceOver at all
  scroll  - Settings, "General Options" expanded: the order of the elements, how many are off the screen; the
            three-finger scroll on a row and on the "Back" of the toolbar (focus there after a jump to the top)
  combo   - the Gender list opened and closed: the notifications in between (ScreenChanged sends VoiceOver to the
            top of the screen) and whether the element objects are the same after it (a new object = the focus of
            VoiceOver lost)
  field   - Nickname: the double tap of VoiceOver (accessibilityActivate) and a tap in the middle of its frame - does
            the keyboard come, which responder; Player Age with the keyboard up - the shift of the view by the
            keyboard against the frames of the elements
"MEASURE <prefix> <part> ..." lines are the results (no pass or fail: this is a measurement). The pages of the walk
(could it get there) give the SUMMARY line and the exit code (tools/ios/iosnav.py).
"""
import json
import os
import re
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import iosnav  # noqa: E402
from iosnav import (init, shot, wait_for, tap, page, summary, say, tree, middle, place, press,  # noqa: E402
                    keyboard_top, home, qt_dialog, tap_point, screen, swipe, _press)

init(*sys.argv[1:5])
PREFIX = sys.argv[4]
LOOK = sys.argv[5]
DATA = sys.argv[6]
STDERR = sys.argv[7]
# main.qml 1777 of this commit: "Main menu" on the home page, "Back" on a pushed page - both looks
MENU = "Main menu"
BACK = "Back"
HOME = "Lap"
# settings.qml of this commit: the title of the section (3857), the rows (Accessible.name)
SECTION = "General Options"
# the fields have a Label left of them with the same words and a colon ("Nickname:", dumps of t710): the names of
# the fields carry ": " - the space tells them apart for the library (its labels come from Qt as they are); idb may
# trim the end of an empty field ("Nickname: " -> "Nickname:"), so taps find the field by its type (field_on)
ROW = "App Language: "  # 3878: qsTr("App Language:") + " " + displayText; the Label - "App Language:"
GENDER = "Gender: "     # 4108; the Label - "Gender:"
AGE = "Player Age: "    # 4061; the Label - "Player Age:"
NICK = "Nickname: "     # 4246 - the empty nickname of the tester: "Nickname: "; the Label - "Nickname:"
# the HealthKit sheet of iOS: its labels (any of them)
HK_SIGNS = ("Health Access", "Turn On All", "Don’t Allow", "Don't Allow")
ANSWER_WAIT = 90
FAKE_BIKE = 40


def probe_lines(kind=None):
    try:
        with open(STDERR, encoding="utf-8", errors="replace") as f:
            lines = [line.rstrip("\n") for line in f if line.startswith("A11Y")]
    except OSError:
        return []
    return [x for x in lines if kind is None or x.startswith(kind + " ")]


def ask(command):
    """Write the command for the library and wait for its A11YDONE line; the new A11Y lines (or None)."""
    before = len(probe_lines())
    done = len([x for x in probe_lines("A11YDONE") if " loaded" not in x])
    tmp = os.path.join(DATA, "tmp")
    os.makedirs(tmp, exist_ok=True)
    # written aside and renamed: the library polls every second and must never read a half-written request
    with open(os.path.join(tmp, "t851_req.part"), "w", encoding="utf-8") as f:
        f.write(command)
    os.replace(os.path.join(tmp, "t851_req.part"), os.path.join(tmp, "t851_req.txt"))
    end = time.time() + ANSWER_WAIT
    while time.time() < end:
        if len([x for x in probe_lines("A11YDONE") if " loaded" not in x]) > done:
            return probe_lines()[before:]
        time.sleep(1)
    say(f"!! no answer of the library in {ANSWER_WAIT} s: {command!r}")
    return None


def measure(part, *words):
    print("MEASURE", PREFIX, part, *words, flush=True)


def elems(lines, tag):
    """(ptr, y, label) of the A11YELEM lines of a dump."""
    out = []
    for x in lines or []:
        m = re.match(r"A11YELEM \S+ (\S+) (\d+) (\S+) y=(-?[0-9.]+) h=\S+ traits=\S+ label='(.*)'$", x)
        if m and m.group(1) == tag:
            out.append((m.group(3), float(m.group(4)), m.group(5)))
    return out


def notifications(lines):
    return [x for x in lines or [] if x.startswith("A11YNOTIFY ")]


def count(lines, name):
    return sum(1 for x in notifications(lines) if f" {name} " in x)


def field_in(t, name):
    """The element of the field, not its Label "Name:" (a StaticText in the classic look, a GenericElement in the
    modern one - dumps of runs 45101352184, 45038450598): a label starting with the name and its space ("Player Age:
    31") first; none (an empty field, its end trimmed by idb to "Nickname:") - the last of the elements with the
    trimmed name, as the Label stands before the field in the row (settings.qml 4231)."""
    items = [e for e in t if isinstance(e, dict)]
    for e in items:
        if (e.get("AXLabel") or "").startswith(name) and (e.get("AXLabel") or "") != name.rstrip():
            return e
    same = [e for e in items if (e.get("AXLabel") or "") == name.rstrip()]
    return same[-1] if len(same) > 1 else None


def field_on(name, scrolls=6):
    """Tap the middle of the field as a finger (and VoiceOver with no press action) does; the page is swiped to bring
    it onto the screen first when needed. True - tapped."""
    for _ in range(scrolls + 1):
        t = tree()
        e = field_in(t, name)
        if e is None:
            say(f"no field {name!r} in the tree")
            return False
        where = place(e, t)
        if where == "on":
            kb = keyboard_top(t)
            if kb is not None and middle(e)[1] >= kb:
                say(f"field {name!r} under the keyboard (y {middle(e)[1]:.0f}, keyboard {kb:.0f}) - not tapped")
                return False
            _press(*middle(e), f"field {name!r}")
            return True
        if where not in ("above", "below"):
            break
        say(f"field {name!r} {where} the screen (y {middle(e)[1]:.0f}): swipe")
        swipe("up" if where == "below" else "down")
        time.sleep(3)
    say(f"field {name!r} not brought onto the screen")
    return False


# ---------- health ----------

def hk_on(t):
    return any(isinstance(e, dict) and (e.get("AXLabel") or "") in HK_SIGNS for e in t)


def health():
    t = tree()
    first = hk_on(t)
    shot("start")
    say("A11YHK / A11YVC so far:")
    for x in probe_lines("A11YHK") + probe_lines("A11YVC"):
        say("  ", x)
    if not first:
        measure("health", "sheet_at_walk_start=no", f"hk_lines={len(probe_lines('A11YHK'))}")
        return
    # the sheet is there: does it go away by itself in 60 s?
    stayed = True
    for i in range(6):
        time.sleep(10)
        if not hk_on(tree()):
            stayed = False
            shot(f"health-gone-{i}")
            break
    measure("health", "sheet_at_walk_start=yes", f"stayed_60s={'yes' if stayed else 'no'}",
            f"hk_lines={len(probe_lines('A11YHK'))}")
    if stayed:
        t = tree()
        for e in t:
            if isinstance(e, dict) and (e.get("AXLabel") or "") in ("Don’t Allow", "Don't Allow"):
                _press(*middle(e), "Don't Allow of the Health sheet")
                time.sleep(5)
                break


# ---------- summary ----------

def summary_page():
    time.sleep(FAKE_BIKE)
    ok = press("Stop")
    page("Stop tapped", ok)
    if not ok:
        return
    time.sleep(5)
    if qt_dialog("Stop Workout") == "shown":
        for e in tree():
            if isinstance(e, dict) and e.get("AXLabel") == "Stop" and e.get("type") == "Button":
                _press(*middle(e), "Stop of the question")
                break
    if wait_for("Skip", 15, exact=True):
        press("Skip")
    ok = wait_for(BACK, 180, exact=True)
    page("summary", ok)
    if not ok:
        return
    # the page loads chart.htm and draws for some seconds
    time.sleep(20)
    t = tree()
    shot("summary")
    labels = [e.get("AXLabel") for e in t if isinstance(e, dict) and e.get("AXLabel")]
    lines = ask("dump summary")
    views = [x for x in lines or [] if x.startswith("A11YVIEW ")]
    web = [x for x in views if "WKWebView" in x or "WKContentView" in x]
    el = elems(lines, "summary")
    measure("summary", f"tree_labels={len(labels)}", f"probe_elements={len(el)}",
            f"wkwebview_views={len(web)}", "labels=" + "|".join(str(x) for x in labels[:30]))
    for x in web[:6]:
        say("  web view:", x)
    # describe-all does not show the content of a WKWebView (WebContent process): what VoiceOver finds at a point
    # of the page (hit test, as a touch with VoiceOver) - a text of chart.htm or nothing
    found = []
    for y in (150, 250, 350, 450, 600):
        code, out, err = iosnav.idb("ui", "describe-point", "200", str(y), "--json")
        try:
            e = json.loads(out) if code == 0 and out.strip() else {}
        except ValueError:
            e = {}
        # run 47952723235: code 0 and every field None in both looks - the answer is not one dict as read; a list
        # (as describe-all) gives its first element, and the raw answer goes to the log either way
        say(f"  point 200,{y} raw: {out.strip()[:400]!r} err={(err or '').strip()[-200:]!r}")
        if isinstance(e, list):
            e = e[0] if e else {}
        lab = e.get("AXLabel") if isinstance(e, dict) else None
        val = e.get("AXValue") if isinstance(e, dict) else None
        typ = e.get("type") if isinstance(e, dict) else None
        say(f"  point 200,{y}: code={code} type={typ} label={lab!r} value={val!r}")
        found.append(f"{y}:{typ}:{lab}")
    measure("summary points", "|".join(found))
    ok = home(BACK)
    page("home after the summary", ok)


# ---------- settings ----------

def settings():
    ok = tap(MENU, "Settings") and tap("Settings", SECTION, timeout=300)
    page("settings", ok)
    ok = ok and tap(SECTION, ROW.rstrip(), timeout=300)
    page(f"{SECTION} expanded", ok)
    if not ok:
        return False
    time.sleep(8)
    shot("general-open")
    lines = ask("dump general-open")
    el = elems(lines, "general-open")
    h = screen()[1]
    below = [x for x in el if x[1] >= h]
    measure("scroll", f"elements={len(el)}", f"below_screen={len(below)}", f"screen_h={h:.0f}",
            "first=" + "|".join(x[2] for x in el[:6]), "last=" + "|".join(x[2] for x in el[-4:]))
    for x in el:
        say("  elem", f"y={x[1]:.0f}", repr(x[2]))
    # the three-finger scroll: on the toolbar arrow (VoiceOver after a jump to the top) and on a row
    for label in (BACK, ROW + "*"):
        got = ask(f"scroll down {label}")
        s = [x for x in got or [] if x.startswith("A11YSCROLL ")]
        measure("scroll", f"on={label!r}", " ; ".join(s))
    got = ask(f"scroll up {ROW}*")
    measure("scroll", "back up", " ; ".join(x for x in got or [] if x.startswith("A11YSCROLL ")))
    return True


def combo():
    before = ask("dump before-combo")
    # the notifications are counted by the position in the stderr of the app, not by what ask() returns: the tap,
    # the waits and the frames between the requests are not inside any of them (review of 07.12)
    n_open = len(probe_lines())
    opened = ask(f"activate {GENDER}*")
    act = [x for x in opened or [] if x.startswith("A11YACT ")]
    say("activate:", act)
    if not act or "activate=YES" not in act[0]:
        # no press action: a tap, as VoiceOver does then
        field_on(GENDER)
    time.sleep(10)
    shot("gender-open")
    ask("dump combo-open")
    n_close = len(probe_lines())
    # close the list: a tap above it, on the toolbar band (the modal popup closes on a press outside)
    w, h = screen()
    tap_point(w / 2, h * 0.12, "outside the open list")
    time.sleep(10)
    shot("gender-closed")
    after = ask("dump combo-closed")
    lines = probe_lines()
    on_open, on_close = lines[n_open:n_close], lines[n_close:]
    # objects: the sets of pointers (a label may repeat: "OK" of every row); a freed address may be taken again by a
    # new object, so new_objects is the least number of new ones
    a = {p for p, _, _ in elems(before, "before-combo")}
    b = {p for p, _, _ in elems(after, "combo-closed")}
    measure("combo", f"activate={act[0].split('activate=')[-1] if act else '-'}",
            f"open: ScreenChanged={count(on_open, 'ScreenChanged')}", f"LayoutChanged={count(on_open, 'LayoutChanged')}",
            f"close: ScreenChanged={count(on_close, 'ScreenChanged')}", f"LayoutChanged={count(on_close, 'LayoutChanged')}",
            f"elements before={len(a)} after={len(b)}", f"kept={len(a & b)}", f"new_objects={len(b - a)}")
    for x in notifications(on_open + on_close):
        say("  ", x)

def field():
    if field_in(tree(), NICK) is None:
        measure("field", "nickname not in the tree")
        return
    got = ask(f"activate {NICK}*")
    act = [x for x in got or [] if x.startswith("A11YACT ")]
    time.sleep(5)
    kb = keyboard_top(tree())
    resp = [x for x in ask("responder after-activate") or [] if x.startswith("A11YRESP ")]
    measure("field", "nickname double tap:", act[0] if act else "-", f"keyboard={'yes' if kb else 'no'}",
            resp[0] if resp else "-")
    ask("resign after-activate")
    time.sleep(3)
    ok = field_on(NICK)
    time.sleep(5)
    kb = keyboard_top(tree())
    resp = [x for x in ask("responder after-tap") or [] if x.startswith("A11YRESP ")]
    shot("nickname-tap")
    measure("field", f"nickname tap in the middle of its frame: tapped={ok}", f"keyboard={'yes' if kb else 'no'}",
            resp[0] if resp else "-")
    ask("resign after-tap")
    time.sleep(3)
    # Player Age with the keyboard up: the shift of the view against the frames
    ok = field_on(AGE)
    time.sleep(6)
    t = tree()
    kb = keyboard_top(t)
    lines = ask("dump kbd-age")
    xf = [x for x in lines or [] if x.startswith("A11YXFORM ") and " key=1 " in x]
    age = [x for x in elems(lines, "kbd-age") if x[2].startswith(AGE)]
    shot("age-keyboard")
    measure("field", f"age tapped={ok}", f"keyboard_top={kb}", xf[0] if xf else "no key window line",
            f"age frame y={age[0][1] if age else '-'}")
    # the report: Nickname after a number field - the double tap went to Weight
    got = ask(f"activate {NICK}*")
    act = [x for x in got or [] if x.startswith("A11YACT ")]
    time.sleep(5)
    resp = [x for x in ask("responder nick-after-age") or [] if x.startswith("A11YRESP ")]
    shot("nickname-after-age")
    measure("field", "nickname double tap with the Age keyboard up:", act[0] if act else "-", resp[0] if resp else "-")
    ask("resign age")
    time.sleep(3)


loaded = [x for x in probe_lines("A11YDONE") if " loaded" in x]
if not loaded or os.path.realpath(DATA) not in os.path.realpath(loaded[0].split("requests in ", 1)[-1]):
    # no library, or it reads another folder: every request would wait ANSWER_WAIT for nothing (~27 min a look)
    say("!! the library is not loaded or reads elsewhere:", loaded[:1], "data:", DATA)
    ANSWER_WAIT = 5
else:
    say("library:", loaded[0])
health()
ok = wait_for(HOME, 1500, exact=True)
page("home", ok)
if ok:
    shot("home")
    summary_page()
if settings():
    combo()
    field()
say("all A11YHK / A11YVC lines:")
for x in probe_lines("A11YHK") + probe_lines("A11YVC"):
    say("  ", x)
sys.exit(summary())
