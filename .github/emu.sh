#!/bin/bash
# Test only (T-858): the floating window button without the overlay permission.
#   head (apk-head): test/t858-floating = fix/floating-restricted-settings 632da97a5 (master e3b50fd30 + the change;
#     step 2 names the three dots in words) + CI trim (run 47933838874)
#   base (apk-base): test/t858-base = master e3b50fd30 + the same CI trim (run 47905554457)
# emu-split: sides
# The head: FloatingHandler.show() on Android 15+ (API 35) for an app installed from a file (package source
# LOCAL_FILE 3 / DOWNLOADED_FILE 4) without the permission opens nothing and QML shows popupFloatingRestricted
# (Open - the permission screen, Cancel); below API 35 or another source - the permission screen at once, as
# master. And floating_open follows the window: master flips it anyway, so after the permission is given the
# next tap only "closes" the window that is not there, and the window opens on the third tap; the head - on the
# first one. The package source is set by reinstalling with `pm install --package-source 4` (AOSP 15
# PackageManagerShellCommand:3591; the option is there from API 33 - on API 30 the source stays OTHER, and the
# head must behave as master there anyway). The overlay permission - `appops set SYSTEM_ALERT_WINDOW`.
# Cases:
#   <side>m - en, modern, source 4: tap without the permission (head API 35: the box, Cancel, tap again, Open ->
#             the permission screen; else the permission screen at once), Back; the permission given: the
#             window by the first tap (head) or the third (base); the window dragged off the button, the next
#             tap closes it (head)
#   ha - head, en, modern, source OTHER (adb): the permission screen at once, no box (a store or adb install)
#   hc - head, en, classic, source 4: the native box of Android (Yes/No); Back noted, No closes it
#   hr - head, ru, modern, source 4: the box in Russian (the frame for the user)
#   <side>s - en, modern, source 4, floating_startup with the fake bike: master - the permission screen when the
#             device connects, head API 35 - the box (startup_case)
# On API 35+ bm and hm are recorded (bm.mp4, hm.mp4 and the marks of their frames) for the PR video.
# The dimming of the modern box is not checked: UiMessageDialog is not changed by the head.
. .github/lib.sh
. .github/qz.sh

PERM_SCREEN='^(Display over other apps|Appear on top|Поверх других приложений)$'
BOX_TITLE='^(Allow the Floating Window|Разрешите плавающее окно)$'
BOX_OPEN='^(Open|Открыть)$'
BOX_CANCEL='^(Cancel|Отмена)$'
FLOAT_BTN='^(Floating window|Плавающее окно)$'
APK_FILE=/data/local/tmp/t858-qz.apk
# the home page, not the first run wizard: bluetooth_lastdevice_name with no such device (no fake device: run
# 47917781711 - the fake bike started a workout in the modern look, and the first start after each install on
# API 35 hung on both sides, then ANR "No response to onStartJob"); skipLocationServicesDialog - the "Permissions
# Required" box of QZ on old images. The workflow runs API 30 and 35 only; below 30 the scenario is not meant to
# run (install_apk grants READ_EXTERNAL_STORAGE and WRITE_EXTERNAL_STORAGE below 33 anyway)
CONF_COMMON="bluetooth_lastdevice_name=T858-NONE skipLocationServicesDialog=true"

# the box is expected: head on API 35+ with the package source of a file
box_expected() { [ "$side" = h ] && [ "${EMU_API:-0}" -ge 35 ] && [ "$1" = 4 ]; }

# set_source <apk> <source>: reinstall over the install of install_apk (grants kept) with that package source;
# OTHER - nothing to do (adb install). The source is read back from dumpsys package into steps.log
set_source() {
  if [ "$2" != other ]; then
    if [ "${EMU_API:-0}" -lt 33 ]; then
      say "source $2: no --package-source below API 33 (API $EMU_API) - the source stays as adb install left it"
    else
      adb push "$1" "$APK_FILE" < /dev/null >> "$STEPLOG" 2>&1
      adb shell pm install -r --package-source "$2" "$APK_FILE" < /dev/null >> "$STEPLOG" 2>&1
      adb shell rm -f "$APK_FILE" < /dev/null > /dev/null 2>&1
    fi
  fi
  say "package source: $(adb shell dumpsys package "$PKG" < /dev/null 2>/dev/null | tr -d '\r' | grep -m1 -o 'packageSource=[0-9]*')"
}

# overlay <mode>: the overlay permission of QZ; a new case - the point of the button is taken again (tap_float)
overlay() {
  FLOAT_XY=""
  adb shell appops set "$PKG" SYSTEM_ALERT_WINDOW "$1" < /dev/null > /dev/null 2>&1
  say "overlay: $(adb shell appops get "$PKG" SYSTEM_ALERT_WINDOW < /dev/null 2>&1 | tr -d '\r' | head -n 1)"
}

