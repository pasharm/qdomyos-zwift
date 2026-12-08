"""Translation before/after (T-875, Indonesian): the app in Indonesian on the home screen, the menu
and Settings. Made from translation_vi.py of T-876: the same steps and assertions.

Indonesian has no letters of its own (plain Latin), so a label counts as Indonesian by its words
(ID_WORDS: words of the Settings page labels in qdomyos-zwift_id.ts that are not English).
The baseline (master) must show the English label, the candidate the translation."""
import json
import re
import time
from android_ui_test import bounds_coordinates, shell, wait_for

LANG = "id"
# Words of the Settings page labels in the candidate .ts ("Opsi umum", "Opsi sepeda", "Opsi detak
# jantung", "Pengaturan profil ...", "Opsi ubin", "Opsi program latihan" ...), none an English word
# ("program" is left out: it is English too).
ID_WORDS = {"opsi", "umum", "pengaturan", "sepeda", "detak", "jantung", "daya", "dari", "zona",
            "ubin", "latihan", "profil", "jelajah", "tanjakan", "mesin", "dayung",
            "aktifkan", "kecepatan", "kemiringan", "resistansi", "perangkat"}
MIN_LABELS = 5  # what fits on a 360x640 dp screen at 170 % text
# (English, translation): untranslated on the baseline, translated on the candidate.
SETTINGS_ENTRY = ("Settings", "Pengaturan")
GENERAL_OPTIONS = ("General Options", "Opsi umum")
# The menu button: "◄" in the classic look, its accessible name in the modern look ("Main menu"
# is already "Menu utama" on master).
MENU_BUTTON = ("◄", "Main menu", "Menu utama")


def cases(fixtures):
    yield "classic", False
    yield "modern", True


def prepare(ui, modern):
    ui.configure("[General]\nskipLocationServicesDialog=true\nui_modern=%s\n"
                 "ui_modern_new_install_checked=true\napp_language=%s\n"
                 "applewatch_fakedevice=true\nbluetooth_lastdevice_name=Fake\n"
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
                    found.append(value)
    return found


def native(text):
    return any(w in ID_WORDS for w in re.findall(r"[a-z]+", text.lower()))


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
    wait_for(lambda: ui.node_point(lambda t: t in GENERAL_OPTIONS), "Settings page", 30)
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


def compare(root):
    for case in ("classic", "modern"):
        before, after = [json.loads((root / case / f"{v}-labels.json").read_text(encoding="utf-8"))
                         for v in ("before", "after")]
        assert after["settings_native"] > before["settings_native"], \
            f"{case}: Settings shows no more {LANG} labels after the change"
