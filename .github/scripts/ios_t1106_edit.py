#!/usr/bin/env python3
"""T-1106 probe: what VoiceOver says while text is edited, a native field against fields of QZ.

python3 .github/scripts/ios_t1106_edit.py <derived data dir> <vofocus checkout>

A probe, not a test: every step is recorded as it went (ios-test/voiceover/edit.json, the job
summary), and the run fails only when the probe could not run at all. The question is whether this
simulator catches the report of 21.12 in PR 4645 (no character echo, no caret movement or deletion,
no Edit actions of the rotor while a settings field of QZ is edited with VoiceOver). That is only
known against a control: the same steps on a native UIKit text field (the search field of the
Settings app). T-976 found that XCUI typing (typeText) gave no echo under vofocus, so the steps type
both ways: the keys of the on-screen keyboard (/vo/activate on a key) and typeText (/type).

Two passes, so a step that may hide the on-screen keyboard does not take it from the steps after
it: the rotor of vofocus turns with VO-Command-arrow sent as from a hardware keyboard, and hardware
key presses hid the on-screen keyboard in T-976. Pass 1, keys only, in all three fields; pass 2,
typeText, the Characters rotor (caret) and the Edit rotor, in all three fields. Every field keeps
text for the caret steps: two characters are typed and one deleted.

The helpers (vofocus requests, install with first-launch preferences) come from
ios_voiceover_smoke.py next to this file (T-1004), imported as a module.
"""
import json
import os
from pathlib import Path
import plistlib
import shutil
import signal
import sys
import time
import traceback

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ios_voiceover_smoke as s  # noqa: E402

OUT = s.OUT
SETTINGS_APP = "com.apple.Preferences"
REPORT = {"steps": [], "errors": []}
# label of the field to open, the character its keyboard has, what closes the keyboard: labels to press
# (a tuple) or a field to open by its label in the tree (a name). Player Age has ImhFormattedNumbersOnly,
# a decimal pad on iOS (qiostextresponder.mm v5.15.2:229-231) without Done or Return, and its Save
# button is disabled after pass 1 ("35" + two digits - one is 351, out of 1..120: settings.qml
# enabled: valid && dirty), so the focus goes to Player Weight: the field above it (Nickname is below,
# likely under the keys), its hint commented out, so ImhNone of SettingsNumberField on iOS, a full
# keyboard with Done; Done accepts the weight unchanged.
DONE = ("Done", "done", "Return", "return")
FIELDS = (("Nickname", f"Nickname: {s.NICKNAME}", "q", (DONE,)),
          ("Player Age", "Player Age: 35", "1", ("Player Weight", DONE)))
CONTROL = "native search field"
QZ_DATA = None


def save():
    (OUT / "edit.json").write_text(json.dumps(REPORT, indent=2) + "\n")


def tag(text):
    return "".join(c if c.isalnum() else "-" for c in text).lower()


def step(field, name, answer, note=""):
    """Keep one step of one field: what vofocus answered, cut to what matters."""
    keep = {k: answer.get(k) for k in ("utterance", "heard", "value", "note", "error", "screenChanged", "turns",
                                        "focus") if k in answer}
    REPORT["steps"].append({"field": field, "step": name, "answer": keep, "note": note})
    print(f"RESULT {field} / {name}: {json.dumps(keep)[:400]} {note}", flush=True)
    save()
    return answer


def nodes(answer):
    """Every node of a /tree answer (TreeNode of vofocus: type, identifier, label, value, children)."""
    found, todo = [], [answer]
    while todo:
        item = todo.pop()
        if isinstance(item, dict):
            if "type" in item:
                found.append(item)
            todo.extend(item.values())
        elif isinstance(item, list):
            todo.extend(item)
    return found


