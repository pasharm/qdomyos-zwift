# emu-lib: tools/emu/lib.sh sha e174348e09fd - edit there, then tools/emu/sync.py (T-505)
# Test only (T-505): the common functions of the emulator scenarios (.github/emu.sh of the emu branches).
# One source: tools/emu/lib.sh of the work folder; tools/emu/sync.py copies it with uifind.py, emu_frame.py
# and A11yDriver.java into .github/ of a branch. The scenario does
#     . .github/lib.sh; . .github/qz.sh
# and never copies or redefines these functions (check_emu_script.py: stale-lib, lib-override).
# Background and the defects of the old copies: notes/emu-lib-2026-11-10.md, notes/emu-tools-research-2026-11-10.md.
#
# steps.log lines (tools/emu/review_run.py reads them):
#   !! <what>                      a failure; FAILED=1 (the run is red at `finish`)
#   ~~ near <kind>: <what>         a near miss: the step passed, but only after a fix-up (scrolled
#                                  out of the header, waited for a moving screen, keyboard hidden,
#                                  a tap repeated, ACTION_CLICK fell back to a touch)
#   outcome <step>: ok|no-effect|wrong-screen|no-dump   what a tap did: the landing shown / nothing changed
#                                  on the screen / the screen changed, but not to the landing / the screen
#                                  changed and the dump failed - unknown, the fail-*.png frame says what it is
#   check <shot>: <what>: OK       a check passed; `finish` wants at least one
#   log '<text>': after N s ...    wait_log found the line of the app log: when it came
#   -- shot <name>                 a frame <name>.png with its dumps: dumps/<name>.xml after the frame,
#                                  dumps/pre/<name>.xml before it
# Rules for every function here: all variables local, a failure says "!!" and sets FAILED, the
# return code is 0/1 (wait_ui and find also 2 - two controls, 3 - hidden), no "|| true" on a step a
# conclusion rests on.
#
# Settings (before sourcing or before emu_init): PKG (the app), STEPLOG (steps.log), EMU_GH (.github -
# where uifind.py and the others are), EMU_PY (python3), EMU_POLL (3 - seconds of one look at the
# screen: a dump takes ~2.3 s on API 35), EMU_FAST (tests: no sleep), EMU_MASKS ("x1,y1,x2,y2 ..." -
# frame areas that change by themselves: clocks, charts), EMU_APP_RX (regex of the app name in an
# "isn't responding" box; default the package), EMU_CASES (the cases of a partial run - case_on below).
EMU_LIB_VERSION=2
: "${STEPLOG:=steps.log}" "${EMU_GH:=.github}" "${EMU_PY:=python3}" "${EMU_POLL:=3}"
FAILED=${FAILED:-0}
EMU_AT=""     # the last find: "x y checkable checked x1 y1 x2 y2"
EMU_WHY=""    # why the last find or wait failed

emu_sleep() { [ -n "$EMU_FAST" ] || sleep "$1"; }
say() { echo "$*" >> "$STEPLOG"; }
fail() { echo "!! $*" >> "$STEPLOG"; FAILED=1; return 1; }
near() { local kind=$1; shift; echo "~~ near $kind: $*" >> "$STEPLOG"; }
# proves_nothing <what>: the run cannot check what it is for - red at once
proves_nothing() { echo "!! $* - the run proves nothing" >> "$STEPLOG"; cat "$STEPLOG"; exit 1; }
uifind() { "$EMU_PY" "$EMU_GH/uifind.py" "$@"; }

# A partial run (T-534): an intermediate check of a new case after a fix needs a part of the 20-30 min of a
# full run. EMU_CASES (the input `cases` of tools/emu/workflow.yml): patterns split by spaces or commas, empty
# - every case. A pattern is a glob of <case> (the name start_case gets: hc, bm) or <function>/<case> (the
# scenario function that called start_case: landopen/hc, landopen/*). A pattern that selected no case by
# `finish` is red: a typo must not give a green run of nothing. A partial run says so in steps.log
# ("== partial run: ..."); the last run before the beta and a PR is a full one (qz-ci-build).
EMU_CASES_HIT=" "
EMU_PARTIAL=""
emu_cases() { printf '%s' "$EMU_CASES" | tr ',\r\n' '   '; }

# case_on <case> [functions]: 0 - EMU_CASES selects the case (or is empty); the patterns that did are noted
# for finish. read -a, not `for p in $(...)`: a glob there would expand to the files of the folder.
# functions - the callers, nearest first, split by spaces (start_case gives the whole FUNCNAME stack): the
# <function> of a pattern may be any of them - land_case/hl selects hl that land_case started through
# empty_case (T-617; T-609 lesson 2 - run 44433784405 checked nothing, ~5 min)
case_on() {
  local name=$1 fp cp p f ok=1 hit
  local -a pats fns
  read -r -a pats <<< "$(emu_cases)"
  read -r -a fns <<< "${2:-}"
  # no function given: one empty name, as before (`*/hc` selects it)
  [ ${#fns[@]} -gt 0 ] || fns=("")
  [ ${#pats[@]} -gt 0 ] || return 0
  for p in "${pats[@]}"; do
    cp=$p
    if [ "${p#*/}" != "$p" ]; then
      fp=${p%%/*}
      cp=${p#*/}
      hit=1
      for f in "${fns[@]}"; do
        # shellcheck disable=SC2254
        case $f in $fp) hit=0; break ;; esac
      done
      [ $hit = 0 ] || continue
    fi
    # shellcheck disable=SC2254
    case $name in
      $cp)
        ok=0
        case $EMU_CASES_HIT in *" $p "*) ;; *) EMU_CASES_HIT="$EMU_CASES_HIT$p " ;; esac ;;
    esac
  done
  return $ok
}

# side_on <letter> <apk>: the side of the run (b - before, h - after) goes: its APK is there (the input base
# of the workflow may be empty) and a pattern of EMU_CASES can select a case of it: the side is skipped only
# when every pattern names the other side (its case part begins with the other letter). A one-side scenario
# names its cases without side letters (emu.sh of T-641: side_on h, cases wl, fs) - "fl ws" must run side h
# (T-641, lesson 1: run 44936955834 skipped it, ~5 min). Otherwise "== side <letter>: skipped (...)", the run
# partial, and for side b also a failure: its APK came from the input base, so the call meant it (T-990,
# lesson 5: base with cases 'hd htm htc' - run 48862635918 went without the side before, green, ~20 min);
# cases of side h only - without the input base. 1 - the scenario skips the install and the cases of the
# side: for side in b h; do side_on $side "$apk" || continue
#
# EMU_SIDE (b or h; the matrix of tools/emu/workflow.yml for a scenario marked `# emu-split: sides`, T-660):
# the job runs one side, the other one goes in a job of its own on another emulator - its side is skipped here,
# and the run is not partial for that. A side without its APK is checked first: no base is still "skipped (no
# APK)" and partial (the review of T-660, finding 2). Side b goes to the job b, any other letter (h, a third
# side o of t530) to the job h - as the patterns of EMU_CASES in finish. Empty or "both" - both sides, as before
side_on() {
  local s=$1 apk=$2 p cp want=1 other=b mine=h
  local -a pats
  [ "$s" = b ] && other=h
  if [ ! -s "$apk" ]; then
    say "== side $s: skipped (no $apk)"
    EMU_PARTIAL="$EMU_PARTIAL side $s skipped (no APK);"
    return 1
  fi
  [ "$s" = b ] && mine=b
  if [ -n "$EMU_SIDE" ] && [ "$mine" != "$EMU_SIDE" ]; then
    say "== side $s: in a job of its own (EMU_SIDE=$EMU_SIDE)"
    return 1
  fi
  read -r -a pats <<< "$(emu_cases)"
  [ ${#pats[@]} -gt 0 ] || return 0
  for p in "${pats[@]}"; do
    cp=${p#*/}
    case $cp in "$other"*) ;; *) want=0 ;; esac
  done
  [ $want = 0 ] || say "== side $s: skipped (cases: $EMU_CASES)"
  # only side b: its APK comes from the optional input base, given for the run; the APK of side h is the
  # build itself and is always there - cases of side b only are a run "the defect is on master" (t642)
  if [ $want = 1 ] && [ "$s" = b ]; then
    fail "side $s: its APK is there, but no pattern of cases selects a case of it - give a case of the side or run without its APK (the input base for side b)"
  fi
  return $want
}

# emu_init: a new steps.log, the frames as the user sees them, the API in the log. Only an emulator: the
# settings below and install_apk (adb uninstall) went once to the user's phone over Wi-Fi from the tests
# (T-505, lesson 1) - a run on the PC by hand with the phone connected would do the same
emu_init() {
  local serial
  serial=$(adb get-serialno < /dev/null 2>&1 | tr -d '\r')
  case $serial in
    emulator-*) ;;
    *) echo "!! lib.sh: not an emulator ($serial) - refused (T-505, lesson 1)"; exit 2 ;;
  esac
  : > "$STEPLOG"
  mkdir -p dumps
  FAILED=0
  adb shell settings put global hide_error_dialogs 1 < /dev/null > /dev/null 2>&1
  adb shell settings put system accelerometer_rotation 0 < /dev/null > /dev/null 2>&1
  adb shell settings put system user_rotation 0 < /dev/null > /dev/null 2>&1
  EMU_API=$(adb shell getprop ro.build.version.sdk < /dev/null | tr -d '\r')
  say "== API $EMU_API lib $EMU_LIB_VERSION"
  EMU_CASES_HIT=" "
  EMU_PARTIAL=""
  case ${EMU_SIDE:-} in
    b|h) say "== side job: $EMU_SIDE (the other side - in a job of its own, T-660)" ;;
    *) EMU_SIDE="" ;;
  esac
  EMU_ROT=port
  EMU_ROT_CASE=""
  if [ -n "$(emu_cases | tr -d ' ')" ]; then
    say "== cases: $EMU_CASES"
    EMU_PARTIAL=" cases $EMU_CASES;"
  fi
}

# logcat_start / logcat_stop: the whole log in full_logcat.txt, buffers as separate -b (API 21/23 do not
# take a list - check_emu_script old-logcat)
logcat_start() {
  adb logcat -c < /dev/null > /dev/null 2>&1
  adb logcat -v threadtime -b main -b system -b crash > full_logcat.txt 2>/dev/null &
  EMU_LOGCAT_PID=$!
}
logcat_stop() {
  [ -n "$EMU_LOGCAT_PID" ] || return 0
  kill "$EMU_LOGCAT_PID" 2>/dev/null
  wait "$EMU_LOGCAT_PID" 2>/dev/null
  EMU_LOGCAT_PID=""
}

# dump: ui.xml of the screen now; 1 - no dump. The old file goes first, here and on the device: a
# failed dump must not leave the tree of the screen before (T-181). It waits for an idle screen:
# during an animation 6-11 s or the 25 s timeout (T-988, lesson 4)
dump() {
  rm -f ui.xml
  # /data/local/tmp, not /sdcard: /sdcard is not writable on the API 21/23 images (see shot)
  adb shell rm -f /data/local/tmp/ui.xml < /dev/null > /dev/null 2>&1
  timeout 25 adb shell uiautomator dump /data/local/tmp/ui.xml < /dev/null > /dev/null 2>&1
  adb pull /data/local/tmp/ui.xml ui.xml < /dev/null > /dev/null 2>&1
  [ -s ui.xml ]
}

# app_alive: a process of PKG is running. By ps, not pidof: API 21 has no pidof, and before API 24 adb
# shell sends "pidof: not found" to stdout - it would read as a pid. `ps -A` lists all processes on API
# 26+, plain `ps` - on the older ones; the name is the last column
app_alive() {
  { adb shell ps -A < /dev/null 2>/dev/null; adb shell ps < /dev/null 2>/dev/null; } | tr -d '\r' \
    | awk -v p="$PKG" '$NF == p || index($NF, p ":") == 1 { f = 1 } END { exit !f }'
}

# app_pid: the pid of the main process of PKG (not of PKG:service) by ps, as app_alive; empty - not running
app_pid() {
  { adb shell ps -A < /dev/null 2>/dev/null; adb shell ps < /dev/null 2>/dev/null; } | tr -d '\r' \
    | awk -v p="$PKG" '$NF == p { print $2; exit }'
}