# calm_down: before a start of QZ, the 1 min load of the emulator below 2 per core (150 s at most). Run 47924594023
# attempt 2: load 33 a minute after the boot - Pixel Launcher "isn't responding" and QZ ANR "No response to
# onStartJob" at its first start (master too, run 47917781711); attempt 1 of the same code - no ANR
calm_down() {
  local cores lim l i
  cores=$(adb shell nproc < /dev/null 2>/dev/null | tr -d '\r')
  lim=$(( ${cores:-2} * 2 ))
  for i in $(seq 1 30); do
    l=$(adb shell cat /proc/loadavg < /dev/null 2>/dev/null | cut -d' ' -f1 | cut -d. -f1)
    if [ "${l:-99}" -lt "$lim" ]; then
      say "load $l (limit $lim) after $(( (i - 1) * 5 )) s"
      return 0
    fi
    emu_sleep 5
  done
  near load "the load still $l (limit $lim) after 150 s"
}

# window_low: the floating window opens at the top left (FloatingWindowGFG: gravity TOP|LEFT, x 0, y 0) over the
# button - run 47917781711, the next tap went into the window; `input swipe` does not drag it (run 47921397977).
# Its saved place instead: SharedPreferences "FloatingWindowGFG", read by the service when it starts. Written
# before the first window of this process (start_case stops the app)
window_low() {
  printf '%s\n' "<?xml version='1.0' encoding='utf-8' standalone='yes' ?>" '<map>' \
    '    <int name="floatWindowLayoutUpdateParamX" value="0" />' \
    '    <int name="floatWindowLayoutUpdateParamY" value="1400" />' '</map>' > t858-prefs.xml
  adb push t858-prefs.xml /data/local/tmp/t858-prefs.xml < /dev/null > /dev/null 2>&1
  adb shell "run-as $PKG mkdir -p shared_prefs" < /dev/null > /dev/null 2>&1
  adb shell "run-as $PKG cp /data/local/tmp/t858-prefs.xml shared_prefs/FloatingWindowGFG.xml" < /dev/null > /dev/null 2>&1
  adb shell "run-as $PKG cat shared_prefs/FloatingWindowGFG.xml" < /dev/null 2>&1 | grep -q 'value="1400"' ||
    near window "FloatingWindowGFG.xml not written - the window may cover the button"
}

# float_running: the service of the floating window (FloatingWindowGFG) is running
float_running() {
  adb shell dumpsys activity services "$PKG" < /dev/null 2>/dev/null | grep -q FloatingWindowGFG
}

# tap_float <case> <modern> <landing regex | -> [seconds]: one tap of the floating window button. A plain touch
# at the button found in the dump, not tap_ui: with the permission a tap of master changes nothing on the screen
# (the flag bug), and tap_ui would call that no-effect. The point is taken once per case (FLOAT_XY): the window,
# once open, may lie over the header. "-" - no landing to wait for (the window is checked by its service)
tap_float() {
  local c=$1 modern=$2 land=$3 secs=${4:-20}
  if [ -z "$FLOAT_XY" ]; then
    dump || { fail "$c: no dump before the tap of the floating button"; return 1; }
    if [ "$modern" = true ]; then
      FLOAT_XY=$(uifind ui.xml "$FLOAT_BTN" --first | cut -d' ' -f1,2)
    else
      FLOAT_XY=$("$EMU_PY" .github/t858_next.py ui.xml)
    fi
    [ -n "$FLOAT_XY" ] || { fail "$c: the floating button not found (modern $modern)"; shot "$c-0-no-button" now; return 1; }
    say "$c: the floating button at $FLOAT_XY"
  fi
  # shellcheck disable=SC2086
  adb shell input tap $FLOAT_XY < /dev/null > /dev/null 2>&1
  [ "$land" = - ] && return 0
  wait_ui "$land" "$secs" || { fail "$c: '$land' not shown after the tap"; shot "$c-0-no-landing" now; return 1; }
}

# back_to_app <case>: Back from the permission screen of Android to QZ
back_to_app() {
  adb shell input keyevent 4 < /dev/null > /dev/null 2>&1
  wait_ui "$FLOAT_BTN" 20 || { fail "$1: QZ not back after Back from the permission screen"; shot "$1-0-not-back" now; return 1; }
}

# windows_check <case> <frame> <want>: the floating window service running (want=on) or not (off)
windows_check() {
  local got
  emu_sleep 3
  if float_running; then got=on; else got=off; fi
  if [ "$got" = "$3" ]; then
    say "check $2: the floating window $3: OK"
  else
    fail "check $2: the floating window $got, expected $3"
  fi
}