def tree(field, name, directory):
    """The tree, saved; returns (number of keyboard keys, label of the field, what the field holds).

    No tree (an error of vofocus) gives None keys: unknown, not zero.
    """
    answer = s.vo(f"{tag(field)}-{tag(name)}-tree", "GET", "/tree", timeout=60, directory=directory)
    if s.failed(answer):
        return None, "", f"no tree: {json.dumps(answer.get('error'))[:200]}"
    every = nodes(answer)
    keys = sum(1 for node in every if node.get("type") == "key")
    label, held = "", ""
    if field == CONTROL:
        fields = [node for node in every if node.get("type") == "searchField"]
    else:
        prefix = field + ":"
        fields = [node for node in every if str(node.get("label") or "").startswith(prefix)]
        fields.sort(key=lambda node: field_first(node, prefix))
    if fields:
        label = str(fields[0].get("label") or "")
        held = f"label {label!r}, value {fields[0].get('value')!r}, type {fields[0].get('type')}"
    return keys, label, held


def field_first(node, prefix):
    """Sort key: the field before its caption. The caption is the prefix alone ("Nickname:",
    "Player Age:" in settings.qml), the field "<name>: <text>"; the type does not tell them apart,
    Qt 5.15.2 gives an editable text no trait of a text field (quiaccessibilityelement.mm:145-167)."""
    return (str(node.get("label") or "").strip() == prefix, node.get("type") != "textField")


def centre_of(every, field):
    """Centre y of the field by its label prefix (the textField first), None when not in the tree."""
    prefix = field + ":"
    fields = [node for node in every if str(node.get("label") or "").startswith(prefix)
              and len(node.get("frame") or []) == 4]
    fields.sort(key=lambda node: field_first(node, prefix))
    if not fields:
        return None
    _, y, _, h = fields[0]["frame"]
    return y + h / 2


def above_keys(field, name, directory, edited):
    """(label of the field, note) when the centre of the field is above the top of the keys, else ("", why).

    The frames of Qt are QWindow geometry (quiaccessibilityelement.mm v5.15.2:133-143), and a field under
    the keyboard makes Qt move the root view by sublayerTransform only (qiosinputcontext.mm, scroll), so
    the frames of Qt go stale while the keys (UIKit) are on the screen. That happens only when the edited
    field was under the keys: then nothing is pressed.
    """
    answer = s.vo(f"{tag(field)}-{tag(name)}-tree", "GET", "/tree", timeout=60, directory=directory)
    if s.failed(answer):
        return "", "no tree"
    every = nodes(answer)
    tops = [node["frame"][1] for node in every if node.get("type") == "key" and len(node.get("frame") or []) == 4]
    prefix = field + ":"
    fields = [node for node in every if str(node.get("label") or "").startswith(prefix)
              and len(node.get("frame") or []) == 4]
    fields.sort(key=lambda node: field_first(node, prefix))
    if not fields:
        return "", f"no {prefix} in the tree"
    x, y, w, h = fields[0]["frame"]
    centre, top = y + h / 2, min(tops) if tops else None
    mine = centre_of(every, edited)
    note = (f"centre y {centre:.0f}, {edited} centre y {mine if mine is None else round(mine)}, "
            f"top of the keys {top if top is None else round(top)}")
    if top is not None and mine is not None and mine >= top - 4:
        return "", note + ": Qt moved the view, its frames are stale"
    # off the screen (above it, or no size) vofocus would walk VoiceOver for it past the request timeout
    if h <= 0 or centre < 0 or (top is not None and centre >= top - 4):
        return "", note
    return str(fields[0]["label"]), note


def note_tree(field, name, directory):
    keys, _, held = tree(field, name, directory)
    REPORT["steps"].append({"field": field, "step": f"tree {name}", "answer": {}, "note": f"keys {keys}; {held}"})
    print(f"RESULT {field} / tree {name}: keys {keys}; {held}", flush=True)
    save()
    return keys


def press(field, name, labels, directory):
    """Activate the first label that resolves (a key, Done); the answer of the last try."""
    answer = {}
    for label in dict.fromkeys(labels):  # "1".upper() is "1": try it once
        answer = s.vo(f"{tag(field)}-{tag(name)}-{tag(label)}", "POST", "/vo/activate",
                      {"element": {"label": label, "timeout": 8}}, timeout=90, directory=directory)
        if not s.failed(answer):
            return step(field, f"{name} ('{label}')", answer)
    return step(field, f"{name} ({' / '.join(labels)})", answer)


def current(field, name, directory):
    return step(field, name, s.vo(f"{tag(field)}-{tag(name)}", "GET", "/vo/current?timeout=3",
                                  directory=directory))