# qt_ready [seconds, 90] [what]: wait until the main Qt thread of QZ (qtMainLoopThrea) runs. On the CI emulator (no
# GPU: -gpu swiftshader_indirect of android-emulator-runner, GL on 2 CPU cores) the first frames of a page or a
# window take 10-80 s: the render thread waits for the GL pipe, the main Qt thread waits for it in futex
# (QSGThreadedRenderLoop::polishAndSync), and the accessibility layer of main.cpp answers each read with an empty
# tree until it runs - TalkBack and the driver find nothing (T-1000: stacks of run 48888695500,
# notes/t1000-qt-thread-stall-2026-12-12.md; the phone has no such stop). A look a second at
# /proc/<pid>/task/<tid>/syscall: runs - the call is not futex (ppoll - waits for events, "running" - busy, "-1" -
# in the kernel outside a call) at EMU_QT_QUIET looks in a row (3: 2 s). One look is not enough: while frames are
# drawn the thread goes between ppoll and futex of polishAndSync, and a driver started at a look in ppoll met a stop
# a second later (run 48897350343: ppoll at 12 s, "did not answer" at 13-15 s, find NOT FOUND). Not a detector
# of every stop: a thread standing in another call (binder, a GL pipe of its own) counts as running.
# Needs adbd as root (tb_on gives it, and turns the check on again): "Permission denied" - one line, no more looks
# until tb_on; no process, no thread or an empty answer (the app restarts) - a line, no wait. At the end of the
# time with QZ not in front (its dispatchers stop in the background, the thread waits in futex rightly) - a line,
# not a stop. drv calls it before the driver; a step that opens a window and then looks for it in the same drv -
# split it and call qt_ready between. 0 - runs; 1 - still stands after <seconds> ("~~ near qt-stall").
# Under EMU_FAST (tests) emu_sleep does not sleep: a stuck thread with the default 90 s - 90 s of looks; tests give 0
EMU_QT_FUTEX=""
EMU_QT_PID=""
EMU_QT_TID=""
EMU_QT_QUIET=${EMU_QT_QUIET:-3}
qt_ready() {
  local secs=${1:-90} what=${2:-} pid tid out nr t0=$SECONDS looks=0 quiet=0 fg
  [ "$EMU_QT_FUTEX" = off ] && return 0
  pid=$(app_pid)
  if [ -z "$pid" ]; then
    say "qt${what:+ $what}: no QZ process - no wait"
    return 0
  fi
  if [ -z "$EMU_QT_FUTEX" ]; then
    # the number of futex by the ABI of the image (asm/unistd of the kernel)
    case "$(adb shell getprop ro.product.cpu.abi < /dev/null 2>/dev/null | tr -d '\r')" in
      x86_64) EMU_QT_FUTEX=202 ;;
      arm64-v8a) EMU_QT_FUTEX=98 ;;
      *) EMU_QT_FUTEX=240 ;;
    esac
  fi
  if [ "$pid" = "$EMU_QT_PID" ] && [ -n "$EMU_QT_TID" ]; then
    tid=$EMU_QT_TID
  else
    # comm is cut to 15 characters: qtMainLoopThread -> qtMainLoopThrea
    tid=$(adb shell "grep -l -x qtMainLoopThrea /proc/$pid/task/*/comm" < /dev/null 2>/dev/null | tr -d '\r' \
      | awk -F/ 'NF >= 5 { print $5; exit }')
    if [ -z "$tid" ]; then
      say "qt${what:+ $what}: no thread qtMainLoopThrea in pid $pid - no wait"
      return 0
    fi
    EMU_QT_PID=$pid
    EMU_QT_TID=$tid
  fi
  while :; do
    looks=$((looks + 1))
    # 2>&1 on the device: before API 24 adb shell has no stderr anyway
    out=$(adb shell "cat /proc/$pid/task/$tid/syscall 2>&1" < /dev/null 2>&1 | tr -d '\r')
    if printf '%s\n' "$out" | grep -q 'Permission denied'; then
      say "qt${what:+ $what}: syscall of the Qt thread not readable (Permission denied: no root) - qt_ready off until tb_on"
      EMU_QT_FUTEX=off
      return 0
    fi
    nr=$(printf '%s\n' "$out" | awk 'NR == 1 { print $1 }')
    case "$nr" in
      ''|*[!0-9a-z-]*)
        say "qt${what:+ $what}: syscall of the Qt thread not readable ('$(printf '%s' "$out" | head -n 1)') - no wait"
        EMU_QT_TID=""
        return 0 ;;
    esac
    if [ "$nr" != "$EMU_QT_FUTEX" ]; then
      quiet=$((quiet + 1))
      if [ "$quiet" -ge "$EMU_QT_QUIET" ]; then
        # a line only when it waited: looks in futex were before the quiet ones
        [ "$looks" -gt "$quiet" ] && say "qt${what:+ $what}: the Qt thread runs after $((SECONDS - t0)) s ($looks looks)"
        return 0
      fi
    else
      quiet=0
    fi
    # the time is up only at a look in futex: a thread out of it at the last second gets its looks in a row
    if [ "$quiet" -eq 0 ] && [ $((SECONDS - t0)) -ge "$secs" ]; then
      fg=$(adb shell dumpsys window < /dev/null 2>/dev/null | tr -d '\r' | grep -m 1 'mCurrentFocus')
      case "$fg" in
        *"$PKG"*) ;;
        *)
          say "qt${what:+ $what}: the Qt thread in futex after $secs s, QZ not in front ('${fg## }') - not a stop"
          return 0 ;;
      esac
      near qt-stall "${what:+$what: }the Qt thread not out of futex $EMU_QT_QUIET looks in a row after $secs s ($looks looks)"
      return 1
    fi
    emu_sleep 1
  done
}

# EMU_ROWS: the rows of a frame compared by tap_ui and still - without the status bar (its clock turns
# a minute: "nothing changed" became wrong-screen, a still screen "moving"); 84 px on the CI Nexus 6
EMU_ROWS="${EMU_STATUS_BAR:-84},100000"

# frame <file>: the raw frame (no PNG coding - for emu_frame.py)
frame() {
  adb exec-out screencap < /dev/null > "$1" 2>/dev/null
  [ -s "$1" ]
}

# rotate land|port [case]: the screen turned and the turn checked by the frame (T-617; T-609 lessons 1, 3: a
# landscape case shot in portrait passed its checks - ~13 min of a run with no landscape). The accelerometer
# off, user_rotation and the lock of the window manager: `cmd window user-rotation` on API 31+, `wm
# set-user-rotation` on API 29-30 (WindowManagerShellCommand of android-10/11 - the name of 12+ is unknown
# there, T-609 run 44434459864), the setting only below. Then up to 5 looks at the raw frame, its width
# against its height. Turned - "rotate <to>: WxH", a still screen, 0; not turned - "!! <case>: not landscape
# (API N, frame WxH)", 1: the scenario drops the case (`rotate land "$c" || return 1`). Turn when QZ is up
# (after start_case): on API 30 the start of QZ turns it back to portrait - the launcher 2560x1440, QZ
# 1440x2560 (T-617 run 44612383102; API 35 keeps landscape); start_case checks the frame after the home page
# while EMU_ROT is land. emu_init sets portrait back; the scenario does not set the rotation itself
# (check_emu_script own-rotation). EMU_ROT_CASE - the <case> of the last rotate (empty without one): a case
# that returned in landscape (a failed step after `rotate land "$c"`) - the next start_case of another case turns
# back to portrait with "~~ near rotate", not "not landscape after the start" for every case after it (T-640;
# T-629, lesson 1: run 44731062869). Only a named case counts: `rotate land` with no case before start_case keeps
# the "!!" - the case may be the landscape one in the wrong order (T-609)
EMU_ROT=port
EMU_ROT_CASE=""
# frame_wh: "W H" of the screen now by a raw frame; "0 0" - no frame
frame_wh() {
  local w h
  frame .emu_rot || { echo "0 0"; return 1; }
  # the raw frame starts with the width and the height, 4 bytes each, little endian
  read -r w h <<< "$(od -An -tu4 -N8 .emu_rot)"
  echo "${w:-0} ${h:-0}"
}
rotate() {
  local to=$1 who=${2:-rotate} r i w=0 h=0 what=landscape
  case $to in
    land) r=1 ;;
    port) r=0; what=portrait ;;
    *) fail "rotate: '$to' - land or port"; return 1 ;;
  esac
  EMU_ROT=$to
  EMU_ROT_CASE=${2:-}
  adb shell settings put system accelerometer_rotation 0 < /dev/null > /dev/null 2>&1
  adb shell settings put system user_rotation "$r" < /dev/null > /dev/null 2>&1
  if [ "${EMU_API:-0}" -ge 31 ]; then
    adb shell cmd window user-rotation lock "$r" < /dev/null > /dev/null 2>&1
  elif [ "${EMU_API:-0}" -ge 29 ]; then
    adb shell wm set-user-rotation lock "$r" < /dev/null > /dev/null 2>&1
  fi
  for i in 1 2 3 4 5; do
    emu_sleep 2
    read -r w h <<< "$(frame_wh)"
    if { [ "$r" = 1 ] && [ "$w" -gt "$h" ]; } || { [ "$r" = 0 ] && [ "$w" -lt "$h" ]; }; then
      say "rotate $to: ${w}x$h (API $EMU_API, look $i)"
      still
      return 0
    fi
  done
  fail "$who: not $what (API $EMU_API, frame ${w}x$h)"
  return 1
}

# shot <name>: a dump as dumps/pre/<name>.xml, <name>.png, then the dump of the same screen as
# dumps/<name>.xml (exec-out: /sdcard is not writable on API 21/23). The dump comes 1-2 s after the frame:
# a value that changed in between (a timer tile) is told only by the two dumps around the frame -
# review_run.py --baseline masks what differs between them (T-505 pilot 4: Elapsed 0:00:12 on the
# frame, 0:00:14 in the dumps of both runs). A subfolder: a11y.py counts every dumps/*.xml as a screen
# (check_emu_script.py --dumps reads the subfolders too - only the set of labels, the same either way).
# shot <name> now: the frame first, no dump before - the frame of a failure must hold what is on the
# screen at once (an ANR window, a toast), not 1-25 s later after a dump
shot() {
  say "-- shot $1"
  mkdir -p dumps/pre
  rm -f "dumps/pre/$1.xml"
  if [ "$2" != now ]; then
    if dump; then
      cp ui.xml "dumps/pre/$1.xml"
    else
      near shot "$1: no dump before the frame"
    fi
  fi
  adb exec-out screencap -p < /dev/null > "$1.png" 2>/dev/null
  [ -s "$1.png" ] || near shot "$1: no frame"
  if dump; then
    cp ui.xml "dumps/$1.xml"
  else
    rm -f "dumps/$1.xml"
    near shot "$1: no dump"
  fi
}

# find <regex> [uifind options]: the control on the screen now in ui.xml (no new dump); EMU_AT, EMU_WHY;
# 0 - one, 1 - none, 2 - two or more, 3 - in the dump but hidden
find_ui() {
  local rc
  EMU_AT=$(uifind ui.xml "$@" 2> .emu_err); rc=$?
  EMU_WHY=$(tr '\n' ';' < .emu_err)
  return $rc
}

