"""T-949/T-950: where an element of a vofocus /tree is, for the RESULT lines of the probe.

python3 t949_tree.py focus <tree.json> <current.json> <walk.txt> <tag>
    The element VoiceOver is on, twice: by the last stop of the walk (<walk.txt>, lines "N<TAB>utterance" of
    t963_walk.py) and by the last utterance of VoiceOver (/vo/current) - they differ when VoiceOver said something
    else after the walk (a header shown by the scroll). For each: the elements of the tree with the longest label
    the utterance starts with (an utterance is the label, then the trait and the hint), all of them when there
    are several (AMBIGUOUS), each with its frame and where it is against the window (the frame of the root).
python3 t949_tree.py find <tree.json> <label> <tag>
    Every element whose label is exactly <label>: frame and the same verdict; "none" when there is none.
"""
import json
import sys

EDGE = 24  # an element showing less than this much of its height inside the window is not on screen


def elements(x, out):
    if isinstance(x, dict):
        if isinstance(x.get("label"), str) and isinstance(x.get("frame"), list) and len(x["frame"]) == 4:
            out.append((x["label"], x["frame"]))
        for v in x.get("children", []) or []:
            elements(v, out)
    elif isinstance(x, list):
        for v in x:
            elements(v, out)
    return out


def verdict(frame, root):
    y, h = frame[1], frame[3]
    top, bottom = root[1], root[1] + root[3]
    if y + h <= top + min(EDGE, h):
        return "above the screen"
    if y >= bottom - min(EDGE, h):
        return "below the screen"
    return "on screen"


def load(path):
    try:
        with open(path, encoding="utf-8") as f:
            return json.load(f)
    except Exception as e:  # an empty file after curl -m, an error page
        return e


def last_stop(path):
    try:
        with open(path, encoding="utf-8") as f:
            lines = [l.rstrip("\n") for l in f if l.strip()]
    except OSError:
        return None
    if not lines:
        return None
    return lines[-1].split("\t", 1)[-1]


def match(d, said):
    """The elements with the longest label that said starts with: (label, [frames])."""
    best, frames = "", []
    for label, frame in elements(d, []):
        if not label or not said.startswith(label):
            continue
        if len(label) > len(best):
            best, frames = label, [frame]
        elif label == best:
            frames.append(frame)
    return best, frames


def describe(d, said, what):
    root = d.get("frame") or [0, 0, 0, 0]
    if not isinstance(said, str) or not said:
        return "%s: none" % what
    label, frames = match(d, said)
    if not frames:
        return "%s \"%s\" - no element of the tree" % (what, said[:100])
    where = "; ".join("y %s h %s - %s" % (f[1], f[3], verdict(f, root)) for f in frames)
    return "%s \"%s\"%s %s" % (what, label[:80], " AMBIGUOUS" if len(frames) > 1 else "", where)


def focus(tree, current, walk, tag):
    d = load(tree)
    if not isinstance(d, dict):
        return "RESULT %s: no tree (%s)" % (tag, tree)
    c = load(current)
    said = c.get("utterance") if isinstance(c, dict) else None
    stop = last_stop(walk)
    parts = [describe(d, stop, "last stop"), describe(d, said, "now")]
    if stop and said and stop != said:
        parts.append("DIFFER")
    return "RESULT %s (window h %s): %s" % (tag, (d.get("frame") or [0, 0, 0, 0])[3], " | ".join(parts))


def find(tree, label, tag):
    d = load(tree)
    if not isinstance(d, dict):
        return "RESULT %s: no tree (%s)" % (tag, tree)
    root = d.get("frame") or [0, 0, 0, 0]
    hits = [f for lab, f in elements(d, []) if lab == label]
    if not hits:
        return "RESULT %s: \"%s\" none in the tree" % (tag, label)
    return "RESULT %s: \"%s\" %s" % (tag, label, "; ".join("y %s h %s - %s" % (f[1], f[3], verdict(f, root))
                                                         for f in hits))


if __name__ == "__main__":
    if len(sys.argv) == 6 and sys.argv[1] == "focus":
        print(focus(sys.argv[2], sys.argv[3], sys.argv[4], sys.argv[5]))
    elif len(sys.argv) == 5 and sys.argv[1] == "find":
        print(find(sys.argv[2], sys.argv[3], sys.argv[4]))
    else:
        print(__doc__)