def keys_pass(field, directory, char):
    """Pass 1 on the field just opened: two characters by their key, one deleted by the delete key."""
    s.screenshot(directory / f"{tag(field)}-p1-keyboard.png")
    current(field, "p1 after open", directory)
    keys = note_tree(field, "p1 open", directory)
    if keys == 0:
        REPORT["errors"].append(f"{field}: no on-screen keyboard keys in the tree after opening")
    elif keys is None:
        REPORT["errors"].append(f"{field}: no tree after opening")
    for n in (1, 2):
        press(field, f"p1 key {n}", (char, char.upper()), directory)
        current(field, f"p1 after key {n}", directory)
    note_tree(field, "p1 after keys", directory)
    press(field, "p1 delete key", ("delete", "Delete"), directory)
    current(field, "p1 after delete", directory)
    note_tree(field, "p1 after delete", directory)
    s.screenshot(directory / f"{tag(field)}-p1-end.png")


def other_pass(field, directory, char):
    """Pass 2: typeText, the caret by the Characters rotor, the Edit rotor."""
    s.screenshot(directory / f"{tag(field)}-p2-open.png")
    note_tree(field, "p2 open", directory)
    step(field, "p2 type (typeText)", s.vo(f"{tag(field)}-p2-type", "POST", "/type", {"text": char},
                                            directory=directory))
    step(field, "p2 delete (typeText)", s.vo(f"{tag(field)}-p2-del", "POST", "/type", {"text": "\b"},
                                              directory=directory))
    note_tree(field, "p2 after typeText", directory)
    rotor = step(field, "p2 rotor Characters", s.vo(f"{tag(field)}-p2-rotor-chars", "POST", "/vo/rotor",
                                                     {"item": "Characters"}, timeout=120, directory=directory))
    if not s.failed(rotor):
        for direction in ("up", "up", "down"):
            step(field, f"p2 swipe {direction} (Characters)",
                 s.vo(f"{tag(field)}-p2-chars-{direction}", "POST", "/swipe", {"direction": direction},
                      timeout=60, directory=directory))
    edit = step(field, "p2 rotor Edit", s.vo(f"{tag(field)}-p2-rotor-edit", "POST", "/vo/rotor", {"item": "Edit"},
                                            timeout=120, directory=directory))
    if not s.failed(edit):
        for n in (1, 2):
            step(field, f"p2 swipe down {n} (Edit)", s.vo(f"{tag(field)}-p2-edit-down-{n}", "POST", "/swipe",
                                                         {"direction": "down"}, timeout=60, directory=directory))
    note_tree(field, "p2 end", directory)
    s.screenshot(directory / f"{tag(field)}-p2-end.png")


def open_control(directory, name):
    session = step(CONTROL, f"{name} session", s.vo(f"{name}-session", "POST", "/session",
                                                    {"bundleId": SETTINGS_APP, "voiceOver": True},
                                                    timeout=600, directory=directory))
    if s.failed(session):
        return False
    time.sleep(10)
    s.screenshot(directory / f"{name}-settings.png")
    s.tree_text(f"{name}-settings-tree", directory)
    # by type: the field has no label, and "Search" is the Search row of Settings (run 50849208802)
    answer = step(CONTROL, f"{name} open (searchField)",
                  s.vo(f"{name}-open-field", "POST", "/vo/activate",
                       {"element": {"type": "searchField", "timeout": 8}}, timeout=90, directory=directory))
    if s.failed(answer):
        REPORT["errors"].append(f"control {name}: no search field to activate in the Settings app")
        return False
    time.sleep(3)
    return True


def control(pass_no):
    directory = OUT / "control"
    directory.mkdir(exist_ok=True)
    name = f"p{pass_no}"
    try:
        if open_control(directory, name):
            (keys_pass if pass_no == 1 else other_pass)(CONTROL, directory, "w")
    except Exception as exc:
        REPORT["errors"].append(f"control {name}: {exc}")
        traceback.print_exc()
    finally:
        s.vo(f"{name}-terminate-settings", "POST", "/app/terminate", {"bundleId": SETTINGS_APP}, timeout=60,
             directory=directory)
        save()