# wait_ui <regex> [seconds] [uifind options]: until one control with that name is on the screen. At least
# one look, however short the time (the old copies made $((2 / 3)) = 0 looks and failed always, T-498);
# one look takes EMU_POLL seconds. Return: 0, or the code of the last look (1, 2, 3) with EMU_WHY.
# Found later than 2/3 of the time (3 looks or more) - "~~ near wait" in steps.log
wait_ui() {
  local rx=$1 secs=${2:-30} polls i rc=1
  [ $# -ge 2 ] && shift 2 || shift $#
  polls=$(( (secs + EMU_POLL - 1) / EMU_POLL ))
  [ "$polls" -ge 1 ] || polls=1
  for i in $(seq 1 "$polls"); do
    if dump; then
      find_ui "$rx" "$@"; rc=$?
      if [ $rc -eq 0 ]; then
        # found in the last third of the time: the next run on a slower machine may miss it
        [ "$polls" -ge 3 ] && [ $((i * 3)) -gt $((polls * 2)) ] && near wait "'$rx' only at look $i of $polls"
        return 0
      fi
    else
      rc=1; EMU_WHY="no dump"
    fi
    [ "$i" -lt "$polls" ] && emu_sleep $((EMU_POLL > 2 ? EMU_POLL - 2 : 1))
  done
  return $rc
}

# wait_gone <regex> [seconds]: until no control with that name is on the screen of the app. A screen of
# another package (the launcher after a crash) is not "gone": "!! wait_gone …: the screen is not of the app", 1
# (T-796, lesson 6: "the second tap closed the tooltip" passed with QZ fallen on iOS - its gone() had no such check)
wait_gone() {
  local secs=${2:-30} polls i pkg
  polls=$(( (secs + EMU_POLL - 1) / EMU_POLL ))
  [ "$polls" -ge 1 ] || polls=1
  for i in $(seq 1 "$polls"); do
    if dump && [ "$(uifind ui.xml --count "$1")" = 0 ]; then
      pkg=$(uifind ui.xml --package)
      if [ -n "$pkg" ] && [ "$pkg" != "$PKG" ]; then
        fail "wait_gone '$1': the screen is not of the app ($pkg on top)"
        return 1
      fi
      return 0
    fi
    [ "$i" -lt "$polls" ] && emu_sleep $((EMU_POLL > 2 ? EMU_POLL - 2 : 1))
  done
  return 1
}

# wait_log <text> [seconds, 90]: until a line with <text> (a plain string, not a regex) is in the log of the app
# process running now (app_pid; the buffer still holds the lines of the starts before). By `logcat -d -v
# threadtime` and the pid column, not `logcat --pid`/pidof: API 21/23 have neither. The pid is read at every
# look: the app may come up during the wait. One look every EMU_POLL seconds, at least one look.
# In steps.log: "log '<text>': after N s (look i of n)" - the time it came, for the limit of the next run on
# that API; found in the last third - "~~ near wait"; not found - "!! log '<text>': not in N s", 1.
# T-639 (T-599 lesson 2; T-272, T-425): each scenario polled `adb logcat -d … | grep -q` with its own 20 s -
# on API 30 the home page loads longer, 3 cases of 6 without the line, and no time of it in the evidence
# (check_emu_script logcat-poll)
# First full_logcat.txt (logcat_start writes the whole log there), then `logcat -d`: the buffer is a ring, and a
# WebView page writes hundreds of KB of chromium lines right after its request - the line was gone before the
# next look (T-657; T-642 lesson 4: run 44933490375 "not in 60 s", the line in full_logcat.txt of the same pid).
# `logcat -d` stays for a log that is not there or stopped (adb root restarts adbd - the logcat dies with it).
# In steps.log after the look: "in full_logcat.txt" or "in logcat -d" - where it was found
wait_log_has() {  # wait_log_has <pid> <text>: the log of the threadtime format on stdin has the line
  tr -d '\r' | EMU_LOG_TEXT=$2 awk -v p="$1" '$3 == p && index($0, ENVIRON["EMU_LOG_TEXT"]) { f = 1; exit } END { exit !f }'
}
wait_log() {
  local text=$1 secs=${2:-90} polls i pid="" t0=$SECONDS where
  polls=$(( (secs + EMU_POLL - 1) / EMU_POLL ))
  [ "$polls" -ge 1 ] || polls=1
  for i in $(seq 1 "$polls"); do
    pid=$(app_pid)
    where=""
    # the text through ENVIRON, not awk -v: -v turns \t, \n of the text into a tab and a new line (T-639 review)
    if [ -z "$pid" ]; then
      :
    # grep -F first: the file of a run is 330-390 MB, awk alone reads it in ~3 s a look, with grep ~0.4 s (T-657
    # review, t514-43231869386); awk still takes the pid and the exact text
    elif [ -s full_logcat.txt ] && grep -a -F -- "$text" full_logcat.txt | wait_log_has "$pid" "$text"; then
      where=full_logcat.txt
    elif adb logcat -d -v threadtime < /dev/null 2>/dev/null | wait_log_has "$pid" "$text"; then
      where="logcat -d"
    fi
    if [ -n "$where" ]; then
      say "log '$text': after $((SECONDS - t0)) s (look $i of $polls) in $where"
      [ "$polls" -ge 3 ] && [ $((i * 3)) -gt $((polls * 2)) ] && near wait "log '$text' only at look $i of $polls"
      return 0
    fi
    # the limit in seconds too: a look (two ps and logcat -d) takes time of its own besides the sleep
    [ $((SECONDS - t0)) -ge "$secs" ] && break
    [ "$i" -lt "$polls" ] && emu_sleep "$EMU_POLL"
  done
  fail "log '$text': not in $secs s (pid ${pid:-none}, $i looks of $polls, $((SECONDS - t0)) s)"
}

# page_loads_mark / page_loads <page> [max, 1]: how many times the app (its pid now) asked the QZ server for
# <page>/index.html since page_loads_mark ("Path" "<page>/index.html" lines of full_logcat.txt). More than max -
# the page reloads: a WebView that keeps reloading looks open on a frame and is never ready (T-595 lesson 8,
# run 44760363059: 181 and 210 loads of workouteditor in ~100 s - the classic editor never opened on API 35, and a
# green run with 2-5 loads let it into master). Mark right before the step that opens the page
page_loads_mark() {
  EMU_LOADS_FROM=0
  [ -s full_logcat.txt ] && EMU_LOADS_FROM=$(wc -l < full_logcat.txt | tr -d ' ')
}
page_loads() {
  local page=$1 max=${2:-1} pid n
  pid=$(app_pid)
  if [ ! -s full_logcat.txt ]; then
    fail "check $page: page loads - full_logcat.txt is empty or missing (logcat_start)"
    return 1
  fi
  n=$(tail -n +$(( ${EMU_LOADS_FROM:-0} + 1 )) full_logcat.txt | grep -a -F -- "\"Path\" \"$page/index.html\"" \
    | tr -d '\r' | awk -v p="$pid" '$3 == p { c++ } END { print c + 0 }')
  if [ "$n" -gt "$max" ]; then
    fail "check $page: loads $n since the mark, more than $max - the page reloads (pid ${pid:-none})"
    return 1
  fi
  [ "$n" -eq 0 ] && near loads "$page: no load since the mark (pid ${pid:-none}) - opened before the mark?"
  say "check $page: loads $n"
}

# mid_offset <shot> <regex1> <regex2>: the middle of the first control minus the middle of the second in px (by
# the visible part uifind gives), when they share a row (one starts above the bottom of the other); "apart" - rows
# of their own; "none" - one not on the screen. want_mid <shot> <regex1> <regex2> <what> [slack px, 3]: the check.
# A row of controls of different heights (a button of 40, a switch row of 48) aligned by the bottom looks off
# by a few dp (T-595 lesson 6: the switch 4 dp above Save & Start passed the emulator, iOS, the reviewer and 6T)
mid_offset() {
  local a b
  a=$(uifind "dumps/$1.xml" "$2" 2> /dev/null) || { echo none; return 0; }
  b=$(uifind "dumps/$1.xml" "$3" 2> /dev/null) || { echo none; return 0; }
  echo "$a $b" | awk '{ t1 = $6; b1 = $8; t2 = $14; b2 = $16
    if (t1 >= b2 || b1 <= t2) { print "apart"; exit }
    printf "%g\n", (t1 + b1) / 2 - (t2 + b2) / 2 }'
}
want_mid() {
  local s=$1 what=$4 slack=${5:-3} off
  off=$(mid_offset "$s" "$2" "$3")
  case $off in
    none|apart) fail "check $s: $what: middles not compared - $off"; return 1 ;;
  esac
  if awk -v o="$off" -v m="$slack" 'BEGIN { exit !(o > m || o < -m) }'; then
    fail "check $s: $what: the middles differ by $off px (more than $slack)"
    return 1
  fi
  say "check $s: $what: middles $off px apart: OK"
}

# The keyboard is not in the uiautomator dump: over the lower half of the screen it takes the tap
# (42815311112: the tap on a search result typed the suggestion "Model")
ime_shown() { adb shell dumpsys input_method < /dev/null 2>/dev/null | grep -q 'mInputShown=true'; }
hide_keyboard() {
  ime_shown || return 0
  near keyboard "shown over the app: back key"
  adb shell input keyevent 4 < /dev/null > /dev/null 2>&1
  emu_sleep 2
  ime_shown && { fail "the keyboard is still shown"; return 1; }
  return 0
}

# type_text <text> <taken regex> [<landing regex> [seconds]]: the text into the focused field. API 30/31
# lose the first keys after the field took the focus (T-286; T-510, lesson 3: "Race" gave no results on
# API 30, 42982308271): the first letter again, up to 5 times, until <taken regex> is on the screen (the
# answer of the screen, "Searching..."; not the field itself: a Qt field gives text="" to the dump, T-611,
# lesson 2; it must come within 6 s of the letter - not the result of slow work such as a recursive search,
# or the letter goes twice: "kprobek", T-662, lesson 1), then the rest and wait for <landing regex> (default: taken). Both
# match the whole name, as wait_ui. A first letter taken late may be taken twice ("RRace"): only a landing
# that tells the whole text (the field with it, the number of results) catches that - the default one
# does not. A space goes as %s (adb input text ends the text at a space). Only letters, digits, inner
# spaces and ". _ -": adb shell joins the words for sh of the device, where "(" is a syntax error and ";"
# runs the rest as a command - such a text is refused. Call after the sign that the field is open
type_text() {
  local text=$1 taken=$2 land=${3:-$2} secs=${4:-20} i first rest
  case $text in
    ''|' '*|*[!abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789\ ._-]*)
      fail "type '$text': not typed - only letters, digits, inner spaces and . _ - (adb shell gives the text to sh of the device)"
      return 1 ;;
  esac
  first=${text:0:1}; rest=${text:1}; rest=${rest// /%s}
  for i in 1 2 3 4 5; do
    adb shell input text "$first" < /dev/null > /dev/null 2>&1
    if wait_ui "$taken" 6; then
      say "type '$text': the first letter taken at try $i"
      [ "$i" -gt 1 ] && near input "the first letter of '$text' taken at try $i"
      break
    fi
    if [ "$i" = 5 ]; then
      shot "type-lost-$(date +%s)" now
      fail "type '$text': the first letter never reached the field ('$taken' not shown: $EMU_WHY)"
      return 1
    fi
  done
  [ -n "$rest" ] && adb shell input text "$rest" < /dev/null > /dev/null 2>&1
  if ! wait_ui "$land" "$secs"; then
    # the text of a Qt field is not in the dump (text="", T-611, lesson 3): only a frame shows what the
    # field got ("e|ft upl" - the caret at the start), so take it before the failure
    local miss="type-miss-$(date +%s)"
    shot "$miss" now
    fail "type '$text': '$land' not shown ($EMU_WHY), the field - $miss.png"
    return 1
  fi
  say "type '$text': '$land' shown"
}

