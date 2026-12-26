"""Translation before/after: the app in one language on the home screen, the menu and Settings.

Copy for another language: change LANG and the label pairs below (English source, translation in
the candidate .ts). The baseline must show the English label, the candidate the translation."""
import json
import time
from android_ui_test import adb, bounds_coordinates, shell, wait_for

LANG = "lt"
# Letters English labels never use; the candidate's Settings page must show many labels with them.
LETTERS = set("ąčęėįšųūžĄČĘĖĮŠŲŪŽ")
# The least number of such labels on the first screen of Settings; compare() checks the growth.
MIN_LABELS = 2
# (English, translation): untranslated on the baseline, translated on the candidate.
SETTINGS_ENTRY = ("Settings", "Nustatymai")
GENERAL_OPTIONS = ("General Options", "Bendrosios parinktys")
# The menu button: "◄" in the classic look, its accessible name in the modern look.
MENU_BUTTON = ("◄", "Main menu", "Pagrindinis meniu")
# On master since 12.2026 a collapsible section of the Settings page is named "<title>, Collapsed"
# or "<title>, Expanded" for accessibility (UiSectionHeader.qml), the state in the app language;
# titles are compared without it.
STATES = ("Collapsed", "Expanded", "Suskleista", "Išskleista")


def bare(text):
    head, sep, tail = text.rpartition(", ")
    return head if sep and tail in STATES else text


def cases(fixtures):
    yield "classic", False
    yield "modern", True


def prepare(ui, modern):
    ui.configure("[General]\nskipLocationServicesDialog=true\nui_modern=%s\n"
                 "ui_modern_new_install_checked=true\napp_language=%s\n"
                 "applewatch_fakedevice=true\nbluetooth_lastdevice_name=Fake\nlog_debug=true\n"
                 "template_inner_QZWS_port=6666\nmiles_unit=false\n"
                 % ("true" if modern else "false", LANG))


def labels(ui):
    found = []
    for node in ui.tree().iter("node"):
        bounds = bounds_coordinates(node.get("bounds", ""))
        if len(bounds) == 4 and bounds[2] > bounds[0] and bounds[3] > bounds[1]:
            for key in ("text", "content-desc"):
                value = node.get(key, "").strip()
                if value:
                    found.append(bare(value))
    return found


def native(text):
    return any(c in LETTERS for c in text)


def expect(ui, pair, where):
    english, translated = pair
    want, other = (english, translated) if ui.variant == "before" else (translated, english)
    seen = labels(ui)
    assert want in seen, f"{where}: '{want}' not shown ({ui.variant})"
    assert other not in seen, f"{where}: '{other}' shown ({ui.variant})"


def open_entry(ui, pair):
    """The entry on the screen in the open menu; the modern menu puts Settings below the end of a
    360x640 dp screen, so drag the menu column up until it shows."""
    try:
        wait_for(lambda: ui.node_point(lambda t: t in pair), "menu entry", 8)
        return True
    except RuntimeError:
        pass
    for _ in range(3):
        shell("input", "swipe", 150, 1100, 150, 450, 600)
        time.sleep(2)
        if ui.node_point(lambda t: t in pair):
            return True
    return False


def check_language_list(ui):
    """The App Language list is in General Options: the app logs the languages it offers when the
    list is made. The candidate offers LANG, the baseline does not."""
    ui.tap(lambda t: bare(t) in GENERAL_OPTIONS, "General Options")

    def offered():
        lines = [x for x in adb("logcat", "-d", check=False, timeout=60).decode("utf-8", "replace").splitlines()
                 if "Translated app languages:" in x]
        return lines[-1] if lines else None

    line = wait_for(offered, "the list of app languages in the log", 40)
    assert '"it"' in line, f"no languages in: {line}"
    assert (f'"{LANG}"' in line) == (ui.variant == "after"), f"App Language, {ui.variant}: {line}"
    print(f"{ui.variant} verified: {LANG} offered in App Language: {ui.variant == 'after'}")


def run(ui, modern):
    wait_for(lambda: ui.node_point(lambda t: t in MENU_BUTTON), "menu button on the home screen", 40)
    time.sleep(2)
    ui.shot("home")
    home = labels(ui)
    for _ in range(3):
        ui.tap(lambda t: t in MENU_BUTTON, "menu button")
        if open_entry(ui, SETTINGS_ENTRY):
            break
        shell("input", "keyevent", "KEYCODE_BACK")
        time.sleep(2)
    else:
        raise RuntimeError("The menu did not show the Settings entry")
    time.sleep(1)
    ui.shot("menu")
    expect(ui, SETTINGS_ENTRY, "menu")
    menu = labels(ui)
    ui.tap(lambda t: t in SETTINGS_ENTRY, "Settings entry")
    wait_for(lambda: ui.node_point(lambda t: bare(t) in GENERAL_OPTIONS), "Settings page", 30)
    time.sleep(2)
    ui.shot("settings")
    expect(ui, GENERAL_OPTIONS, "Settings")
    settings = labels(ui)
    count = sum(1 for t in settings if native(t))
    if ui.variant == "after":
        assert count >= MIN_LABELS, f"Settings: {count} labels in {LANG}, expected {MIN_LABELS} or more"
    (ui.out / f"{ui.variant}-labels.json").write_text(json.dumps(
        {"home": home, "menu": menu, "settings": settings, "settings_native": count},
        ensure_ascii=False, indent=2), encoding="utf-8")
    print(f"{ui.variant} verified: {count} labels in {LANG} on Settings")
    check_language_list(ui)


def compare(root):
    for case in ("classic", "modern"):
        before, after = [json.loads((root / case / f"{v}-labels.json").read_text(encoding="utf-8"))
                         for v in ("before", "after")]
        assert after["settings_native"] > before["settings_native"], \
            f"{case}: Settings shows no more {LANG} labels after the change"
