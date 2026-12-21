#!/usr/bin/env python3
"""T-1106 probe: what VoiceOver says while text is edited, a native field against fields of QZ.

python3 .github/scripts/ios_t1106_edit.py <derived data dir> <vofocus checkout>

A probe, not a test: every step is recorded as it went (ios-test/voiceover/edit.json, the job
summary), and the run fails only when the probe could not run at all. The question is whether this
simulator catches the report of 21.12 in PR 4645 (no character echo, no caret movement or deletion,
no Edit actions of the rotor while a settings field of QZ is edited with VoiceOver). That is only
known against a control: the same steps on a native UIKit text field (the search field of the
Settings app). T-976 found that XCUI typing (typeText) gave no echo under vofocus, so the steps type
both ways: typeText (/type) and the keys of the on-screen keyboard (/vo/activate on a key).

The helpers (vofocus requests, install with first-launch preferences, General Options) come from
ios_voiceover_smoke.py next to this file (T-1004), imported as a module.
"""
import json
import os
from pathlib import Path
import plistlib
import sys
import time
import traceback

sys.path.insert(0, str(Path(__file__).resolve().parent))
import ios_voiceover_smoke as s  # noqa: E402

OUT = s.OUT
SETTINGS_APP = "com.apple.Preferences"
REPORT = {"steps": [], "errors": []}
# The keys typed by the keyboard: a letter, a digit for the number field (its keyboard is a number pad)
LETTER, DIGIT = "q", "1"


def save():
    (OUT / "edit.json").write_text(json.dumps(REPORT, indent=2) + "\n")


def step(field, name, answer, note=""):
    """Keep one step of one field: what vofocus answered, cut to what matters."""
    keep = {k: answer.get(k) for k in ("utterance", "heard", "value", "note", "error", "screenChanged", "turns")
            if k in answer}
    REPORT["steps"].append({"field": field, "step": name, "answer": keep, "note": note})
    print(f"RESULT {field} / {name}: {json.dumps(keep)[:400]}", flush=True)
    save()
    return answer


def current(field, name, directory):
    return step(field, name, s.vo(f"{field}-{name}", "GET", "/vo/current?timeout=3", directory=directory))


def edit_steps(field, directory, char):
    """The editing steps on the field that has the keyboard focus now (activated just before)."""
    tag = field.replace(" ", "-")
    s.screenshot(directory / f"{tag}-keyboard.png")
    s.tree_text(f"{tag}-keyboard-tree", directory)
    current(field, "after activate", directory)
    # 1. typeText into the field with keyboard focus
    step(field, "type (typeText)", s.vo(f"{tag}-type", "POST", "/type", {"text": char}, directory=directory))
    # 2. the same character by its key of the on-screen keyboard, as a VoiceOver user types
    key = s.vo(f"{tag}-key", "POST", "/vo/activate", {"element": {"label": char, "timeout": 10}},
               timeout=90, directory=directory)
    step(field, f"key '{char}' (activate)", key)
    current(field, "after key", directory)
    # 3. deletion: typeText of backspace, then the delete key
    step(field, "delete (typeText)", s.vo(f"{tag}-del", "POST", "/type", {"text": "\b"}, directory=directory))
    step(field, "delete key (activate)",
         s.vo(f"{tag}-delkey", "POST", "/vo/activate", {"element": {"label": "delete", "timeout": 10}},
              timeout=90, directory=directory))
    current(field, "after delete", directory)
    s.screenshot(directory / f"{tag}-after-delete.png")
    # 4. the caret: rotor to Characters, then a swipe up and down (VoiceOver moves the caret and
    # reads the character it passes in a text field being edited)
    rotor = step(field, "rotor Characters", s.vo(f"{tag}-rotor-chars", "POST", "/vo/rotor",
                                                   {"item": "Characters"}, timeout=120, directory=directory))
    if not s.failed(rotor):
        step(field, "swipe up (Characters)", s.vo(f"{tag}-chars-up", "POST", "/swipe", {"direction": "up"},
                                                  timeout=60, directory=directory))
        step(field, "swipe down (Characters)", s.vo(f"{tag}-chars-down", "POST", "/swipe",
                                                    {"direction": "down"}, timeout=60, directory=directory))
    # 5. the Edit rotor: is it there, and what does a swipe in it read (Select, Select All, Paste...)
    edit = step(field, "rotor Edit", s.vo(f"{tag}-rotor-edit", "POST", "/vo/rotor", {"item": "Edit"},
                                          timeout=120, directory=directory))
    if not s.failed(edit):
        step(field, "swipe down (Edit)", s.vo(f"{tag}-edit-down", "POST", "/swipe", {"direction": "down"},
                                              timeout=60, directory=directory))
    s.screenshot(directory / f"{tag}-end.png")