# rec_start <case> / rec_stop: screenrecord of the case for the before/after video of the upstream PR (visual
# validation, docs/android-testing/visual-pr-validation.md): <case>.mp4, and <case>-marks.txt - each frame of
# the case with the seconds since the start of the recording, taken before its screencap (the steps of the two
# sides are aligned by them and by the frames). 720x1280 as the UI comparison workflow of upstream
REC_C=""
rec_start() {
  adb shell rm -f /sdcard/t858-rec.mp4 < /dev/null > /dev/null 2>&1
  adb shell screenrecord --size 720x1280 --time-limit 170 /sdcard/t858-rec.mp4 < /dev/null > /dev/null 2>&1 &
  REC_PID=$!
  REC_T0=$(date +%s.%N)
  emu_sleep 2
  if kill -0 "$REC_PID" 2> /dev/null; then
    REC_C=$1
    : > "$1-marks.txt"
    say "rec $1: started"
  else
    near rec "$1: screenrecord did not start"
  fi
}
rec_stop() {
  local alive=no i
  [ -n "$REC_C" ] || return 0
  emu_sleep 2
  kill -0 "$REC_PID" 2> /dev/null && alive=yes
  adb shell pkill -INT screenrecord < /dev/null > /dev/null 2>&1
  for i in $(seq 1 15); do kill -0 "$REC_PID" 2> /dev/null || break; emu_sleep 1; done
  kill "$REC_PID" 2> /dev/null
  emu_sleep 1
  adb pull /sdcard/t858-rec.mp4 "$REC_C.mp4" < /dev/null >> "$STEPLOG" 2>&1
  adb shell rm -f /sdcard/t858-rec.mp4 < /dev/null > /dev/null 2>&1
  [ "$alive" = yes ] || near rec "$REC_C: the recording ended by its time limit before the case - the video is cut"
  if [ -s "$REC_C.mp4" ]; then say "rec $REC_C: $(wc -c < "$REC_C.mp4") bytes"; else near rec "$REC_C: no video"; fi
  REC_C=""
}
# mark <frame>: the frame in the marks of the recording (if one goes), just before its shot
mark() {
  [ -n "$REC_C" ] || return 0
  echo "$1 $(echo "$(date +%s.%N) $REC_T0" | awk '{printf "%.2f", $1 - $2}')" >> "$REC_C-marks.txt"
}

# perm_case <case> <modern> <lang> <source>: the button without the permission, then with it; the main case of
# each side on API 35+ is recorded (rec_stop - by the caller, after any return)
perm_case() {
  local c=$1 modern=$2 lang=$3 src=$4 taps
  overlay default
  calm_down
  start_case "$c" $CONF_COMMON app_language="$lang" ui_modern="$modern" ui_theme_mode=light || return 1
  if [ "${EMU_API:-0}" -ge 35 ] && [ "$c" = "${side}m" ]; then rec_start "$c"; fi
  mark "$c-1-home"; shot "$c-1-home"
  if box_expected "$src"; then
    tap_float "$c" "$modern" "$BOX_TITLE" || return 1
    settle
    mark "$c-2-box"; shot "$c-2-box"
    expect "$c-2-box" "$BOX_OPEN" "the Open button of the box"
    expect "$c-2-box" "$BOX_CANCEL" "the Cancel button of the box"
    expect_not "$c-2-box" "$PERM_SCREEN" "no permission screen under the box"
    tap_ui "$BOX_CANCEL" "$FLOAT_BTN" 15 || { mark "$c-0-box-stays"; shot "$c-0-box-stays" now; return 1; }
    settle
    mark "$c-3-cancel"; shot "$c-3-cancel"
    expect_not "$c-3-cancel" "$BOX_TITLE" "the box closed by Cancel"
    windows_check "$c" "$c-3-cancel" off
    tap_float "$c" "$modern" "$BOX_TITLE" || return 1
    settle
    mark "$c-4-box-again"; shot "$c-4-box-again"
    tap_ui "$BOX_OPEN" "$PERM_SCREEN" 20 --first || { mark "$c-0-no-perm-screen"; shot "$c-0-no-perm-screen" now; return 1; }
  else
    tap_float "$c" "$modern" "$PERM_SCREEN" || return 1
  fi
  settle
  mark "$c-5-perm-screen"; shot "$c-5-perm-screen"
  back_to_app "$c" || return 1
  settle
  mark "$c-6-back"; shot "$c-6-back"
  expect_not "$c-6-back" "$BOX_TITLE" "no box after Back from the permission screen"
  windows_check "$c" "$c-6-back" off
  # the permission given: the head opens the window by the first tap, master by the third
  overlay allow
  window_low
  if [ "$side" = b ]; then taps="off on"; else taps="on"; fi
  local n=0 want
  for want in $taps; do
    n=$((n + 1))
    tap_float "$c" "$modern" - || return 1
    emu_sleep 2
    mark "$c-7-tap$n"; shot "$c-7-tap$n"
    windows_check "$c" "$c-7-tap$n" "$want"
  done
  if [ "$side" = h ]; then
    tap_float "$c" "$modern" - || return 1
    emu_sleep 2
    mark "$c-8-closed"; shot "$c-8-closed"
    windows_check "$c" "$c-8-closed" off
  fi
}

