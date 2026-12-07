"""Test only (T-853, the head branch): wait for the PiP frames of the edit drawn off screen by the TEMP-LOG.

usage: ios_t853.py <idb> <udid> <out_dir> <prefix> <look> <caches_dir>
  The simulator shows no PiP button (run 47888122879), so no taps: the home page ("Lap"), then the frames saved by
  ios_floating_metrics.mm of this branch in <caches_dir>: t853-head-f10/f20 (one page, zone colours forced on
  some tiles by homeform) and t853-head-p0/p1 (after 40 updates the metrics are copied up to 15 - two pages).
  The Home button is not pressed: it hung until the step limit in run 47888717819.
Prints "SUMMARY ..."; exit code 1 when a step missed.
"""
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from iosnav import init, shot, say, wait_for, page, summary  # noqa: E402

init(*sys.argv[1:5])
CACHES = sys.argv[6] if len(sys.argv) > 6 else ""


def saved():
    try:
        return sorted(f for f in os.listdir(CACHES) if f.startswith("t853-head-"))
    except OSError:
        return []


def wait_files(names, timeout):
    end = time.time() + timeout
    while time.time() < end:
        if all(n in saved() for n in names):
            say("saved:", saved())
            return True
        time.sleep(5)
    say(f"!! {names}: have {saved()} after {timeout} s")
    return False


page("home", wait_for("Lap", 1500, exact=True))
shot("home", with_tree=False)
page("one-page", wait_files(["t853-head-f10.png", "t853-head-f20.png"], 300))
page("two-pages", wait_files(["t853-head-p0.png", "t853-head-p1.png"], 300))
sys.exit(summary(3))