# The test keyboard (T-751): tools/emu/TestIme.java - a word still being composed (underlined, the preedit of Qt),
# its commit, Enter, deletion, by adb broadcasts, the same on every API. adb "input text" gives committed keys
# only, and Gboard underlines words only by its own choice (TalkBack on, the phone's settings). Also a way past
# the settings search field of API 30, where "input text" never worked (T-693 lesson 3): commitText is no key.
IME_ID=org.qz.testime/.TestIme
# ime_build: the keyboard compiled (javac, d8), packed with its manifest (aapt, as the probes of .github/scripts/
# build_android_support_mail_probe.sh), signed by a key of the run
# (keytool, apksigner), installed and made the keyboard of the emulator (ime_register below); once. Gboard (google_apis 30/35) and LatinIME (24) stay installed. A failure is red:
# the keyboard is ours, a compile error must show on the first run (no javac on the work PC)
ime_build() {
  [ -n "$EMU_IME" ] && { [ "$EMU_IME" = ok ]; return; }
  local sdk jar bt
  sdk=${ANDROID_SDK_ROOT:-$ANDROID_HOME}
  jar=$(ls -d "$sdk"/platforms/android-*/android.jar 2>/dev/null | sort -V | tail -n 1)
  bt=$(ls -d "$sdk"/build-tools/*/ 2>/dev/null | sort -V | tail -n 1)
  rm -rf ime
  mkdir -p ime/cls ime/res/xml
  printf '%s\n' '<?xml version="1.0" encoding="utf-8"?>' \
    '<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="org.qz.testime">' \
    '  <uses-sdk android:minSdkVersion="21" android:targetSdkVersion="30"/>' \
    '  <application android:label="QZ test keyboard">' \
    '    <service android:name=".TestIme" android:label="QZ test keyboard" android:exported="true"' \
    '             android:permission="android.permission.BIND_INPUT_METHOD">' \
    '      <intent-filter><action android:name="android.view.InputMethod"/></intent-filter>' \
    '      <meta-data android:name="android.view.im" android:resource="@xml/method"/>' \
    '    </service>' \
    '  </application>' \
    '</manifest>' > ime/AndroidManifest.xml
  printf '%s\n' '<input-method xmlns:android="http://schemas.android.com/apk/res/android"/>' > ime/res/xml/method.xml
  say "== ime_build: android.jar ${jar:-none}, build-tools ${bt:-none}"
  if [ -n "$jar" ] && [ -n "$bt" ] \
     && javac -source 8 -target 8 -bootclasspath "$jar" -d ime/cls "$EMU_GH/TestIme.java" >> "$STEPLOG" 2>&1 \
     && "${bt}d8" --lib "$jar" --min-api 21 --output ime ime/cls/org/qz/testime/*.class >> "$STEPLOG" 2>&1 \
     && "${bt}aapt" package -f -M ime/AndroidManifest.xml -S ime/res -I "$jar" -F ime/unsigned.apk >> "$STEPLOG" 2>&1 \
     && (cd ime && zip -q -j unsigned.apk classes.dex) >> "$STEPLOG" 2>&1 \
     && "${bt}zipalign" -f -p 4 ime/unsigned.apk ime/aligned.apk >> "$STEPLOG" 2>&1 \
     && keytool -genkeypair -keystore ime/key.jks -storepass android -keypass android -alias k -keyalg RSA \
          -keysize 2048 -validity 3650 -dname CN=qztest -noprompt >> "$STEPLOG" 2>&1 \
     && "${bt}apksigner" sign --ks ime/key.jks --ks-key-alias k --ks-pass pass:android --key-pass pass:android \
          --out ime/testime.apk ime/aligned.apk >> "$STEPLOG" 2>&1 \
     && "${bt}apksigner" verify ime/testime.apk >> "$STEPLOG" 2>&1 \
     && adb install -r ime/testime.apk < /dev/null >> "$STEPLOG" 2>&1; then
    if ime_register; then
      EMU_IME=ok
    else
      EMU_IME=no
      fail "ime_build: the test keyboard installed, but the keyboard is '$EMU_IME_CUR'"
    fi
  else
    EMU_IME=no
    fail "ime_build: the test keyboard not built or not installed (output above)"
  fi
  [ "$EMU_IME" = ok ]
}

# ime_register: the installed test keyboard made the keyboard of the emulator. The system takes the new package
# a while after "Success" of adb install: "Unknown input method … cannot be enabled" right after it, and on API 30
# `ime enable` still exits 0 (T-751, run 49346004384: API 30 both jobs, API 35 one of two). So: up to 20 s until
# `ime list -a -s` names it, then ime enable + ime set up to 5 times until settings default_input_method is it.
# 0 - it is; 1 - not, EMU_IME_CUR - the keyboard that is. The tries to steps.log
ime_register() {
  local i
  for i in $(seq 1 20); do
    if adb shell ime list -a -s < /dev/null 2>/dev/null | tr -d '\r' | grep -qxF "$IME_ID"; then
      say "ime_register: $IME_ID known to the system at look $i"
      break
    fi
    [ "$i" = 20 ] && say "ime_register: $IME_ID not in 'ime list -a -s' after 20 looks"
    emu_sleep 1
  done
  for i in 1 2 3 4 5; do
    adb shell ime enable "$IME_ID" < /dev/null >> "$STEPLOG" 2>&1
    adb shell ime set "$IME_ID" < /dev/null >> "$STEPLOG" 2>&1
    EMU_IME_CUR=$(adb shell settings get secure default_input_method < /dev/null 2>/dev/null | tr -d '\r')
    if [ "$EMU_IME_CUR" = "$IME_ID" ]; then
      say "ime_build: the test keyboard is the keyboard ($EMU_IME_CUR), try $i"
      return 0
    fi
    emu_sleep 2
  done
  return 1
}

# ime_cmd <op> [text]: a command to the test keyboard (TestIme.java: type - added to the word the keyboard
# composes, as a phone keyboard; compose - the underlined word replaced; commit, finish, enter, del, state)
# and its answer - the line "QZTestIme: seq=<n> op=<op> ok=..." of logcat, waited for 10 s; the line goes to
# steps.log. 0 - ok=true; 1 - ok=false, no answer or a text refused (a failure). seq - the pid of the scenario
# and a counter: unique in the logcat of an emulator that ran other scenarios before. The text: letters, digits,
# inner spaces and ". _ -", as type_text (adb shell gives it to sh of the device). Call after the sign that the
# field is open and has the focus: with no field ok=false conn=no
EMU_IME_N=0
ime_cmd() {
  local op=$1 text=$2 id line i arg=""
  case $text in
    *[!abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789\ ._-]*|' '*)
      fail "ime $op '$text': not sent - only letters, digits, inner spaces and . _ - (adb shell gives the text to sh of the device)"
      return 1 ;;
  esac
  ime_build || return 1
  EMU_IME_N=$((EMU_IME_N + 1))
  id="$$.$EMU_IME_N"
  [ -n "$text" ] && arg="--es text ${text// /%s}"
  adb shell am broadcast -p org.qz.testime -a org.qz.testime.CMD --es op "$op" $arg --es seq "$id" \
    < /dev/null > /dev/null 2>&1
  for i in $(seq 1 20); do
    line=$(adb logcat -d -s QZTestIme:I < /dev/null 2>/dev/null | tr -d '\r' | grep -a -F "seq=$id op=" | tail -n 1)
    [ -n "$line" ] && break
    emu_sleep 0.5
  done
  if [ -z "$line" ]; then
    fail "ime $op '$text': no answer of the test keyboard in 10 s (seq=$id)"
    return 1
  fi
  say "ime $op '$text': ${line#*QZTestIme: }"
  case $line in
    *" ok=true "*) return 0 ;;
    *) fail "ime $op '$text': refused - ${line#*QZTestIme: }"; return 1 ;;
  esac
}

# ensure_app: the app on top. A box "… isn't responding": Wait first (the box of the app itself is
# package android too - Close app would kill the app), Close app only for another app's box after Wait
# was tried; any other window - back key; the app's process gone (app_alive) - a failure, no keys. The app's own boxes - the hook qz_dialogs (qz.sh), if defined:
# it closes one and returns 0, or returns 1
ensure_app() {
  local i pkg title anr_seen=""
  for i in 1 2 3 4 5 6; do
    dump || return 0
    pkg=$(uifind ui.xml --package)
    if [ -z "$pkg" ] || [ "$pkg" = "$PKG" ]; then
      if type qz_dialogs > /dev/null 2>&1 && qz_dialogs; then
        continue
      fi
      return 0
    fi
    # the app is gone (a crash): no back key on the launcher - the cause is in the log, not on the screen
    # (T-505 pilot 42860387276: six back keys on the launcher after QZ fell)
    if ! app_alive; then
      fail "the app is not running ($pkg on top) - crashed? see the AndroidRuntime lines of the log"
      return 1
    fi
    if grep -q "t responding" ui.xml; then
      title=$(grep -o 'text="[^"]*t responding"' ui.xml | head -n 1)
      # Close app only after Wait was given a chance (anr_seen), not by the try number: a QZ box closed
      # on try 1 must not make the first ANR box of try 2 a "later" one
      if [ -n "$anr_seen" ] && ! echo "$title" | grep -q -i -E "${EMU_APP_RX:-$PKG}" && find_ui '^Close app$'; then
        near anr "$title: Close app"
      elif anr_seen=1 && find_ui '^Wait$'; then
        near anr "$title: Wait"
      else
        near anr "$title: no button, back key"
        adb shell input keyevent 4 < /dev/null > /dev/null 2>&1
        emu_sleep 3
        continue
      fi
      set -- $EMU_AT
      adb shell input tap "$1" "$2" < /dev/null > /dev/null 2>&1
    else
      near window "$pkg over the app: back key"
      adb shell input keyevent 4 < /dev/null > /dev/null 2>&1
    fi
    emu_sleep 3
  done
  fail "the app is not on top: $pkg"
}

# log_rate <check> <text> [sec] [max]: after the last action at most max lines with the text come to logcat in
# sec seconds (default 5 and 5) - the screen settled. A frame and a dump do not show an endless loop of making
# items, and still gives only "~~ near moving" on it (qml_quiet sees only QML warnings, a loop writes none):
# T-784, lesson 4 - the footer of a GridView deeper than two rows under the last tile, ~25 "qml: completed"
# a second (the log of the delegate in Home.qml) with the first commit. A change of a list or grid (header or
# footer, the model replaced, cacheBuffer) - drag with no flick to the very end and log_rate on the line of
# its delegate. 1 on a loop and when the device gives no time (date) - the count is the check.
log_rate() {
  local chk=$1 text=$2 sec=${3:-5} max=${4:-5} ts n
  ts=$(adb shell "date '+%m-%d %H:%M:%S.000'" < /dev/null 2>/dev/null | tr -d '\r')
  if [ -z "$ts" ]; then
    fail "check $chk: no time of the device (date) - \"$text\" not counted"
    return 1
  fi
  emu_sleep "$sec"
  n=$(adb logcat -d -T "$ts" < /dev/null 2>/dev/null | grep -cF -- "$text")
  if [ "$n" -le "$max" ]; then
    say "check $chk: \"$text\" $n times in $sec s from $ts (at most $max) - the screen settled: OK"
    return 0
  fi
  fail "check $chk: \"$text\" $n times in $sec s from $ts (more than $max) - the screen does not settle (a loop of making items?)"
  return 1
}

# still [tries]: the screen does not move - two dumps of the same layout (class and place of every node)
# and two frames equal outside the masks (EMU_MASKS, nodes whose text changed, text fields). Leaves the
# last dump in ui.xml and its frame in .emu_f2. Not still after the tries - a near miss, 0 anyway (some
# screens never stop: a running workout); 1 only without a dump - with a "~~ near dump" line: a scenario function
# that ended with still stopped its case with no trace (T-198 45301968970, restart on API 35)
still() {
  local tries=${1:-4} i
  dump || { near dump "still: no dump of the screen (uiautomator dump gave no ui.xml)"; return 1; }
  cp ui.xml .emu_a.xml
  frame .emu_f1
  for i in $(seq 1 "$tries"); do
    dump || { near dump "still: no dump of the screen (uiautomator dump gave no ui.xml)"; return 1; }
    frame .emu_f2
    if "$EMU_PY" "$EMU_GH/emu_frame.py" layout .emu_a.xml ui.xml \
       && "$EMU_PY" "$EMU_GH/emu_frame.py" diff .emu_f1 .emu_f2 --dumps .emu_a.xml ui.xml --rows "$EMU_ROWS" \
          $(emu_mask_args) > .emu_diff 2>&1; then
      [ "$i" -gt 1 ] && near moving "the screen was still only after $i looks"
      return 0
    fi
    cp ui.xml .emu_a.xml
    cp .emu_f2 .emu_f1
    emu_sleep 1
  done
  near moving "the screen did not stop in $tries looks: $(cat .emu_diff 2>/dev/null)"
  return 0
}
emu_mask_args() { local m; for m in $EMU_MASKS; do printf -- '--mask %s ' "$m"; done; }

# settle [tries]: the frame stops changing - two raw frames a second apart equal below the status bar
# outside EMU_MASKS. Frames only: a dump takes ~5 s on CI, `still` after every swipe of a survey would
# add minutes; this is for what changes the frame but not the layout - the scroll indicator fading out
# after a swipe (T-505 pilot 5: survey-settings-modern-04 with and without it run by run). A screen with
# a ticking value never settles - use still there. The text fields and the focused field of the last dump
# (ui.xml) are masked, as in still: a cursor blinks there. Not settled after the tries - a near miss, 0 anyway
settle() {
  local tries=${1:-5} i fields=""
  [ -s ui.xml ] && cp ui.xml .emu_g.xml && fields="--dumps .emu_g.xml .emu_g.xml"
  frame .emu_g1 || return 0
  for i in $(seq 1 "$tries"); do
    emu_sleep 1
    frame .emu_g2 || return 0
    if "$EMU_PY" "$EMU_GH/emu_frame.py" diff .emu_g1 .emu_g2 --rows "$EMU_ROWS" $fields $(emu_mask_args) \
         > .emu_diff 2>&1; then
      return 0
    fi
    mv -f .emu_g2 .emu_g1
  done
  near moving "the frame did not settle in $tries looks: $(cat .emu_diff 2>/dev/null)"
  return 0
}

# a11y_build: the TalkBack and ACTION_CLICK driver (A11yDriver.java) as a11y.jar on the device; once
a11y_build() {
  [ -n "$EMU_A11Y" ] && { [ "$EMU_A11Y" = ok ]; return; }
  local sdk jar bt
  sdk=${ANDROID_SDK_ROOT:-$ANDROID_HOME}
  jar=$(ls -d "$sdk"/platforms/android-*/android.jar 2>/dev/null | sort -V | tail -n 1)
  bt=$(ls -d "$sdk"/build-tools/*/ 2>/dev/null | sort -V | tail -n 1)
  mkdir -p drv
  if [ -n "$jar" ] && [ -n "$bt" ] \
     && javac -source 8 -target 8 -bootclasspath "$jar" -d drv "$EMU_GH/A11yDriver.java" >> "$STEPLOG" 2>&1 \
     && "${bt}d8" --lib "$jar" --output a11y.jar drv/*.class >> "$STEPLOG" 2>&1 \
     && adb push a11y.jar /data/local/tmp/a11y.jar < /dev/null > /dev/null 2>&1; then
    EMU_A11Y=ok
  else
    EMU_A11Y=no
    # red, not a near miss: the driver is ours (tools/emu/A11yDriver.java), a compile error must show on
    # the first run, not hide behind the touch fallback (it is not compiled before CI: no javac locally)
    fail "a11y driver not built (javac/d8 output above): ACTION_CLICK steps fall back to a touch"
  fi
  [ "$EMU_A11Y" = ok ]
}

# drv <name> <step...>: run the driver (output in drv/<name>.txt and steps.log). No dump while it runs.
# The driver is built here (a11y_build, once per run): a scenario without its own a11y_build gave "Aborted" in each
# step (T-1087, lesson 1, run 50544900308); a failed build - a fail from a11y_build and 1, the driver is not run.
# An empty tree while the Qt thread stands is no answer of the app (T-1000): qt_ready before the step, and when QZ
# logged "the Qt thread did not answer" since qt_ready began (full_logcat.txt of logcat_start: the app's own word,
# exact - looks at /proc do not foretell a stop, run 48901502966: 2 s quiet, a stop 2 s later) and the driver
# failed (NOT FOUND, NOT FOCUSED, AMBIGUOUS) - the step again after qt_ready, at most 3 tries; drv/<name>.txt is
# the last try. A step that went through is not run again even with the line: TalkBack reads the window a press
# opened, and that read meets the stop of its first frames (review of T-1000). But "focused 'null'" in it with the
# line is "~~ near qt-stall": the list was still being drawn, the focus was on its item (T-1101, 10 cases taken for a
# defect of QZ). Not caught: a stop that began
# before qt_ready with the thread in a call other than futex (no new line, empty answers at once). Without
# full_logcat.txt - one try.
# TalkBack's tutorial ("Welcome to the updated TalkBack", "Close tutorial" - its own activity) comes over the app on
# one of the first gestures, not after a time, and the steps then go over it ('null') - checks of swipes give
# "no" instead of a failure (T-265, lessons 1-3: runs 43799153429, 43806680584; waiting 60 s after tb_on and
# pm disable of its activity do not help - TalkBack went mute). So by the output: the box closed (ensure_app -
# back keys until the app is on top), the hook drv_tutorial_reset <name> if the scenario defines it (what the
# pass left open - a menu: one back key; drv_tb of T-265 did it always, but a back key on a subpage of QZ goes back a
# page, main.qml onClosing - so not here, review of T-1092), the pass once more, all its steps
# (drv/<name>-tutorial.txt - the first one): a step that changes state (click= of a switch) - in a drv of its own.
# The box in the second pass too - a failure, 1. An emu.sh with its own drv_tb over drv repeats twice - drop it
drv() {
  local name=$1
  drv_pass "$@" || return 1
  grep -a -q -E "updated TalkBack|Close tutorial" "drv/$name.txt" || return 0
  near tbwindow "drv $name: TalkBack's tutorial came during the pass - the box closed, the pass once more"
  mv -f "drv/$name.txt" "drv/$name-tutorial.txt"
  ensure_app
  if type drv_tutorial_reset > /dev/null 2>&1; then
    drv_tutorial_reset "$name"
    ensure_app
  fi
  drv_pass "$@"
  if grep -a -q -E "updated TalkBack|Close tutorial" "drv/$name.txt"; then
    fail "drv $name: TalkBack's tutorial came in the second pass too (drv/$name.txt)"
    return 1
  fi
  return 0
}
# drv_pass <name> <step...>: one pass of drv, with the tries after a stop of the Qt thread (above)
drv_pass() {
  local name=$1 args="" a try=1 n0
  shift
  for a in "$@"; do args="$args '$a'"; done
  mkdir -p drv
  a11y_build || return 1
  while :; do
    n0=""
    [ -f full_logcat.txt ] && n0=$(wc -l < full_logcat.txt | tr -d ' ')
    qt_ready 90 "$name"
    if [ "$try" -gt 1 ]; then say "== drv $name:$args (try $try)"; else say "== drv $name:$args"; fi
    timeout 200 adb shell "CLASSPATH=/data/local/tmp/a11y.jar app_process / A11yDriver$args" < /dev/null > "drv/$name.txt" 2>&1
    cat "drv/$name.txt" >> "$STEPLOG"
    # 2 s: the app writes the line 2 s after the read it gave up
    emu_sleep 2
    [ -n "$n0" ] || return 0
    if ! grep -a -q -E ': (NOT FOUND|NOT FOCUSED|AMBIGUOUS)' "drv/$name.txt"; then
      if grep -a -q "focused 'null'" "drv/$name.txt" \
        && tail -n +$((n0 + 1)) full_logcat.txt | grep -a -q -F 'accessibility: the Qt thread did not answer'; then
        near qt-stall "drv $name: focused 'null' while the Qt thread did not answer (logcat) - no answer of the app; look at the focus in a drv of its own"
      fi
      return 0
    fi
    tail -n +$((n0 + 1)) full_logcat.txt | grep -a -q -F 'accessibility: the Qt thread did not answer' || return 0
    if [ "$try" -ge 3 ]; then
      near qt-stall "drv $name: the Qt thread did not answer during each of 3 tries (logcat) - the answers were empty"
      return 0
    fi
    say "drv $name: the Qt thread did not answer during the step (logcat) - again after qt_ready"
    try=$((try + 1))
  done
}

# tap_ui <regex> <landing regex> [seconds] [--a11y] [uifind options]: tap a control and see the next screen.
#  before: the control waited for (15 s); hidden above or below - brought into the page by a short swipe;
#          two of that name - a failure (give --first, --below or a closer regex); the keyboard hidden;
#          another window closed; the screen still
#  tap:    at the middle of the visible part (--right N: N px in from its right end); --a11y - the
#          accessibility click on the node instead (the way to the screen under test, not the action
#          under test: it does not go through the touch screen); no driver or no such node - a touch
#  after:  the landing control in [seconds] (30); outcome ok, else no-effect (the frame did not change)
#          or wrong-screen (frames compared below the status bar, EMU_ROWS), or no-dump (the frame changed,
#          the last dump failed: the screen is unknown - open fail-*.png). A landing that matches any
#          label ('.*', '.+', '^.*$') is refused: it proves nothing; a landing already on the screen
#          before the tap - "~~ near land". --land-below: the landing may open below the page (an
#          accordion section at the end of the page, T-498 Experimental Features): not shown - short swipes up
#          looking for it until it shows or the page stops (two equal dumps), at most 12 (T-554). Qt puts no node outside the window into the dump, --any does not see
#          it (T-505 step 16, 42997238198). no-effect / wrong-screen are judged before the swipes.
#          Without the flag the same swipes go by themselves when the landing is in the dump wholly below the
#          screen, bounds [0,0][0,0] - with "~~ near land-below ... add --land-below" (T-069, lesson 1).
#          The landing is looked up with --first: two controls of that name - still that screen (T-575, lesson 2)
# web_why <regex> [before.xml]: a WebView on the screen with an empty tree in ui.xml - prints why <regex> may be
# missing from the dump, exit 1 when none. The page is drawn, its nodes are not in the dump yet (T-665: the
# workout editor after a rotation, 44966431655 api35-b; T-586: Line Chart of a history entry, 44179866741 -
# "a Popup or a Qt window may be missing" sent the reading the wrong way). A WebView empty in before.xml too
# (the dump before the tap) is left out: the tap did not open it - Workout Preview of the program preview is
# empty in about half of the dumps of notes/emu, Treadmill Chart of the home page in all, and the landing there
# is a QML control (T-665 review: 1428 dumps of Workout Preview, 70 fail-*.xml).
web_why() {
  local webs old name out=""
  [ -s ui.xml ] || return 1
  webs=$(uifind ui.xml --empty-web 2>/dev/null | tr -d '\r')
  [ -n "$webs" ] || return 1
  old=""
  [ -n "$2" ] && [ -s "$2" ] && old=$(uifind "$2" --empty-web 2>/dev/null | tr -d '\r')
  while IFS= read -r name; do
    [ -n "$name" ] || continue
    printf '%s\n' "$old" | grep -qxF -- "$name" && continue
    out="${out:+$out, }$name"
  done <<EOF
$webs
EOF
  [ -n "$out" ] || return 1
  echo "WebView '$out' has no nodes in the dump: if '$1' is on its page, the page tree is not built yet (T-665: after a rotation; T-586) - a frame shows the page"
}

tap_ui() {
  local rx=$1 land=$2 secs=30 a11y="" opts=() below="" rc x y how name endx=ui.xml verdict i
  shift 2
  if [ $# -gt 0 ] && [ "${1#-}" = "$1" ]; then secs=$1; shift; fi
  while [ $# -gt 0 ]; do
    case $1 in
      --a11y) a11y=1 ;;
      --land-below) below=1 ;;
      --right|--below|--min) opts+=("$1" "$2"); shift ;;
      *) opts+=("$1") ;;
    esac
    shift
  done
  # not only '.*': '.+', '^.*$', '(.*)' match any label too - a pattern that takes an empty or a
  # random label takes any screen
  if [ -z "$land" ] || printf '\n' | grep -q -E "$land" || printf '%s\n' '~#@!' | grep -q -E "$land"; then
    fail "tap '$rx': landing '$land' proves nothing - name a control of the next screen"
    return 1
  fi
  ensure_app
  hide_keyboard || return 1
  if ! bring_in "$rx" 15 "${opts[@]}"; then
    fail "tap '$rx': $EMU_WHY$(web_why "$rx" | sed 's/^/ - /')"
    shot "fail-$(date +%s)" now
    return 1
  fi
  still
  find_ui "$rx" "${opts[@]}"; rc=$?
  if [ $rc -ne 0 ]; then
    fail "tap '$rx': gone from the screen before the tap ($EMU_WHY)"
    return 1
  fi
  set -- $EMU_AT
  x=$1; y=$2
  # the name found, not only the pattern: a pattern with .* may take another row on the other side
  # (T-498 lesson 6: '^user_.*' - QZWS on master, qz on the branch, steps.log did not tell)
  name=$(uifind ui.xml "$rx" "${opts[@]}" --name 2>/dev/null)
  cp .emu_f2 .emu_before 2>/dev/null
  cp ui.xml .emu_before.xml
  # the landing already shown: "ok" would not prove the tap did anything
  if find_ui "$land" --first; then
    near land "'$land' is on the screen before the tap on '$rx': ok proves nothing"
  fi
  how=touch
  if [ -n "$a11y" ]; then
    if a11y_build && a11y_click "$rx"; then
      how=a11y
    else
      near a11y "'$rx': ACTION_CLICK did not work, a touch at $x $y"
    fi
  fi
  [ "$how" = touch ] && adb shell input tap "$x" "$y" < /dev/null > /dev/null 2>&1
  say "tap '$rx' = '$name': $how at $x $y"
  emu_sleep 1
  frame .emu_after
  # --land-below: the landing is not on the screen before the swipes - no long wait for it
  [ -n "$below" ] && [ "$secs" -gt 6 ] && secs=6
  # the landing with --first: two controls of that name are the same screen, enough for a landing (T-575,
  # lesson 2: HOME_RX took Pause and Stop of the home page at once - wrong-screen with the home page open)
  if wait_ui "$land" "$secs" --first; then
    say "outcome '$rx': ok ('$land' shown)"
    return 0
  fi
  # no-effect: the frame right after the tap and the last one (with the last dump of wait_ui) both
  # equal the one before, outside the status bar and the nodes whose text changed (a field's cursor)
  frame .emu_end
  [ -s ui.xml ] || endx=.emu_before.xml   # the last dump failed: no text masks, the frames alone
  verdict=wrong-screen
  "$EMU_PY" "$EMU_GH/emu_frame.py" diff .emu_before .emu_after --rows "$EMU_ROWS" $(emu_mask_args) \
       > /dev/null 2>&1 \
     && "$EMU_PY" "$EMU_GH/emu_frame.py" diff .emu_before .emu_end --dumps .emu_before.xml "$endx" \
          --rows "$EMU_ROWS" $(emu_mask_args) > /dev/null 2>&1 && verdict=no-effect
  # the landing is in the last dump, but wholly below the screen ([0,0][0,0]): the same swipes as --land-below,
  # and a near miss that says to add the flag (T-069, lesson 1: Start of the wizard welcome on API 30 - the
  # case was red as wrong-screen, a rerun of the emulator)
  if [ -z "$below" ] && [ -s ui.xml ] && uifind ui.xml --offscreen "$land" > /dev/null 2>&1; then
    near land-below "'$land' is in the dump wholly below the screen (bounds [0,0][0,0]) - swiped to it; add --land-below"
    below=1
  fi
  if [ -n "$below" ]; then
    # short swipes until the landing shows or the page stops (two equal dumps in a row - its end), at
    # most 12: a section opened at the end of a long page lies more than 4 short swipes below (T-554,
    # lesson 5: the scenario replaced tap_ui with a bare tap to get past the 4)
    local i=0
    cp ui.xml .emu_land_prev.xml 2>/dev/null || : > .emu_land_prev.xml
    while [ "$i" -lt 12 ]; do
      i=$((i + 1))
      swipe_page up short
      dump || continue
      if find_ui "$land" --first; then
        say "outcome '$rx': ok ('$land' shown after $i swipes up)"
        return 0
      fi
      if cmp -s ui.xml .emu_land_prev.xml; then
        say "~~ '$land' not shown, the page stopped after $i swipes up"
        break
      fi
      cp ui.xml .emu_land_prev.xml
    done
  fi
  local fshot
  fshot="fail-$(date +%s)"
  if [ "$verdict" = no-effect ]; then
    say "outcome '$rx': no-effect"
    fail "after '$rx': nothing changed on the screen, '$land' not shown"
  elif [ "$EMU_WHY" = "no dump" ]; then
    # the frame changed but the last dump failed: the screen is unknown, not wrong (T-600, lesson 1: "no dump"
    # read as "the calendar did not open" in a PR draft, the frame showed it open)
    say "outcome '$rx': no-dump"
    fail "after '$rx': screen unknown - no dump, '$land' not checked; the frame is $fshot.png - open it before any claim about this screen"
  else
    say "outcome '$rx': wrong-screen"
    fail "after '$rx': '$land' not shown${EMU_WHY:+ ($EMU_WHY)}; the frame changed - see $fshot.png ($(web_why "$land" .emu_before.xml ||
         echo "a Popup or a Qt window may be missing from the dump"))"
  fi
  shot "$fshot" now
  return 1
}

# a11y_click <regex>: ACTION_CLICK on the visible node with that exact name (the driver needs the
# name, not a regex: the name is taken from the dump)
a11y_click() {
  local name
  find_ui "$1" || return 1
  name=$(uifind ui.xml "$1" --name 2>/dev/null) || return 1
  # connected 1 s more: the driver's disconnect turns accessibility off, and QZ builds before T-508 crash
  # when that comes within 150 ms of the click (afterClick asks Qt for a node of the removed view)
  drv click "click=$name" "sleep:1000"
  grep -q "returned true" drv/click.txt
}

# bring_in <regex> [seconds] [uifind options]: wait for the control; if it is in the dump but above or below
# the page, short swipes until it is on the screen (8bfbd0b4f: a node under the header at y 48 and 310).
# 0 - on the screen (EMU_AT), else 1 with EMU_WHY. All 6 swipes made and not there - EMU_WHY says so: a far row
# needs scroll_to (T-695 lesson 1: rc 3 with the old "below..." only - not seen that the tool was the wrong one)
bring_in() {
  local rx=$1 secs=${2:-15} i rc swiped=0
  [ $# -ge 2 ] && shift 2 || shift $#
  wait_ui "$rx" "$secs" "$@"; rc=$?
  for i in 1 2 3 4 5 6; do
    if [ $rc -eq 3 ]; then
      case $EMU_WHY in
        *above*) near scroll "'$rx' above the page: swipe down"; swipe_page down short ;;
        *below*) near scroll "'$rx' below the page: swipe up"; swipe_page up short ;;
        *) break ;;
      esac
      swiped=$((swiped + 1))
    # none on the screen, but wholly beyond the edge in the dump, bounds [0,0][0,0] (find_ui drops it): below,
    # as in tap_ui --land-below (T-619 lesson 2: the switch row of the modern look under the screen, ~20 min).
    # [0,0][0,0] is beyond any edge: the page did not move (its end, or the node is above) - stop
    elif [ $rc -eq 1 ] && [ -s ui.xml ] && uifind ui.xml --offscreen "$rx" > /dev/null 2>&1; then
      near scroll "'$rx' wholly beyond the screen ([0,0][0,0]): swipe up"
      cp ui.xml .emu_bring_prev.xml
      swipe_page up short
      dump || break
      cmp -s ui.xml .emu_bring_prev.xml && { near scroll "'$rx': the page did not move - not below"; break; }
      swiped=$((swiped + 1))
      find_ui "$rx" "$@"; rc=$?
      continue
    else
      break
    fi
    dump && { find_ui "$rx" "$@"; rc=$?; }
  done
  if [ $rc -ne 0 ] && [ $swiped -ge 6 ]; then
    EMU_WHY="${EMU_WHY:+$EMU_WHY; }6 short swipes did not reach '$rx': a far row - scroll_to '$rx' N --exact (or reopen the page)"
  fi
  return $rc
}

# swipe_page up|down [short|exact]: a finger up (the page goes on) or down, in the page band of the last
# dump, in the middle of the screen (by the left edge the page did not move, 42711319419; x by EMU_SWIPE_X).
# exact: the page goes by the finger only, no flick - the same rows run by run (T-505: the survey frames of
# two runs were other rows): a drag held still 0.3 s before release - Qt 5.15 Flickable flicks only when
# the last move is less than 100 ms before the release (qquickflickable.cpp:1348-1367, v5.15.0;
# lastPosTime is set by move events, :1306). input motionevent is in Android 11+ (API 30); below - a swipe.
# The time from DOWN to the first MOVE is the start of another `input` process (0.3-1 s on the emulator):
# on a page with onPressAndHold (800 ms: Home.qml, profiles.qml - delete a profile, WorkoutsHistory.qml)
# the drag may be a long press - exact only on pages without one (the settings pages)
# Called by the scenario (not by scroll_to, scroll_top, survey_page, bring_in, tap_ui - they compare the dumps
# after each swipe themselves): the frames before and after are compared, equal - "!! swipe: the screen did not
# move" and 1 (swipe_moved, T-732). EMU_SWIPE_CHECK=0 - no check (a swipe that must not move: its own frame check)
swipe_page() {
  local own=""
  case ${FUNCNAME[1]:-} in
    scroll_to|scroll_top|survey_page|bring_in|tap_ui) ;;
    *) if [ "${EMU_SWIPE_CHECK:-1}" != 0 ]; then
         frame .emu_swipe_before && own=1 || near swipe "swipe_page $*: no frame before the swipe - not checked"
       fi ;;
  esac
  swipe_go "$@"
  [ -z "$own" ] || swipe_moved .emu_swipe_before "swipe_page $*"
}

# swipe_xy x1 y1 x2 y2 [ms]: a swipe of the scenario by its own coordinates (landscape, another band, a dialog)
# with the check of swipe_page: the screen did not move - "!!" and 1 (T-732). check_emu_script.py own-swipe
# points a bare `adb shell input swipe` of a scenario here
swipe_xy() {
  local own=""
  if [ "${EMU_SWIPE_CHECK:-1}" != 0 ]; then
    frame .emu_swipe_before && own=1 || near swipe "swipe_xy $*: no frame before the swipe - not checked"
  fi
  adb shell input swipe "$1" "$2" "$3" "$4" "${5:-400}" < /dev/null > /dev/null 2>&1
  emu_sleep 1
  [ -z "$own" ] || swipe_moved .emu_swipe_before "swipe_xy $*"
}

# swipe_moved <frame before> <what>: the frame now against <frame before>, below the status bar and outside
# EMU_MASKS (emu_frame.py diff). Equal - "!! swipe: the screen did not move - the step proves nothing" and 1
# (T-732; T-228, lesson 10: the swipe of the scenario fell on the button row of a card, the frames before and
# after were equal byte for byte on API 30, and the PR said "text scrolls"). Not comparable - a near miss, 0
swipe_moved() {
  frame .emu_swipe_after || { near swipe "$2: no frame after the swipe - not checked"; return 0; }
  "$EMU_PY" "$EMU_GH/emu_frame.py" diff "$1" .emu_swipe_after --rows "$EMU_ROWS" $(emu_mask_args) \
    > /dev/null 2>&1
  case $? in
    0) fail "swipe: the screen did not move - the step proves nothing ($2)"; return 1 ;;
    1) return 0 ;;
    *) near swipe "$2: the frames not comparable - not checked"; return 0 ;;
  esac
}

# swipe_go up|down [short|exact]: the swipe of swipe_page itself, no check
swipe_go() {
  local band top bot x a b i n=6 cmd out
  band=$(uifind ui.xml --band 2>/dev/null) || band="252 2390"
  set -- "$1" "$2" $band
  top=$3; bot=$4
  x=${EMU_SWIPE_X:-720}
  # exact: by the label column - at x 720 the finger fell on the left edge of an "order index" box of the
  # tiles page or beside it run by run, the page went 50-70 px another way (T-505 pilots 14-15)
  [ "$2" = exact ] && x=${EMU_SWIPE_X:-300}
  if [ "$2" = short ]; then
    a=$(( (top + bot) / 2 + 200 )); b=$(( (top + bot) / 2 - 200 ))
  else
    a=$(( bot - (bot - top) / 6 )); b=$(( top + (bot - top) / 6 ))
  fi
  [ "$2" = exact ] && [ "$1" != up ] && { local t=$a; a=$b; b=$t; }
  # exact: the start not on a switch row, a field or a clickable node (the drag the same length): from a
  # switch row the page went up to 67 px another way run by run (T-505 pilots 16-17)
  if [ "$2" = exact ] && i=$(uifind ui.xml --free-y "$x" "$a" 2>/dev/null); then
    b=$(( b + i - a )); a=$i
  fi
  # exact: by the driver (A11yDriver drag@ - all events from one process, as UiAutomator swipes; T-505 decision
  # 11.11). Fallbacks: no driver or its drag failed - `input motionevent` on API 30-34 (a process per event:
  # on API 35 the first move came ~1 s late, the page went another way run by run and stood still on a
  # switch row, the survey ended at 9 of 24 screens - pilots 8-9), else the old swipe (frames not comparable)
  if [ "$2" = exact ] && a11y_build 2>/dev/null; then
    out=$(timeout 60 adb shell "CLASSPATH=/data/local/tmp/a11y.jar app_process / A11yDriver drag@$x,$a,$b" \
          < /dev/null 2>&1)
    case $out in
      *"drag@$x,$a,$b: done"*) emu_sleep 1; return 0 ;;
    esac
    near swipe "the drag of the driver failed: $(echo "$out" | tr '\r\n' '  ' | cut -c1-200)"
  fi
  if [ "$2" = exact ] && [ "${EMU_API:-35}" -ge 30 ] && [ "${EMU_API:-35}" -le 34 ]; then
    cmd="input motionevent DOWN $x $a"
    for i in $(seq 1 $n); do cmd="$cmd; input motionevent MOVE $x $(( a + (b - a) * i / n ))"; done
    adb shell "$cmd; sleep 0.3; input motionevent UP $x $b" < /dev/null > /dev/null 2>&1
  elif [ "$1" = up ] || [ "$2" = exact ]; then
    adb shell input swipe "$x" "$a" "$x" "$b" 400 < /dev/null > /dev/null 2>&1
  else
    adb shell input swipe "$x" "$b" "$x" "$a" 400 < /dev/null > /dev/null 2>&1
  fi
  emu_sleep 1
}

# scroll_past_why <regex> <look|""> <mode>: the tail of a scroll_to refusal when the node was in a dump wholly
# beyond the screen ([0,0][0,0]) - at that look or in the last dump; nothing otherwise
scroll_past_why() {
  local at=$2
  if [ -z "$at" ] && [ -s ui.xml ] && uifind ui.xml --offscreen "$1" > /dev/null 2>&1; then
    at=last
  fi
  [ -n "$at" ] || return 0
  if [ "$3" = exact ]; then
    printf "; '%s' was in the dump beyond the screen ([0,0][0,0], look %s) - passed even by exact drags, or hidden" "$1" "$at"
  else
    printf "; '%s' was in the dump beyond the screen ([0,0][0,0], look %s) - the swipe carried it past: --exact" "$1" "$at"
  fi
}

# page_still <a.xml> <b.xml>: the page did not move between two dumps - the same nodes, texts and names up to
# numbers (emu_frame.py same --ignore-digits): the home page ticks its clock and elapsed time every second, and
# by the plain `same` its top or end never came (T-776, lesson 3: 16 false "the page still moves" per API, T-808)
page_still() {
  "$EMU_PY" "$EMU_GH/emu_frame.py" same "$1" "$2" --ignore-digits
}

# scroll_to <regex> [swipes] [uifind options] [--exact]: swipe the page until the control is on the screen.
# The end of the page - the layout did not change after a swipe. Not reached - a frame not-reached-<time>, "!!"
# Goes toward the end of the page only (up only for a row under a pinned header): from below the row - after
# survey_page, which leaves the page at its end, or a step lower on the page - scroll_top first (T-675, lesson 1)
# The swipe flicks: the row comes at another y run by run and the flick may carry it past, to the end of the
# page (T-588, lesson 3, run 44180158751: 2 of 12 cases). --exact: the page goes by the finger only
# (swipe_page exact) - for a row of a settings page; not on pages with onPressAndHold (see swipe_page).
# A refusal names the look where the control was in the dump beyond the screen ([0,0][0,0]): passed, not absent
scroll_to() {
  local rx=$1 max=${2:-25} i rc a mode="" past=""
  [ $# -ge 2 ] && shift 2 || shift $#
  for a in "$@"; do
    [ "$a" = --exact ] && mode=exact
  done
  if [ -n "$mode" ]; then
    for a in "$@"; do
      shift
      [ "$a" = --exact ] || set -- "$@" "$a"
    done
  fi
  for i in $(seq 1 "$max"); do
    dump || { emu_sleep 1; continue; }
    find_ui "$rx" "$@"; rc=$?
    if [ $rc -eq 0 ]; then
      say "scrolled to '$rx' ($i): at $EMU_AT"
      [ "$i" -gt 6 ] && near scroll "'$rx' after $i looks"
      return 0
    fi
    if [ $rc -eq 2 ]; then
      fail "scroll to '$rx': two or more on the screen ($EMU_WHY)"
      return 1
    fi
    # none on the screen, but in the dump wholly beyond the edge, bounds [0,0][0,0] (find_ui drops it): the
    # first look where it was so - the cause of the refusal below, if one comes (T-602, lesson 3: the hint of
    # Clinchers was in the dump at 0x0, the log said only "end of the page", the cause was taken for the regex)
    if [ $rc -eq 1 ] && [ -z "$past" ] && uifind ui.xml --offscreen "$rx" > /dev/null 2>&1; then
      past=$i
    fi
    cp ui.xml .emu_s.xml
    case $EMU_WHY in
      *above*) swipe_page down ${mode:-short} ;;
      *) swipe_page up $mode ;;
    esac
    # the end: the same nodes with the same texts (by the layout only, rows of one height scrolled by
    # whole rows would look like the end)
    if dump && page_still .emu_s.xml ui.xml; then
      # at the end from the first look: the row may be above - scroll_to never goes back up (T-675, lesson 1:
      # the second size after the survey of the first, 45047414549)
      if [ "$i" = 1 ]; then
        fail "scroll to '$rx': end of the page, not found$(scroll_past_why "$rx" "$past" "$mode"); the page was at its end at the first look - scroll_to goes down only: scroll_top before it"
      else
        fail "scroll to '$rx': end of the page, not found$(scroll_past_why "$rx" "$past" "$mode")"
      fi
      shot "not-reached-$(date +%s)" now
      return 1
    fi
  done
  fail "scroll to '$rx': not reached in $max swipes ($EMU_WHY)$(scroll_past_why "$rx" "$past" "$mode")"
  shot "not-reached-$(date +%s)" now
  return 1
}

# scroll_top [swipes]: down until the screen stops changing (the old copies swiped five times blind)
scroll_top() {
  local i
  for i in $(seq 1 "${1:-15}"); do
    dump || return 1
    cp ui.xml .emu_s.xml
    swipe_page down
    dump && page_still .emu_s.xml ui.xml && return 0
  done
  fail "scroll to the top: the page still moves after ${1:-15} swipes"
}

# survey_page <name> [swipes]: the page from the top to its end, a frame and a dump of every screen
# (survey-<name>-NN) - for writing the steps by what is on the screen, not by the QML code;
# check_emu_script.py --dumps <dir> checks the regexes of a scenario against them
survey_page() {
  local i
  ensure_app || { fail "survey $1: the app is not on top"; return 1; }
  scroll_top
  for i in $(seq -w 1 "${2:-30}"); do
    # the flick and the scroll indicator after the swipe: the frame of the same rows run by run
    settle
    shot "survey-$1-$i"
    cp "dumps/survey-$1-$i.xml" .emu_s.xml 2>/dev/null || { fail "survey $1: no dump of screen $i"; return 1; }
    swipe_page up exact
    if dump && page_still .emu_s.xml ui.xml; then
      # not moved is not yet the end: a control under the finger may take the drag (T-505 pilot 8, API 35:
      # x 720 on "order index" of the tiles page, the survey ended at 5 of 24 screens) - once more by the
      # middle of the screen (exact goes by the label column x 300). The column chosen by the scenario
      # (EMU_SWIPE_X) stays: x 720 was the "+" of a SpinBox at the end of gears.qml, the retry changed the
      # value and the end was never seen (T-561, 43733376642)
      EMU_SWIPE_X=${EMU_SWIPE_X:-720} swipe_page up exact
      if dump && page_still .emu_s.xml ui.xml; then
        # the end is proved by a move back: a page that goes neither way is a swipe that does not work
        # (T-505, lesson 2: pilot 9 "ended" at 9 of 24 screens on a switch row), not its end
        swipe_page down exact
        if dump && ! page_still .emu_s.xml ui.xml; then
          say "survey $1: end of the page at $i"
          return 0
        fi
        if [ "$i" -eq 1 ]; then
          near survey "$1: one screen - the page moves neither way"
          return 0
        fi
        fail "survey $1: the page moves neither way at $i - the swipe does not work, not the end"
        shot "survey-$1-stuck" now
        return 1
      fi
      near survey "$1: the page did not move at $i, moved by x ${EMU_SWIPE_X:-720}"
    fi
  done
  near survey "$1: not at the end after ${2:-30} screens"
}

# app_frame <shot> <what>: the frame has a dump, and it is a screen of the app - a check on the launcher
# or another window proves nothing ("not on the screen" passed there: T-505 pilot 42860387276)
app_frame() {
  local pkg
  if [ ! -s "dumps/$1.xml" ]; then
    fail "check $1: $2: no dump of the frame"
    return 1
  fi
  pkg=$(uifind "dumps/$1.xml" --package)
  if [ -n "$pkg" ] && [ "$pkg" != "$PKG" ]; then
    fail "check $1: $2: the frame is not of the app ($pkg on top)"
    return 1
  fi
}

# expect <shot> <regex> <what> [uifind options]: the control is on the screen in the dump of that frame -
# not only in the tree (a page kept under the next one, the header copy under the menu: T-392, T-487)
expect() {
  local s=$1 rx=$2 what=$3 n
  shift 3
  app_frame "$s" "$what" || return 1
  n=$(uifind "dumps/$s.xml" --count "$rx" "$@")
  if [ "${n:-0}" -ge 1 ]; then
    say "check $s: $what: OK"
    return 0
  fi
  uifind "dumps/$s.xml" "$rx" "$@" > /dev/null 2> .emu_err
  fail "check $s: $what: '$rx' not on the screen $(tr '\n' ' ' < .emu_err)"
}

# expect_not <shot> <regex> <what>: no such control on the screen of that frame
expect_not() {
  local n
  app_frame "$1" "$3" || return 1
  n=$(uifind "dumps/$1.xml" --count "$2")
  if [ "${n:-1}" = 0 ]; then
    say "check $1: $3: OK"
  else
    fail "check $1: $3: '$2' is on the screen"
  fi
}

# expect_modal <shot> <regex> <what> [--header]: the window open on that frame (the layer holding the
# control <regex>) leaves nothing under it to a screen reader - no node of another layer that can be
# pressed (modal_bg.py, T-1074: Qt 5.15 keeps the items under a modal Popup in the accessibility tree,
# QTBUG-140200, and TalkBack presses them past the window). The nodes of the app header are listed as
# "~~ near header-under-modal" and fail only with --header (in master nothing hides the header; PR 4645
# adds window.modalOpen). Read-only text under the window (TalkBack reads it, cannot press it) is a near miss,
# not a failure. Green only on the codes 0 and 4 of modal_bg.py: any other (a crash, a killed process) fails
expect_modal() {
  local s=$1 rx=$2 what=$3 code header=""
  shift 3
  if [ "$#" -gt 1 ] || { [ "$#" = 1 ] && [ "$1" != --header ]; }; then
    fail "check $s: $what: expect_modal takes only --header after <what>, not '$*'"
    return 1
  fi
  [ "$1" = --header ] && header=--header
  app_frame "$s" "$what" || return 1
  "$EMU_PY" "$EMU_GH/modal_bg.py" "dumps/$s.xml" "$rx" $header > .emu_modal 2> .emu_err
  code=$?
  case $code in
    0|1|4) ;;
    2) fail "check $s: $what: the window is not known - $(tr '\n' ' ' < .emu_err)"; return 1 ;;
    *) fail "check $s: $what: modal_bg.py exit $code - $(tail -3 .emu_err | tr '\n' ' ')"; return 1 ;;
  esac
  if grep -q '^action header ' .emu_modal && [ -z "$header" ]; then
    near header-under-modal "$s: $(grep -c '^action header ' .emu_modal) header nodes under '$rx'"
  fi
  if [ "$code" = 4 ]; then
    near text-under-modal "$s: $(grep -c '^text ' .emu_modal) read-only nodes under '$rx'"
  fi
  if [ "$code" = 1 ]; then
    if [ -n "$header" ]; then
      grep '^action ' .emu_modal > .emu_err
    else
      grep '^action ' .emu_modal | grep -v '^action header ' > .emu_err
    fi
    fail "check $s: $what: under the window $(wc -l < .emu_err) nodes - $(head -5 .emu_err | cut -d' ' -f3- | tr '\n' ';')"
    cat .emu_modal >> "$STEPLOG"
    return 1
  fi
  say "check $s: $what: OK"
}

# checked_of <dump> <regex>: true/false of the switch with that name on the screen, empty if none
checked_of() {
  local r
  r=$(uifind "$1" "$2" --checkable 2>/dev/null) || return 1
  set -- $r
  echo "$4"
}

# row_toggle <shot> <regex> [--right N]: the switch row off by a tap and on again - frames <shot>,
# <shot>-off, <shot>-on and a check that the state went b -> !b -> b
row_toggle() {
  local s=$1 rx=$2 b a c x y name right
  shift 2
  if ! bring_in "$rx" 15 --checkable; then
    fail "$s: no switch row '$rx' ($EMU_WHY)"; shot "$s-none" now; return 1
  fi
  still
  shot "$s"
  find_ui "$rx" --checkable "$@" || { fail "$s: '$rx' gone ($EMU_WHY)"; return 1; }
  # the name found, not only the pattern (T-498 lesson 6: '^user_.*' took QZWS on master, qz on the branch)
  name=$(uifind ui.xml "$rx" --checkable "$@" --name 2>/dev/null)
  case " $* " in *" --right "*) right=1 ;; *) right= ;; esac
  set -- $EMU_AT
  x=$1; y=$2; b=$4
  say "tap row '$rx' = '$name' at $x $y (checked $b)"
  adb shell input tap "$x" "$y" < /dev/null > /dev/null 2>&1
  emu_sleep 3
  shot "$s-off"
  a=$(checked_of "dumps/$s-off.xml" "$rx")
  # the row did not turn by its middle: IndicatorOnlySwitch turns by the indicator only (MouseArea, mouse.x
  # > width - indicator.width) - once more 90 px in from the right end, as --right 90, and a near miss
  # (T-619 lesson 2: the case red, ~20 min and a rerun)
  if [ -z "$right" ] && [ -n "$b" ] && [ "$a" = "$b" ]; then
    x=$(( $7 - 90 ))
    near row-toggle "'$rx' did not turn by the middle of the row: tap at $x $y (the indicator); add --right 90"
    adb shell input tap "$x" "$y" < /dev/null > /dev/null 2>&1
    emu_sleep 3
    shot "$s-off"
    a=$(checked_of "dumps/$s-off.xml" "$rx")
  fi
  adb shell input tap "$x" "$y" < /dev/null > /dev/null 2>&1
  emu_sleep 3
  shot "$s-on"
  c=$(checked_of "dumps/$s-on.xml" "$rx")
  if [ -n "$b" ] && [ -n "$a" ] && [ "$b" != "$a" ] && [ "$c" = "$b" ]; then
    say "check $s-on: switch row '$rx' off and on again ($b -> $a -> $c): OK"
  else
    fail "check $s-on: switch row '$rx': $b -> $a -> $c"
  fi
}

# app_uid: the uid of the installed app, empty without it - dumpsys package answers on every API (cmd package
# list packages -U only from API 26). The line is "userId=<uid>" up to API 33 and "appId=<uid>" from API 34
# (Settings.java: android-13.0.0_r1:4518, android-14.0.0_r1:4703; T-659, run 44962906325 API 35)
app_uid() {
  adb shell dumpsys package "$PKG" < /dev/null 2> /dev/null | tr -d '\r' \
    | sed -n -e 's/^ *userId=\([0-9][0-9]*\).*/\1/p' -e 's/^ *appId=\([0-9][0-9]*\).*/\1/p' | head -1
}

# dev_exists <path>: the path is on the device - by the output, not the exit code: before API 24 adb shell
# answers 0 always (as pm path, pidof above)
dev_exists() {
  adb shell "[ -e \"$1\" ] && echo yes" < /dev/null 2> /dev/null | tr -d '\r' | grep -q '^yes$'
}

# install_apk <apk>: a clean install with the permissions a run needs, by API; not installed - red at once.
# /sdcard/Documents/QZ of the previous install goes too: the new install gets a new uid and does not see those
# files (API 35: the programs list empty, Save & Start does not start - T-596 lesson 2) or asks about "a previous
# installation" (T-514, run 43015224696). Removed by the old uid while the app is still installed - by shell or root
# it may stay or MediaProvider keeps it and the next install gets "File exists" (runs 43019114307, 43021054533).
# KEEP_QZ_FILES=1 - keep them (a case that checks the box of a previous installation lays its files itself).
# The app already uninstalled by the scenario (adb uninstall before install_apk): no uid to remove them by - a
# warning "~~" with the folder listed, not red (t516, t565, t646 do so; drop that uninstall - install_apk does it)
install_apk() {
  local p api uid
  uid=$(app_uid)
  if [ -z "$KEEP_QZ_FILES" ] && [ -n "$uid" ]; then
    adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
    adb shell "su $uid,$uid,9997 sh -c 'rm -rf /sdcard/Documents/QZ'" < /dev/null >> "$STEPLOG" 2>&1
  fi
  adb uninstall "$PKG" < /dev/null > /dev/null 2>&1
  if [ -z "$KEEP_QZ_FILES" ] && dev_exists /sdcard/Documents/QZ; then
    adb shell "su 0 ls -lnR /sdcard/Documents/QZ" < /dev/null >> "$STEPLOG" 2>&1
    if [ -n "$uid" ]; then
      proves_nothing "/sdcard/Documents/QZ left from the previous install (uid $uid)"
    fi
    say "~~ install_apk: /sdcard/Documents/QZ of an app uninstalled before install_apk stays - the new install may not see it (T-596 lesson 2); drop the adb uninstall before install_apk"
  fi
  adb install "$1" < /dev/null >> "$STEPLOG" 2>&1
  # API 21/23: pm path answers 0 without the package too - look for "package:"
  adb shell pm path "$PKG" < /dev/null 2>/dev/null | grep -q package: || proves_nothing "$1 not installed"
  api=${EMU_API:-$(adb shell getprop ro.build.version.sdk < /dev/null | tr -d '\r')}
  for p in ACCESS_FINE_LOCATION ACCESS_COARSE_LOCATION; do
    adb shell pm grant "$PKG" "android.permission.$p" < /dev/null > /dev/null 2>&1
  done
  # API 23-32: the box "access photos, media, and files" over the app (T-415; on API 30 too - the STORAGE box
  # of the T-505 pilot 42862769060); from API 33 READ_MEDIA_* replace them
  [ "$api" -lt 33 ] && for p in READ_EXTERNAL_STORAGE WRITE_EXTERNAL_STORAGE; do
    adb shell pm grant "$PKG" "android.permission.$p" < /dev/null > /dev/null 2>&1
  done
  [ "$api" -ge 31 ] && for p in BLUETOOTH_ADVERTISE BLUETOOTH_CONNECT BLUETOOTH_SCAN; do
    adb shell pm grant "$PKG" "android.permission.$p" < /dev/null > /dev/null 2>&1
  done
  [ "$api" -ge 33 ] && adb shell pm grant "$PKG" android.permission.POST_NOTIFICATIONS < /dev/null > /dev/null 2>&1
  [ "$api" -ge 30 ] && adb shell appops set "$PKG" MANAGE_EXTERNAL_STORAGE allow < /dev/null > /dev/null 2>&1
  # API 34+: without health.WRITE_* the Health Connect onboarding comes over the app (T-276, T-385)
  [ "$api" -ge 34 ] && for p in EXERCISE DISTANCE TOTAL_CALORIES_BURNED HEART_RATE POWER SPEED \
      CYCLING_PEDALING_CADENCE ELEVATION_GAINED STEPS STEPS_CADENCE HEART_RATE_VARIABILITY; do
    adb shell pm grant "$PKG" "android.permission.health.WRITE_$p" < /dev/null > /dev/null 2>&1
  done
  say "== installed $1"
}

# TalkBack on and off (image API 35 with Google TalkBack; recipe - notes/talkback-in-emulator-2026-10-15.md).
# adb root restarts adbd: logcat_start again after it
TB_PKG=com.google.android.marvin.talkback
tb_on() {
  local dir
  adb shell am force-stop "$TB_PKG" < /dev/null > /dev/null 2>&1
  adb root >> "$STEPLOG" 2>&1
  # with a limit: without it a lost device held the job until the CI timeout (T-588, lesson 3: 40 min)
  timeout 120 adb wait-for-device < /dev/null >> "$STEPLOG" 2>&1 || near adb "wait-for-device: no device in 120 s"
  # root now: qt_ready, turned off by a look without root, looks again
  [ "$EMU_QT_FUTEX" = off ] && EMU_QT_FUTEX=""
  emu_sleep 3
  printf '%s\n' "<?xml version='1.0' encoding='utf-8' standalone='yes' ?>" '<map>' \
    '    <boolean name="pref_tts_overlay" value="true" />' \
    '    <boolean name="first_time_user" value="false" />' \
    '    <boolean name="pref_has_performed_restore_key" value="true" />' '</map>' > tbprefs.xml
  adb push tbprefs.xml /data/local/tmp/tbprefs.xml < /dev/null > /dev/null 2>&1
  for dir in "/data/user_de/0/$TB_PKG" "/data/data/$TB_PKG"; do
    adb shell "mkdir -p $dir/shared_prefs && cp /data/local/tmp/tbprefs.xml $dir/shared_prefs/${TB_PKG}_preferences.xml \
      && chown -R \$(stat -c %u:%g $dir) $dir/shared_prefs && chmod 771 $dir/shared_prefs \
      && chmod 660 $dir/shared_prefs/${TB_PKG}_preferences.xml && restorecon -R $dir/shared_prefs" < /dev/null >> "$STEPLOG" 2>&1
  done
  adb shell "rm -rf /data/local/tmp/tbshots; mkdir -p /data/local/tmp/tbshots" < /dev/null > /dev/null 2>&1
  # TalkBack 15 asks POST_NOTIFICATIONS on each start; its box becomes the active window and the driver
  # then sees no tree of the app (T-514, lesson 11)
  [ "${EMU_API:-35}" -ge 33 ] && adb shell pm grant "$TB_PKG" android.permission.POST_NOTIFICATIONS < /dev/null >> "$STEPLOG" 2>&1
  adb shell settings put secure enabled_accessibility_services "$TB_PKG/$TB_PKG.TalkBackService" < /dev/null >> "$STEPLOG" 2>&1
  adb shell settings put secure accessibility_enabled 1 < /dev/null >> "$STEPLOG" 2>&1
  adb shell settings put secure touch_exploration_enabled 1 < /dev/null >> "$STEPLOG" 2>&1
  emu_sleep 15
  say "== talkback on"
}
tb_off() {
  say "== talkback off"
  adb shell settings put secure touch_exploration_enabled 0 < /dev/null >> "$STEPLOG" 2>&1
  adb shell settings put secure enabled_accessibility_services null < /dev/null >> "$STEPLOG" 2>&1
  adb shell settings put secure accessibility_enabled 0 < /dev/null >> "$STEPLOG" 2>&1
}
# tb_check <regex> <drv name> <what>: a line of the driver output matches
tb_check() {
  if grep -q -E "$1" "drv/$2.txt"; then
    say "check $2: $3: OK"
  else
    fail "check $2: $3: no /$1/ in drv/$2.txt"
  fi
}
# tb_check_not <regex> <drv name> <what>: no line of the driver output matches. A claim "A, not B" needs both
# halves: tb_check for A and tb_check_not for B (T-565, lesson 2: "swipes go over the menu items" passed while
# the Bluetooth icon under the drawer was in the series). No drv file - a fail, not "nothing found"
tb_check_not() {
  local hit
  if [ ! -f "drv/$2.txt" ]; then
    fail "check $2: $3: no drv/$2.txt"
  elif hit=$(grep -n -m 1 -E "$1" "drv/$2.txt"); then
    fail "check $2: $3: /$1/ in drv/$2.txt:${hit%%:*}"
  else
    say "check $2: $3: no /$1/: OK"
  fi
}

# finish: ANR or crash of the app in the whole log, at least one check, steps.log to the job log, the code
finish() {
  logcat_stop
  say "== ANR / crash in the whole log:"
  if [ ! -s full_logcat.txt ]; then
    # no log is not "no crash": the logcat died (adb root restarts adbd) or was never started
    fail "check log: full_logcat.txt is empty or missing - ANR and crashes not checked"
  elif grep -a -E "ANR in $PKG|Process: $PKG,|Fatal signal.*${PKG##*.}" full_logcat.txt >> "$STEPLOG"; then
    fail "check log: ANR or crash"
  else
    say "none"
  fi
  local p mine only_b=""
  local -a pats
  read -r -a pats <<< "$(emu_cases)"
  [ "${#pats[@]}" = 0 ] || only_b=1
  for p in "${pats[@]}"; do
    # a job of one side (EMU_SIDE): a pattern of the other side selects its cases in the other job.
    # Of side b - a case part beginning with b; any other (h*, a one-side scenario's wl, *) - of side h
    mine=h
    case ${p#*/} in b*) mine=b ;; esac
    [ "$mine" = b ] || only_b=""
    case $EMU_CASES_HIT in
      *" $p "*) ;;
      *)
        if [ -n "$EMU_SIDE" ] && [ "$mine" != "$EMU_SIDE" ]; then
          say "== cases: '$p' - for the job of side $mine"
        else
          fail "cases: '$p' selected no case - a typo, a case of a skipped side, or no such function/case"
        fi ;;
    esac
  done
  [ -z "$EMU_PARTIAL" ] || say "== partial run:$EMU_PARTIAL the last run before the beta and a PR is a full one"
  say "== time: $SECONDS s"
  if ! grep -q -E "^check " "$STEPLOG"; then
    # side b is the build before the change: frames and "before" lines, its checks are optional - the checks
    # of the run are in the job of side h, which still needs one (T-653: side b of API 30 has no cases).
    # Cases of side b only (a run "the defect is on master", t642 $c-2-defect): the checks are in the job of
    # side b, and the job of side h has nothing to run (T-660, the review)
    if [ "$EMU_SIDE" = b ] && [ -z "$only_b" ]; then
      say "== side b only: no check here - the checks are in the job of side h"
    elif [ "$EMU_SIDE" = h ] && [ -n "$only_b" ]; then
      say "== cases of side b only: no check here - the checks are in the job of side b"
    elif [ -n "$only_b" ]; then
      fail "no check ran: the cases are of side b only, and its cases have no check - the run proves nothing"
    else
      fail "no check ran: the run proves nothing"
    fi
  fi
  say "== near misses: $(grep -c '^~~ near' "$STEPLOG"), failures: $(grep -c '^!! ' "$STEPLOG")"
  cat "$STEPLOG"
  exit "$FAILED"
}
