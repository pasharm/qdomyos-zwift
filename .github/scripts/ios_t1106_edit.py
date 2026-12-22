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

Two passes per field, each in its own launch of QZ, so nothing has to close the on-screen keyboard
(run 50906873023: the decimal pad of Player Age has no Done, and the rest of QZ was left out) and a
step that hides the keyboard does not take it from another: the rotor of vofocus turns with
VO-Command-arrow sent as from a hardware keyboard, and hardware key presses hid the on-screen
keyboard in T-976. Pass 1, keys only; pass 2, typeText, the Characters rotor (caret) and the Edit
rotor. Every field keeps text for the caret steps: two characters are typed and one deleted. Where
VoiceOver stands is recorded 1 s and 6 s after a field is opened: in run 50906873023 it was on the
Back button after Player Age was opened, and stayed on the field in the native control - but there the
field was opened by a touch. Now VoiceOver walks to the field and the app activates it (open_field).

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
# label of the field to open and the character its keyboard has
FIELDS = (("Player Age", "Player Age: 35", "1"), ("Nickname", f"Nickname: {s.NICKNAME}", "q"))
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
    # three and one delete: two must be left, also in the field of the control, which starts empty
    step(field, "p2 type (typeText)", s.vo(f"{tag(field)}-p2-type", "POST", "/type", {"text": char * 3},
                                            directory=directory))
    step(field, "p2 delete (typeText)", s.vo(f"{tag(field)}-p2-del", "POST", "/type", {"text": "\b"},
                                              directory=directory))
    note_tree(field, "p2 after typeText", directory)
    if field != CONTROL:  # a rotor belongs to the element under VoiceOver, and it may have left the field
        # a single tap with VoiceOver on only moves focus; /vo/current would give the last speech,
        # which after typing is the echo and not the element under VoiceOver
        _, now, _ = tree(field, "p2 tree before the rotors", directory)
        answer = step(field, "p2 focus before the rotors",
                      s.vo(f"{tag(field)}-p2-focus", "POST", "/vo/focus",
                           {"element": {"label": now or field, "timeout": 8}}, timeout=120, directory=directory))
        if s.failed(answer) or not str(answer.get("utterance") or "").startswith(f"{field}: "):
            REPORT["errors"].append(f"{field} p2: VoiceOver did not name the field before the rotors")
    rotor =step(field, "p2 rotor Characters", s.vo(f"{tag(field)}-p2-rotor-chars", "POST", "/vo/rotor",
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
    answer = s.vo(f"{name}-tip-tree", "GET", "/tree", timeout=60, directory=directory)
    if not s.failed(answer) and any(node.get("label") == "Continue" for node in nodes(answer)):
        press(CONTROL, f"{name} close the typing tip", ("Continue",), directory)
        time.sleep(3)
        if not any(node.get("type") == "key" for node in
                   nodes(s.vo(f"{name}-after-tip-tree", "GET", "/tree", timeout=60, directory=directory))):
            step(CONTROL, f"{name} open again (searchField)",
                 s.vo(f"{name}-open-again", "POST", "/vo/activate",
                      {"element": {"type": "searchField", "timeout": 8}}, timeout=90, directory=directory))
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


def open_general(directory, tag_name):
    """A fresh launch of QZ, VoiceOver warmed up, General Options of the new look open."""
    session = step("qz", f"{tag_name} session", s.vo(f"{tag_name}-session", "POST", "/session",
                                                     {"bundleId": s.BID, "voiceOver": True,
                                                      "environment": {"QZ_DUO_SMOKE": "1"}},
                                                     timeout=600, directory=directory))
    if s.failed(session):
        return False
    if not s.wait_home(f"{tag_name}-home-tree", directory):
        REPORT["errors"].append(f"qz {tag_name}: no home page with the fake bike in 10 min")
        return False
    for attempt in range(12):  # VoiceOver warms up in a fresh app, as in the smoke test
        ready = s.vo(f"{tag_name}-warm-up-{attempt}", "POST", "/vo/next", timeout=60, directory=directory)
        if not s.failed(ready) and ready.get("utterance"):
            break
        time.sleep(15)
    for name, labels in (("menu", ("Main menu",)), ("settings", ("Settings",)),
                         ("general", ("General Options",))):
        if not s.activate(f"{tag_name}-{name}", labels, directory):
            s.screenshot(directory / f"{tag_name}-stuck-{name}.png")
            REPORT["errors"].append(f"qz {tag_name}: cannot activate {labels}")
            return False
    time.sleep(8)
    return True


def walk_to(field, label, directory, tag_name):
    """Swipe forward until VoiceOver says the field (a field below the screen is not reached by label)."""
    # from the top of the section, as in the smoke test: the cursor may stand below the field
    s.vo(f"{tag_name}-walk-start", "POST", "/vo/focus", {"element": {"label": "General Options", "timeout": 10}},
         directory=directory)
    said = []
    for n in range(80):
        answer = s.vo(f"{tag_name}-walk-{n}", "POST", "/vo/next", timeout=60, directory=directory)
        said.append(str(answer.get("utterance") or ""))
        if said[-1].startswith(label):
            break
    step(field, f"{tag_name} walk ({len(said)} swipes)", {"heard": said[-8:]})
    return said[-1].startswith(label)


def activations(field, answer="YES"):
    """How many times the app has activated the field (TEMP-T1106 of ios_app_delegate.mm), by its debug logs."""
    mark = f'T1106 activate now: "{field}" {answer}'
    logs = QZ_DATA.rglob("debug-*.log") if QZ_DATA and QZ_DATA.exists() else []
    return sum(log.read_text(errors="replace").count(mark) for log in logs)


def open_field(field, label, directory, tag_name):
    """VoiceOver moves to the field and stays; the app activates it 2 s later as a double tap of VoiceOver does.

    /vo/activate is a touch on the middle of the field: it opened the keyboard, but not through
    accessibilityActivate, so the page was not scrolled (run 51018725824). The debug log must have the
    activation, or nothing after it says anything about VoiceOver.
    """
    pass_name = tag_name.rsplit("-", 1)[1]
    before, refused = activations(field), activations(field, "NO")
    if not walk_to(field, label, directory, tag_name):
        REPORT["errors"].append(f"{field} {pass_name}: VoiceOver did not reach the field")
        return False
    for _ in range(20):
        time.sleep(1)
        if activations(field) > before or activations(field, "NO") > refused:
            break
    if activations(field) == before:
        s.screenshot(directory / f"{tag_name}-not-activated.png")
        REPORT["errors"].append(f"{field} {pass_name}: no activation with YES in the log of the app")
        return False
    step(field, f"{pass_name} activated", {"note": "accessibilityActivate, YES"})
    time.sleep(1)
    current(field, f"{pass_name} focus 1 s after open", directory)
    s.screenshot(directory / f"{tag_name}-1s.png")
    time.sleep(8)
    current(field, f"{pass_name} focus 9 s after open", directory)
    return True


def qz():
    """Fields of QZ in General Options of the new look, one launch per field and pass."""
    global QZ_DATA
    look = "modern"
    directory = OUT / look
    directory.mkdir(exist_ok=True)
    try:
        QZ_DATA = s.install(look, True, directory)
        # all first passes before the rotors of the second, which may leave the keyboard of a field hidden
        for pass_no, run_pass in ((1, keys_pass), (2, other_pass)):
            for field, label, char in FIELDS:
                tag_name = f"{tag(field)}-p{pass_no}"
                try:
                    if open_general(directory, tag_name) and open_field(field, label, directory, tag_name):
                        run_pass(field, directory, char)
                except Exception as exc:
                    REPORT["errors"].append(f"qz {tag_name}: {exc}")
                    traceback.print_exc()
                finally:
                    s.vo(f"{tag_name}-terminate", "POST", "/app/terminate", {"bundleId": s.BID}, timeout=60,
                         directory=directory)
                    save()
    except Exception as exc:
        REPORT["errors"].append(f"qz: {exc}")
        traceback.print_exc()
    finally:
        launches = sorted(QZ_DATA.rglob("debug-*.log")) if QZ_DATA and QZ_DATA.exists() else []
        logs = directory / "debug"
        logs.mkdir(exist_ok=True)
        for i, log in enumerate(launches):
            shutil.copy2(log, logs / f"{i}-{log.name}")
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
    qz()  # both passes on both fields of QZ; the native field was measured in run 51018725824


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
