"""Test only (T-853, the variants branch): wait for the PiP variants drawn off screen by the TEMP-LOG.

usage: ios_t853.py <idb> <udid> <out_dir> <prefix> <look> <caches_dir>
  The simulator shows no PiP button (run 47888122879: not in the tree - the PiP is not supported there), so no
  taps: the home page ("Lap"), then the second set of variants (<caches_dir>/t853-var-b-*.png, the 60th update with
  metrics) is waited for. The Home button is not pressed: idb ui button HOME hung until the step limit in run
  47888717819, and the frames were never copied.
Prints "SUMMARY ..."; exit code 1 when a step missed.
"""
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from iosnav import init, shot, say, wait_for, page, summary  # noqa: E402

init(*sys.argv[1:5])
CACHES = sys.argv[6] if len(sys.argv) > 6 else ""
# 1 author + 3 variants x 3 palettes (T853SaveVariants of ios_floating_metrics.mm)
PER_SET = 10


def variants(moment):
    try:
        return sorted(f for f in os.listdir(CACHES) if f.startswith(f"t853-var-{moment}-"))
    except OSError:
        return []


def wait_set(moment, timeout):
    end = time.time() + timeout
    while time.time() < end:
        if len(variants(moment)) >= PER_SET:
            say(f"set {moment}:", variants(moment))
            return True
        time.sleep(5)
    say(f"!! set {moment}: {variants(moment)} in {timeout} s")
    return False


page("home", wait_for("Lap", 1500, exact=True))
shot("home", with_tree=False)
page("variants-a", wait_set("a", 300))
page("variants-b", wait_set("b", 300))
sys.exit(summary(3))