def close_keyboard(field, directory, closing, pass_no):
    """Leave the field by its closing steps; True only when the tree has no key of the keyboard.

    No keys before the press is not a closed keyboard: hardware key presses of the rotor (pass 2) hide
    the on-screen keyboard while the field may still be edited, so then nothing is pressed, and the
    step says so. No tree is not zero keys: the steps run, and only a tree without keys ends it. A
    typed return is no way out for a field of QZ: the text responder of Qt is not in the tree, and /type
    wants an element with keyboard focus (noKeyboardFocus).
    """
    if note_tree(field, f"p{pass_no} before close", directory) == 0:
        REPORT["steps"].append({"field": field, "step": f"p{pass_no} close keyboard", "answer": {},
                                "note": "no keys: the keyboard is hidden, not closed; nothing pressed"})
        save()
        return True
    for n, item in enumerate(closing, 1):
        if isinstance(item, str):  # another field: open it by its label as the tree has it now
            now, note = above_keys(item, f"p{pass_no} close {n}", directory, field)
            REPORT["steps"].append({"field": field, "step": f"p{pass_no} close {n}: frames", "answer": {},
                                    "note": note})
            if not now:
                # a double tap of VoiceOver is a raw tap at the point: under the keys it types a key
                REPORT["steps"].append({"field": field, "step": f"p{pass_no} close {n}: open {item}",
                                        "answer": {}, "note": f"not pressed: {note}"})
                save()
                break
            press(field, f"p{pass_no} close {n}: open {item}", (now,), directory)
        else:
            press(field, f"p{pass_no} close {n}", item, directory)
        time.sleep(2)
    return note_tree(field, f"p{pass_no} after close", directory) == 0


def qz():
    """Fields of QZ in General Options of the new look, both passes in one launch."""
    global QZ_DATA
    look = "modern"
    directory = OUT / look
    directory.mkdir(exist_ok=True)
    try:
        QZ_DATA = s.install(look, True, directory)
        session = step("qz", "session", s.vo("session", "POST", "/session",
                                              {"bundleId": s.BID, "voiceOver": True,
                                               "environment": {"QZ_DUO_SMOKE": "1"}},
                                              timeout=600, directory=directory))
        if s.failed(session):
            return
        if not s.wait_home("home-tree", directory):
            REPORT["errors"].append("qz: no home page with the fake bike in 10 min")
            return
        for attempt in range(12):  # VoiceOver warms up in a fresh app, as in the smoke test
            ready = s.vo(f"warm-up-{attempt}", "POST", "/vo/next", timeout=60, directory=directory)
            if not s.failed(ready) and ready.get("utterance"):
                break
            time.sleep(15)
        for name, labels in (("menu", ("Main menu",)), ("settings", ("Settings",)),
                             ("general", ("General Options",))):
            if not s.activate(name, labels, directory):
                s.screenshot(directory / f"stuck-{name}.png")
                REPORT["errors"].append(f"qz: cannot activate {labels}")
                return
        time.sleep(8)
        s.screenshot(directory / "general.png")
        for pass_no, run_pass in ((1, keys_pass), (2, other_pass)):
            for field, label, char, closing in FIELDS:
                # the label holds the value, which pass 1 changed: take the label as the tree has it now
                _, now, _ = tree(field, f"p{pass_no} before", directory)
                opened = press(field, f"p{pass_no} open", (now or label, label), directory)
                if s.failed(opened):
                    continue
                time.sleep(3)
                run_pass(field, directory, char)
                if not close_keyboard(field, directory, closing, pass_no):
                    REPORT["errors"].append(f"{field} pass {pass_no}: the keyboard stayed; the rest of QZ is "
                                            f"left out (a tap could type into {field})")
                    return
                time.sleep(3)
    except Exception as exc:
        REPORT["errors"].append(f"qz: {exc}")
        traceback.print_exc()
    finally:
        # the logs of QZ before the terminate too: a cancel (SIGINT, then SIGTERM) may end the job in it
        for when in ("before terminate", "after terminate"):
            if when == "after terminate":
                s.vo("terminate", "POST", "/app/terminate", {"bundleId": s.BID}, timeout=60, directory=directory)
            launches = sorted(QZ_DATA.rglob("debug-*.log")) if QZ_DATA and QZ_DATA.exists() else []
            logs = directory / "debug"
            logs.mkdir(exist_ok=True)
            for i, log in enumerate(launches):
                shutil.copy2(log, logs / f"{i}-{log.name}")
        if QZ_DATA and QZ_DATA.exists():
            if len(launches) > 1:
                REPORT["errors"].append(f"qz: launched {len(launches)} times during the probe")
        save()


