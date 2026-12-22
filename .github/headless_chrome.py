"""Disposable Chrome/Edge profile that does not count as a wrong Windows password.

    from headless_chrome import seed_profile
    seed_profile(profile_dir)          # before chrome --user-data-dir=<profile_dir>

    python tools/headless_chrome.py <profile_dir> [...]   # the same from Node or a shell script

Why (T-621). On the first start of a profile Chrome checks whether the Windows password is blank:
LogonUser(user, ".", "") – Windows logs event 4625 and counts it as a wrong password. With
the lockout policy of this machine (10 wrong passwords – 10 minutes) ten runs of a check in a
minute locked the account on 20.11.2026.

When Chrome checks (chrome/browser/password_manager/password_manager_util_win.cc,
CheckBlankPasswordWithPrefs): the time of the last password change is Now - usri1_password_age;
LogonUser runs only when it is later than password_manager.os_password_last_changed of
<profile>/Local State, or that value is missing. So a fresh profile gets Local State with the
current time there: the password was changed before now, and no check runs. Chrome then rewrites
the value as the computed time + 1 s – see password_was_checked().
"""
import json
import time
from pathlib import Path

# base::Time internal value: microseconds since 1601-01-01 UTC
EPOCH_1601_TO_1970_S = 11644473600

# Every launch with a disposable profile takes this flag. Windows registers external extensions (IDM, Adobe, TeraBox)
# for Chrome; a new profile unpacks them into %TEMP% (scoped_dir*, *.tmp), and a Chrome that is killed leaves them
# there: 42 MB after a run of 7 s, 23 GB in C:\Temp by 22.12.2026 (T-256). test_headless_chrome.py checks the callers.
NO_EXTENSIONS = "--disable-extensions"


def chrome_time(unix_seconds=None):
    """unix_seconds (now by default) as Chrome writes times to prefs: a string of microseconds since 1601."""
    t = time.time() if unix_seconds is None else unix_seconds
    return str(int((t + EPOCH_1601_TO_1970_S) * 1_000_000))


def seed_profile(profile, now=None):
    """Make profile (a --user-data-dir) and put the password keys into its Local State.
    Keys already present are kept (a profile Chrome has run in); other keys of the file too.
    Returns the os_password_last_changed value the profile has now."""
    profile = Path(profile)
    profile.mkdir(parents=True, exist_ok=True)
    state_file = profile / "Local State"
    state = {}
    if state_file.exists():
        # OSError (the file is held by a running browser) goes up: rewriting it would drop the rest
        try:
            state = json.loads(state_file.read_text(encoding="utf-8"))
        except ValueError:
            state = {}
        if not isinstance(state, dict):
            state = {}
    pm = state.get("password_manager")
    if not isinstance(pm, dict):
        pm = {}
    # Chrome reads the value as int64 from a string only: a number or "0" means "never checked"
    last = pm.get("os_password_last_changed")
    valid = isinstance(last, str) and last.isdigit() and int(last) > 0
    if not valid or not isinstance(pm.get("os_password_blank"), bool):
        pm["os_password_blank"] = False
        pm["os_password_last_changed"] = chrome_time(now)
        state["password_manager"] = pm
        state_file.write_text(json.dumps(state), encoding="utf-8")
    return pm["os_password_last_changed"]


def password_was_checked(seeded, after):
    """True when Chrome ran the blank password check in a profile seeded with `seeded`:
    after a run it stores the computed change time + 1 s, and it checks only when the computed
    time is later than the stored one. after – the value from Local State after the run."""
    return int(after) - 1_000_000 > int(seeded)


def main(argv):
    if not argv or any(a.startswith("-") for a in argv):
        print(__doc__)
        return 2
    for p in argv:
        print(f"{p}: os_password_last_changed {seed_profile(p)}")
    return 0


if __name__ == "__main__":
    import sys
    sys.exit(main(sys.argv[1:]))
