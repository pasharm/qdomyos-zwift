"""test only: where does QZ open its window on macOS, with and without a saved place

usage: window_state_mac.py <qdomyos-zwift.app> <folder for the evidence>
Each case: the saved values are set, QZ is started, its window is measured until it closes itself (QZ_CI_GUI_SMOKE_TEST,
5 s after the start), the values it left are read.
"""
import os
import subprocess
import sys
import time

DOMAIN = "com.roberto-viola.qDomyos-Zwift-window"
SWIFT = """
import CoreGraphics
import Foundation
let pid = Int(CommandLine.arguments[1])!
var last = ""
setvbuf(stdout, nil, _IOLBF, 0)
let main = CGDisplayBounds(CGMainDisplayID())
print("screen", Int(main.width), Int(main.height))
while kill(pid_t(pid), 0) == 0 {
    let all = CGWindowListCopyWindowInfo([.optionOnScreenOnly], kCGNullWindowID) as? [[String: Any]] ?? []
    var now: [String] = []
    for w in all where (w["kCGWindowOwnerPID"] as? Int) == pid && (w["kCGWindowLayer"] as? Int) == 0 {
        let b = w["kCGWindowBounds"] as! [String: Any]
        now.append(["X", "Y", "Width", "Height"].map { String((b[$0] as! NSNumber).intValue) }.joined(separator: " "))
    }
    let text = now.joined(separator: " | ")
    if text != last && !text.isEmpty { print(text); last = text }
    usleep(100000)
}
"""
SAVED = ["-string", "@Rect(200 150 700 500)"]
CASES = [  # name, geometry, maximized
    ("nothing saved", None, None),
    ("saved, not maximized", SAVED, "false"),
    ("saved, maximized", SAVED, "true"),
    ("saved outside of the screen", ["-string", "@Rect(5000 4000 700 500)"], "false"),
]


def defaults(*args):
    r = subprocess.run(["defaults", *args], capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 else None


def saved():
    return [defaults("read", DOMAIN, k) for k in ("geometry", "titleHeight", "maximized")]


def main():
    app, out = os.path.abspath(sys.argv[1]), os.path.abspath(sys.argv[2])
    os.makedirs(out, exist_ok=True)
    source, tool = os.path.join(out, "bounds.swift"), os.path.join(out, "bounds")
    with open(source, "w") as f:
        f.write(SWIFT)
    subprocess.run(["swiftc", source, "-o", tool], check=True)
    binary = os.path.join(app, "Contents/MacOS/qdomyos-zwift")
    env = dict(os.environ, QZ_CI_GUI_SMOKE_TEST="1")
    bad, rows = 0, []
    for n, (name, geometry, maximized) in enumerate(CASES):
        defaults("delete", DOMAIN)
        if geometry:
            defaults("write", DOMAIN, "geometry", *geometry)
            defaults("write", DOMAIN, "titleHeight", "-int", "28")
            defaults("write", DOMAIN, "maximized", "-string", maximized)
        before = saved()
        with open(os.path.join(out, "qz-%d.log" % n), "wb") as log:
            qz = subprocess.Popen([binary, "-qml", "-no-virtual-device-bluetooth"], env=env, stdout=log, stderr=log)
            look = subprocess.Popen([tool, str(qz.pid)], stdout=subprocess.PIPE, text=True)
            time.sleep(4)
            subprocess.run(["screencapture", "-x", os.path.join(out, "screen-%d.png" % n)])
            try:
                code = qz.wait(90)
            except subprocess.TimeoutExpired:
                qz.kill()
                code = "did not close in 94 s"
                qz.wait()
            seen = look.communicate(timeout=20)[0].split("\n")
        screen, places = seen[0], [x for x in seen[1:] if x]
        after = saved()
        rows.append((name, before, places, after, code, screen))
        print("%s\n  saved before: %s\n  %s, windows: %s\n  saved after: %s, exit code %s"
              % (name, before, screen, places, after, code), flush=True)
        if code != 0 or not places:
            bad += 1
            print("  !! no window seen or a bad exit")
        elif maximized == "false":
            x, y, w, h = (int(v) for v in places[-1].split(" | ")[0].split())
            sw, sh = (int(v) for v in screen.split()[1:])
            if n == 1:
                # the bounds of macOS have the title bar in them, the saved ones do not
                good = (x, w) == (200, 700) and abs(y + h - 650) <= 1 and 500 <= h <= 540
            else:
                good = x >= 0 and y >= 0 and x + w <= sw and y + h <= sh and w == 700
            bad += not good
            print("  %s" % ("OK" if good else "!! not the expected place"))
    domains = defaults("domains") or ""  # is the name of the domain above right?
    print("domains of QZ: %s" % [d for d in domains.split(", ") if "viola" in d.lower()])
    print("bad cases: %d of %d" % (bad, len(CASES)))
    return 1 if bad else 0


if __name__ == "__main__":
    sys.exit(main())