def summary():
    def cell(value):
        return json.dumps(value, ensure_ascii=False).replace("|", "/")[:200] if value not in (None, "") else ""
    lines = ["### T-1106 VoiceOver editing probe", "",
             "| Field | Step | utterance / heard | error, note |", "|---|---|---|---|"]
    for item in REPORT["steps"]:
        a = item["answer"]
        said = a.get("heard") if "heard" in a else a.get("utterance")
        extra = a.get("error") or a.get("note") or item.get("note") or ""
        lines.append(f"| {item['field']} | {item['step']} | {cell(said)} | {cell(extra)} |")
    if REPORT["errors"]:
        lines += ["", "Errors:"] + [f"- {e}" for e in REPORT["errors"]]
    text = "\n".join(lines) + "\n"
    print(text)
    if os.environ.get("GITHUB_STEP_SUMMARY"):
        with open(os.environ["GITHUB_STEP_SUMMARY"], "a") as file:
            file.write(text)


def main():
    dd, vofocus = Path(sys.argv[1]), Path(sys.argv[2]).resolve()
    apps = sorted(app for app in (dd / "Build/Products").glob("*iphonesimulator/*.app")
                  if "watch" not in app.name.lower())
    if len(apps) != 1:
        raise RuntimeError(f"expected exactly one simulator app, got {apps}")
    s.APP = apps[0].resolve()
    plist = s.APP / "Info.plist"
    with plist.open("rb") as file:
        info = plistlib.load(file)
    s.BID = info["CFBundleIdentifier"]
    if not info.get("CFBundleVersion") or "$" in str(info["CFBundleVersion"]):
        info["CFBundleVersion"] = "1"
        with plist.open("wb") as file:
            plistlib.dump(info, file)
    s.run("codesign", "--force", "--deep", "--sign", "-", s.APP, timeout=180)
    s.UDID = s.sim("create", s.SIM_NAME, s.DEVICE_TYPE, s.RUNTIME)
    s.sim("boot", s.UDID)
    s.sim("bootstatus", s.UDID, "-b", timeout=600)
    s.start_runner(vofocus)
    control(1)  # keys only, before anything turns the rotor
    qz()        # pass 1 and pass 2 on both fields of QZ
    control(2)  # typeText and the rotors on the native field, last


if __name__ == "__main__":
    # the step timeout of GitHub ends the process with SIGTERM: run the finally below (summary, cleanup)
    signal.signal(signal.SIGTERM, lambda *args: sys.exit(1))
    ran = False
    try:
        main()
        ran = True
    except BaseException as exc:
        REPORT["errors"].append(f"{type(exc).__name__}: {exc}")
        traceback.print_exc()
    finally:
        # the evidence first, while the runner of GitHub still waits; a second signal must not cut it
        signal.signal(signal.SIGTERM, signal.SIG_IGN)
        signal.signal(signal.SIGINT, signal.SIG_IGN)
        save()
        summary()
        for log in (OUT / "vofocus-build").glob("*.log"):
            shutil.copy2(log, OUT / log.name)
        if s.TOKEN:
            try:
                s.vo("shutdown", "POST", "/shutdown", timeout=30)
            except Exception as exc:
                print(f"vofocus shutdown: {exc}", flush=True)
        if s.RUNNER and s.RUNNER.poll() is None:
            time.sleep(10)
            s.RUNNER.terminate()
        if s.UDID:  # a runner of GitHub is thrown away after the job: a short cleanup is enough
            for command in ("shutdown", "delete"):
                try:
                    s.sim(command, s.UDID, timeout=30)
                except Exception as exc:
                    print(f"simulator cleanup {command}: {exc}")
        sys.exit(0 if ran and REPORT["steps"] else 1)
