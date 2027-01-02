#!/usr/bin/env python3
"""Check the tiles of src/MachineTypes.js against homeform::fillTiles().

The page of the tiles shows the ones for one kind of machine (MachineFilter.qml). The home page lays out the tiles in a
branch of its own for every kind of device, so a tile is for a kind when the branch of that kind reads its switch.
MachineTypes.js has to list every tile that some of the four kinds lack, with the kinds that have it, and nothing else.
A switch that no branch reads by its key (it belongs to another tile) is shown for every kind and is not listed.

In src/settings.qml a setting names its kinds itself (machines: "bike rower"). A misspelt kind would hide the setting for
everyone, one in a section without MachineRows would never be hidden, and MachineRows writes over a "visible" of the
setting ("property bool wanted" is for that), so these are checked too. The sections SharedSettings takes its
settings from (homes: [...]) hide as a whole: there the kinds say who else the setting is for, all four may be named. A
section inside them has to name its kinds too, or SharedSettings does not look into it.

Usage: python3 tools/check_machine_tiles.py   (from the repository root)
"""
import sys

KINDS = {"BIKE": "bike", "TREADMILL": "treadmill", "ROWING": "rower", "ELLIPTICAL": "elliptical"}
ORDER = ["bike", "treadmill", "rower", "elliptical"]
BRANCH = "bluetoothManager->device()->deviceType() == "
KEY = "QZSettings::tile_"


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read().splitlines()


def branch_keys(lines):
    """{switch of a tile: kinds} by the branches of fillTiles(), and the kinds found"""
    keys, kinds = {}, []
    inside, kind = False, None
    for line in lines:
        if line.startswith("bool homeform::fillTiles("):
            inside = True
        elif inside and line.startswith("}"):
            break
        if not inside:
            continue
        if "if (" in line and BRANCH in line:
            kind = KINDS.get(line.split(BRANCH, 1)[1].split(")")[0].strip())
            if kind:
                kinds.append(kind)
        for part in line.split(KEY)[1:]:
            key = "tile_" + part.split(",")[0].split(")")[0]
            if kind and key.endswith("_enabled"):
                keys.setdefault(key, set()).add(kind)
    return keys, kinds


def listed_keys(lines):
    keys = {}
    inside = False
    for line in lines:
        if line.startswith("var tiles = {"):
            inside = True
        elif inside and line.startswith("}"):
            break
        elif inside and ":" in line:
            key, kinds = line.split(":", 1)
            keys[key.strip()] = kinds.strip().rstrip(",").strip('"').split(" ")
    return keys


def quoted(text):
    return text.split('"')[1::2]


def names_kinds(lines, start, indent):
    """The section whose content starts at this line has machines among its properties above"""
    for line in reversed(lines[:start - 1]):
        deep = len(line) - len(line.lstrip())
        if line.strip() and deep < indent:
            break
        if deep == indent and line.strip().startswith("machines:"):
            return True
    return False


def settings_errors(lines):
    """The kinds the settings name, and the sections that name some without MachineRows"""
    errors, count = [], 0
    # [indent of the column, line, settings with kinds, MachineRows in it]; the file keeps an element deeper than its parent
    columns = []
    homes = [name.strip() for line in lines if line.strip().startswith("homes: [")
             for name in line.split("[", 1)[1].split("]", 1)[0].split(",")]
    home = None  # the indent inside the section of homes being read
    for number, line in enumerate(lines, 1):
        text = line.strip()
        if not text:
            continue
        indent = len(line) - len(line.lstrip())
        if text.startswith("id:") and text[3:].strip() in homes:
            home = indent
        elif home is not None and text.startswith("}") and len(line.expandtabs(4)) - len(line.expandtabs(4).lstrip()) < home:
            home = None
        while columns and text.startswith("}") and indent <= columns[-1][0]:
            deep, start, marked, rows = columns.pop()
            if marked and home is not None and deep > home and not names_kinds(lines, start, deep):
                errors.append("%d: %d settings with machines in a section without machines of its own" % (start, marked))
            if marked and not rows and home is None:
                errors.append("%d: %d settings with machines, no MachineRows at the end of the section" % (start, marked))
        if text.startswith("accordionContent: ColumnLayout {"):
            columns.append([indent, number, 0, False])
        elif text.startswith("MachineRows {") and columns:
            columns[-1][3] = True
        elif text.startswith("property string machines:"):
            count += 1
            if columns:
                columns[-1][2] += 1
            # the other properties of this setting, above the line and below it
            for step in (-1, 1):
                other = number + step
                while 0 < other <= len(lines):
                    beside = lines[other - 1]
                    deep = len(beside) - len(beside.lstrip())
                    if beside.strip() and deep < indent:
                        break
                    if deep == indent and beside.strip().startswith("visible:"):
                        errors.append("%d: visible of a setting with machines, use property bool wanted" % other)
                    other += step
        elif text.startswith("machines:") and not lines[number].strip().startswith("machineFilter:"):
            # a section inside a section: MachineRows gives it the filter
            count += 1
            if columns:
                columns[-1][2] += 1
        if text.startswith(("property string machines:", "machines:")):
            value = text.split("machines:", 1)[1]
            # settings.x ? "" : "bike", settings.x === "Disabled" ? "bike" : ""
            for kinds in quoted(value.split("?", 1)[-1]):
                names = kinds.split(" ") if kinds else []
                if names != [k for k in ORDER if k in names] or len(names) == len(ORDER) and home is None:
                    errors.append('%d: "%s" - some of "%s", in this order' % (number, kinds, " ".join(ORDER)))
    return errors, count


def main():
    keys, kinds = branch_keys(read("src/homeform.cpp"))
    if sorted(kinds) != sorted(ORDER):
        print("src/homeform.cpp: the branches of fillTiles() are not the four kinds: %s" % kinds)
        return 1
    listed = listed_keys(read("src/MachineTypes.js"))
    errors = []
    for key in sorted(set(keys) | set(listed)):
        want = [k for k in ORDER if k in keys.get(key, set())]
        have = listed.get(key)
        if key not in keys:
            errors.append("%s: no branch of fillTiles() has this tile" % key)
        elif len(want) == len(ORDER):
            if have is not None:
                errors.append("%s: every kind has this tile, leave it out of the list" % key)
        elif have is None:
            errors.append('%s: add it to the list: "%s"' % (key, " ".join(want)))
        elif sorted(have) != sorted(want):
            errors.append('%s: "%s", fillTiles() has it for "%s"' % (key, " ".join(have), " ".join(want)))
    for e in errors:
        print("src/MachineTypes.js: " + e)
    print("%d tiles, %d listed, %d errors" % (len(keys), len(listed), len(errors)))
    wrong, count = settings_errors(read("src/settings.qml"))
    for e in wrong:
        print("src/settings.qml:" + e)
    print("%d settings with machines, %d errors" % (count, len(wrong)))
    return 1 if errors or wrong or not keys or not count else 0


if __name__ == "__main__":
    sys.exit(main())
