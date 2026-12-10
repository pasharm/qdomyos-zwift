"""T-963: a summary of a vofocus /vo/walk answer for the RESULT lines of the probe.

python3 t963_walk.py <walk.json> <tag>
Prints "RESULT <tag>: walk answered, N stops, loopsBackTo X, reachedEnd Y; first: ..." (or the error) and writes
the stops one per line, numbered, to <walk>.txt. loopsBackTo is the index VoiceOver came back to after the last
stop - a cursor that jumps back (T-942, item 1).
"""
import json
import sys


def summary(d, tag):
    if not isinstance(d, dict):
        return "RESULT %s: walk answered, not an object" % tag, []
    if "error" in d:
        e = d["error"] if isinstance(d["error"], dict) else {"message": str(d["error"])}
        return "RESULT %s: walk failed: %s %s" % (tag, e.get("code", ""), e.get("message", "")), []
    stops = [s if isinstance(s, str) else json.dumps(s, ensure_ascii=False) for s in d.get("stops", [])]
    line = "RESULT %s: walk answered, %d stops, loopsBackTo %s, reachedEnd %s; first: %s" % (
        tag, len(stops), d.get("loopsBackTo"), d.get("reachedEnd"), " | ".join(stops[:10]))
    return line, stops


def main(path, tag):
    try:
        with open(path, encoding="utf-8") as f:
            d = json.load(f)
    except Exception as e:  # an empty file after curl -m, a proxy page
        print("RESULT %s: walk answered, not JSON: %s" % (tag, e))
        return
    line, stops = summary(d, tag)
    print(line)
    if stops:
        with open(path[:-5] + ".txt" if path.endswith(".json") else path + ".txt", "w", encoding="utf-8") as f:
            f.write("".join("%d\t%s\n" % (i, s) for i, s in enumerate(stops)))


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
