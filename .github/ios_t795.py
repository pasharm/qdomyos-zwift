"""Test only (T-795): the open drawer of the modern look, dark theme, profile "Ciao Pippo" - a frame for the
measure of the profile chip (the text against the middle of the chip and the icon). The variant (Bold Text,
Italian, Dynamic Type) is set by the workflow before the start; this walk is the same for all of them.

usage: ios_t795.py <idb> <udid> <out_dir> <prefix>
The menu button of the modern look is "Main menu"; "Workouts History" is a drawer entry, the landing of the
open drawer (as in ios_t494.py). The drawer is closed by a tap right of it (x 385 of the 402 pt wide iPhone),
the landing - "Lap" of the home page. SUMMARY line and exit code by the library (iosnav.py, T-557).
"""
import os
import sys
import time

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from iosnav import init, shot, tap, tap_at, wait_for, page, summary, dismiss_alerts  # noqa: E402

init(*sys.argv[1:5])

dismiss_alerts()
ok = wait_for("Lap", exact=True)
time.sleep(5)
shot("01-home")
page("home", ok)

ok = tap("Main menu", "Workouts History")
time.sleep(3)
shot("02-drawer-open")
page("drawer-open", ok)

ok = tap_at(385, 400, "Lap", "right of the drawer")
time.sleep(3)
shot("03-drawer-closed")
page("drawer-closed", ok)
sys.exit(summary())