# classic_case <case>: the native box of the classic look, closed by Back
classic_case() {
  local c=$1
  overlay default
  calm_down
  start_case "$c" $CONF_COMMON app_language=en ui_modern=false || return 1
  if [ "${EMU_API:-0}" -lt 35 ]; then
    say "$c: API $EMU_API - no box below 35 (perm_case covers it)"
    return 0
  fi
  tap_float "$c" false "$BOX_TITLE" || return 1
  settle
  shot "$c-1-box"
  expect "$c-1-box" '^(Yes|OK)$' "the Yes button of the native box"
  # Back: run 47917781711 - the native box stays (as the other boxes of the classic look); only noted, No closes it
  adb shell input keyevent 4 < /dev/null > /dev/null 2>&1
  emu_sleep 2
  shot "$c-2-back"
  if find_ui "$BOX_TITLE"; then say "$c: the native box stays after Back"; else say "$c: the native box closed by Back"; fi
  if find_ui '^No$'; then
    set -- $EMU_AT
    adb shell input tap "$1" "$2" < /dev/null > /dev/null 2>&1
    emu_sleep 2
    shot "$c-3-no"
    expect_not "$c-3-no" "$BOX_TITLE" "the native box closed by No"
  fi
  windows_check "$c" "$c-3-no" off
}

# startup_case <case>: "floating window at startup" (floating_startup) without the permission - floatingOpen() runs
# from homeform::deviceConnected, so a device must connect: the fake bike (the fake treadmill starts a workout).
# API 35, source 4: master - the permission screen; head - the box. The ANR of the first start in run 47917781711
# was the load of the emulator, not the fake bike (calm_down)
startup_case() {
  local c=$1
  overlay default
  calm_down
  if [ "${EMU_API:-0}" -lt 35 ]; then
    say "$c: API $EMU_API - no box below 35"
    return 0
  fi
  start_case "$c" applewatch_fakedevice=true fakedevice_treadmill=false skipLocationServicesDialog=true \
    floating_startup=true app_language=en ui_modern=true ui_theme_mode=light || return 1
  if [ "$side" = h ]; then
    wait_ui "$BOX_TITLE" 60 || { fail "$c: no box after the device connected"; shot "$c-0-no-box" now; return 1; }
    settle
    shot "$c-1-box"
    expect_not "$c-1-box" "$PERM_SCREEN" "no permission screen under the box"
    tap_ui "$BOX_CANCEL" "$FLOAT_BTN" 15 || { shot "$c-0-box-stays" now; return 1; }
  else
    wait_ui "$PERM_SCREEN" 60 || { fail "$c: no permission screen after the device connected"; shot "$c-0-no-perm" now; return 1; }
    settle
    shot "$c-1-perm-screen"
    back_to_app "$c" || return 1
  fi
  windows_check "$c" "$c-2-end" off
}

# ru_case <case>: the box in Russian, closed by Cancel
ru_case() {
  local c=$1
  overlay default
  calm_down
  start_case "$c" $CONF_COMMON app_language=ru ui_modern=true ui_theme_mode=light || return 1
  if [ "${EMU_API:-0}" -lt 35 ]; then
    say "$c: API $EMU_API - no box below 35"
    return 0
  fi
  tap_float "$c" true "$BOX_TITLE" || return 1
  settle
  shot "$c-1-box"
  expect "$c-1-box" '^Открыть$' "the Open button in Russian"
  tap_ui "$BOX_CANCEL" "$FLOAT_BTN" 15 || { shot "$c-0-box-stays" now; return 1; }
}

emu_init
[ "${EMU_API:-0}" -ge 30 ] || proves_nothing "API $EMU_API: this scenario is for API 30+ (no pm grant of READ_EXTERNAL_STORAGE / WRITE_EXTERNAL_STORAGE boxes of API 23-29)"
logcat_start

for side in b h; do
  if [ "$side" = b ]; then apk=apk-base/android-debug.apk; else apk=apk-head/android-debug.apk; fi
  side_on "$side" "$apk" || continue
  say "== $side: start"
  install_apk "$apk"
  if [ "$side" = h ]; then
    set_source "$apk" other
    perm_case ha true en other
  fi
  set_source "$apk" 4
  perm_case "${side}m" true en 4
  rec_stop
  startup_case "${side}s"
  if [ "$side" = h ]; then
    classic_case hc
    ru_case hr
  fi
  overlay default
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
done

logcat_stop
finish