def control():
    """The native field: the search field of the Settings app."""
    directory = OUT / "control"
    directory.mkdir(exist_ok=True)
    field = "native search field"
    try:
        session = s.vo("session", "POST", "/session", {"bundleId": SETTINGS_APP, "voiceOver": True},
                       timeout=600, directory=directory)
        step(field, "session", session)
        if s.failed(session):
            return
        time.sleep(10)
        s.screenshot(directory / "settings.png")
        s.tree_text("settings-tree", directory)
        for label in ("Search", "Search Settings"):
            answer = s.vo("activate-search", "POST", "/vo/activate", {"element": {"label": label, "timeout": 20}},
                          timeout=90, directory=directory)
            step(field, f"activate '{label}'", answer)
            if not s.failed(answer):
                break
        else:
            REPORT["errors"].append("control: no search field to activate in the Settings app")
            return
        time.sleep(3)
        edit_steps(field, directory, LETTER)
    except Exception as exc:
        REPORT["errors"].append(f"control: {exc}")
        traceback.print_exc()
    finally:
        s.vo("terminate-settings", "POST", "/app/terminate", {"bundleId": SETTINGS_APP}, timeout=60,
             directory=directory)
        save()


def qz():
    """Fields of QZ in General Options of the new look: Nickname (text) and Player Age (number)."""
    look = "modern"
    directory = OUT / look
    directory.mkdir(exist_ok=True)
    try:
        s.install(look, True, directory)
        session = s.vo("session", "POST", "/session",
                       {"bundleId": s.BID, "voiceOver": True, "environment": {"QZ_DUO_SMOKE": "1"}},
                       timeout=600, directory=directory)
        step("qz", "session", session)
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
        for field, label, char in (("Nickname", f"Nickname: {s.NICKNAME}", LETTER),
                                   ("Player Age", "Player Age: 35", DIGIT)):
            focus = step(field, "focus", s.vo(f"{field}-focus", "POST", "/vo/focus",
                                               {"element": {"label": label, "timeout": 10}}, directory=directory))
            if s.failed(focus):
                continue
            opened = step(field, "activate", s.vo(f"{field}-activate", "POST", "/vo/activate",
                                                   {"element": {"label": label, "timeout": 10}},
                                                   timeout=90, directory=directory))
            if s.failed(opened):
                continue
            time.sleep(3)
            edit_steps(field, directory, char)
            # the keyboard down before the next field: Done/Return key, else a tap elsewhere is left out
            for key in ("Done", "Return", "return"):
                if not s.failed(s.vo(f"{field}-close-{key}", "POST", "/vo/activate",
                                     {"element": {"label": key, "timeout": 5}}, timeout=60, directory=directory)):
                    break
            time.sleep(3)
    except Exception as exc:
        REPORT["errors"].append(f"qz: {exc}")
        traceback.print_exc()
    finally:
        s.vo("terminate", "POST", "/app/terminate", {"bundleId": s.BID}, timeout=60, directory=directory)
        save()


def summary():
    lines = ["### T-1106 VoiceOver editing probe", "",
             "| Field | Step | utterance / heard | value | error or note |", "|---|---|---|---|---|"]
    for item in REPORT["steps"]:
        a = item["answer"]
        said = a.get("heard") if "heard" in a else a.get("utterance")
        err = a.get("error") or a.get("note") or ""
        cell = lambda v: json.dumps(v, ensure_ascii=False).replace("|", "/")[:200] if v not in (None, "") else ""
        lines.append(f"| {item['field']} | {item['step']} | {cell(said)} | {cell(a.get('value'))} | {cell(err)} |")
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
    control()
    qz()


if __name__ == "__main__":
    ran = False
    try:
        main()
        ran = True
    except Exception as exc:
        REPORT["errors"].append(str(exc))
        traceback.print_exc()
    finally:
        if s.TOKEN:
            try:
                s.vo("shutdown", "POST", "/shutdown", timeout=30)
            except Exception as exc:
                print(f"vofocus shutdown: {exc}", flush=True)
        if s.RUNNER and s.RUNNER.poll() is None:
            time.sleep(10)
            s.RUNNER.terminate()
        if s.UDID:
            for command in ("shutdown", "delete"):
                try:
                    s.sim(command, s.UDID, timeout=120)
                except Exception as exc:
                    print(f"simulator cleanup {command}: {exc}")
        save()
        summary()
        sys.exit(0 if ran and REPORT["steps"] else 1)
