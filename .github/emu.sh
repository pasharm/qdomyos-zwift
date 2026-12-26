#!/bin/bash
# Test only (T-1246): does the floating window open on Android 7.1 (API 25), or does QZ crash there.
# Below API 26 the window is a TYPE_TOAST one; Android 7.1.1 refuses it to an app with targetSdk over 25
# (WindowManagerService.doesAddToastWindowRequireToken, android-7.1.1_r1). API 24 and 26 are the controls.
# emu-split: sides
# Cases, on each side:
#   o1 horizontal window, classic look, opened by floating_startup when the fake treadmill connects: the window is on
#      the screen and QZ lives, or a FATAL EXCEPTION of QZ. The side b (before the change) is red on API 25 too when it
#      crashes: finish looks for a crash in the whole log. The result is the line "outcome:"
#   o2 vertical window, modern look: the same
# On the side h, when o1 opened the window: h6, h7 - the whole pass of T-1212 (minimize, drag, touch under, expand, close)
. .github/lib.sh
. .github/qz.sh

CONF_D="app_language=en bluetooth_lastdevice_name=T1246 fakedevice_treadmill=true ui_zoom=100 log_debug=true floating_startup=true heart_rate_belt_name=Disabled"
H="floatingwindow_type=1 floating_width_v2=370 floating_height_v2=210"
V="floatingwindow_type=0 floating_width_v2=250 floating_height_v2=300"
DEN=420
OPENED=""

dp() { echo $(($1 * DEN / 160)); }
# overlays: "window|bubble|target W H X Y alpha= touch= shown=" of QZ (t1246-overlays.py)
overlays() { adb shell dumpsys window windows < /dev/null | tr -d '\r' | "$EMU_PY" .github/t1246-overlays.py "$DEN"; }
get() { overlays | grep "^$1 " | head -n 1; }
all() { overlays | tr '\n' ';'; }
snap() { adb exec-out screencap -p < /dev/null > "$1.png"; }
# swipes below move or drop the bubble: overlays are compared after each one (emu-check: ok own frames)
touch_at() { adb shell input tap "$1" "$2" < /dev/null; emu_sleep 2; }  # emu-check: ok the overlay frames are compared
focus() { adb shell dumpsys window < /dev/null | tr -d '\r' | grep -m1 mCurrentFocus | sed 's/.* //'; }
ok() { say "check $1: $2: OK"; }
# window_at <x> <y>: the saved place of the window; the bubble has none of its own
window_at() {
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
  printf '%s\n' "<?xml version='1.0' encoding='utf-8' standalone='yes' ?>" '<map>' \
    "    <int name=\"floatWindowLayoutUpdateParamX\" value=\"$1\" />" \
    "    <int name=\"floatWindowLayoutUpdateParamY\" value=\"$2\" />" '</map>' > t1246-prefs.xml
  adb push t1246-prefs.xml /data/local/tmp/t1246-prefs.xml < /dev/null > /dev/null 2>&1
  adb shell "run-as $PKG mkdir -p shared_prefs" < /dev/null > /dev/null 2>&1
  adb shell "run-as $PKG cp /data/local/tmp/t1246-prefs.xml shared_prefs/FloatingWindowGFG.xml" < /dev/null > /dev/null 2>&1
  adb shell "run-as $PKG cat shared_prefs/FloatingWindowGFG.xml" < /dev/null 2>&1 | grep -q "value=\"$2\"" ||
    { fail "window_at: FloatingWindowGFG.xml not written"; return 1; }
}
# closed_lines: how many times the log says that the window was closed from its bubble
closed_lines() { grep -a -c 'Floating window closed from its bubble' full_logcat.txt; }
# row_under <x1> <y1> <x2> <y2>: the middle of a row of Settings there
row_under() {
  adb shell rm -f /data/local/tmp/t1246.xml < /dev/null   # not the tree of the last case
  adb shell uiautomator dump /data/local/tmp/t1246.xml < /dev/null > /dev/null 2>&1
  adb exec-out cat /data/local/tmp/t1246.xml < /dev/null > t1246-settings.xml
  "$EMU_PY" - t1246-settings.xml "$@" <<'PY'
import sys
import xml.etree.ElementTree as E
x1, y1, x2, y2 = map(int, sys.argv[2:])
for n in E.parse(sys.argv[1]).iter('node'):
    if n.get('clickable') != 'true' or 'settings' not in (n.get('package') or ''):
        continue
    a, b, c, d = map(int, n.get('bounds')[1:-1].replace('][', ',').split(','))
    t, u = max(b, y1), min(d, y2)   # the part of the row under the window
    x, y = (max(a, x1) + min(c, x2)) // 2, (t + u) // 2
    if max(a, x1) < min(c, x2) and u - t >= 40 and d - b < 500:
        print(x, y)
        break
PY
}
# minimize <case>: a touch on the edge of the window (2dp around the page, so no panel of the page opens) shows the
# drag margins and the button for 5 s, a touch on the button minimizes
minimize() {
  local w h x y i
  for i in 1 2 3; do
    [ -n "$(get bubble)" ] && break   # it came after the look of the last try
    read -r _ w h x y _ <<< "$(get window)"
    [ -n "${w:-}" ] || { fail "$1: no window to minimize"; return 1; }
    adb shell "input tap $((x + w / 2)) $((y + 3)); sleep 1; input tap $((x + $(dp 20))) $((y + $(dp 20)))" < /dev/null
    emu_sleep 2
    [ -n "$(get bubble)" ] && break
    emu_sleep 6
  done
  if [ -n "$(get bubble)" ]; then
    [ "$i" = 1 ] || near minimize "$1: at try $i"
    return 0
  fi
  fail "$1: no bubble after a touch on the button: $(all)"
  snap "$1-no-bubble"
  return 1
}
expand() {
  local w h x y
  read -r _ w h x y _ <<< "$(get bubble)"
  [ -n "${w:-}" ] || { fail "$1: no bubble to touch: $(all)"; return 1; }
  touch_at $((x + w / 2)) $((y + h / 2))
  case "$(get window)" in *"alpha=1.0 touch=yes"*) [ -z "$(get bubble)" ] && return 0 ;; esac
  fail "$1: a touch on the bubble did not open the window: $(all)"
  return 1
}

# crashes: FATAL EXCEPTIONs of QZ in the crash buffer since the case has cleared it
crashes() { adb logcat -d -b crash < /dev/null 2> /dev/null | tr -d '\r' | grep -a -c "Process: $PKG,"; }

# open_case <side> <case> <key=value ...>: not start_case - that one waits for the home page, which a crash never shows
open_case() {
  local side=$1 c=$2 i n got=nothing
  case_on "$c" open_case || return 0
  window_at 40 700 || return 1
  # shellcheck disable=SC2086
  put_conf $CONF_D "${@:3}"
  adb logcat -b crash -c < /dev/null
  say "== $c: start"
  adb shell am start -n "$PKG/.CustomQtActivity" < /dev/null >> "$STEPLOG" 2>&1
  for i in $(seq 1 45); do
    n=$(crashes)
    [ "${n:-0}" -gt 0 ] && { got=crash; break; }
    [ -n "$(get window)" ] && { got=window; break; }
    emu_sleep 2
  done
  # a window that opened may still take QZ down: a look again after a while
  emu_sleep 10
  n=$(crashes)
  [ "${n:-0}" -gt 0 ] && got=crash
  [ "$got" = window ] && [ -z "$(get window)" ] && got="window gone"
  mkdir -p dumps
  adb shell dumpsys window windows < /dev/null > "dumps/$c-windows.txt"
  adb logcat -d -b crash < /dev/null > "dumps/$c-crash.txt" 2>&1
  # only the refusal of the window is the defect of this task
  [ "$got" = crash ] && ! grep -a -q BadTokenException "dumps/$c-crash.txt" && got="other crash"
  snap "$c"
  say "   $c: API ${EMU_API:-?}, outcome: $got, crashes ${n:-0}, pid '$(adb shell pidof "$PKG" < /dev/null | tr -d '\r')', overlays: $(all)"
  grep -a -m 4 -E 'FATAL EXCEPTION|Process: |RuntimeException|BadToken' "dumps/$c-crash.txt" >> "$STEPLOG"
  grep -a 'toast window' full_logcat.txt | tail -n 2 >> "$STEPLOG"
  [ "$got" = nothing ] && say "   $c: $(adb shell appops get "$PKG" SYSTEM_ALERT_WINDOW < /dev/null | tr -d '\r'), on top $(focus)"
  # emu-check: ok the outcome is one of five words, all but "window" and the crash of the side b are failures
  case "$got" in
    window) ok "$c" "the window is open: $(get window)"; [ "$side" = h ] && OPENED="$OPENED $c" ;;
    crash) if [ "$side" = b ]; then say "   $c: before the change QZ crashed"; else fail "check $c: QZ crashed when the window opened"; fi ;;
    *) fail "check $c: no window, and not the refusal of it: $got" ;;
  esac
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
}

# old_case <case> <key=value ...>: Android older than 11
old_case() {
  local c=$1 i rest after w h x y wx wy ww wh sw sh tx ty f0 f1 t closed
  window_at 40 700 || return 1
  # shellcheck disable=SC2086
  start_case "$c" $CONF_D "${@:2}" || return 1
  for i in 1 2 3 4 5 6 7 8 9 10 11 12; do [ -n "$(get window)" ] && break; emu_sleep 2; done
  adb shell am force-stop com.android.settings < /dev/null
  adb shell am start -a android.settings.SETTINGS < /dev/null > /dev/null 2>&1
  emu_sleep 6
  rest=$(get window)
  say "   $c: at rest $(all)"
  snap "$c-1-rest"
  mkdir -p dumps; adb shell dumpsys window windows < /dev/null > "dumps/$c-windows.txt"
  [ -n "$rest" ] || { fail "$c: no floating window"; return 1; }
  case "$rest" in *"shown=yes"*) ;; *) fail "$c: the window is hidden: $rest"; return 1 ;; esac
  read -r _ ww wh wx wy _ <<< "$rest"
  minimize "$c" || return 1
  snap "$c-2-bubble"
  case "$(get window)" in *"alpha=0.0 touch=no"*) ok "$c" "minimized: $(all)" ;;
    *) fail "check $c: the minimized window: $(all)" ;; esac
  # to the left edge, low; the place of the "x" is looked up during the drag
  read -r sw sh <<< "$(frame_wh)"
  read -r _ w h x y _ <<< "$(get bubble)"
  adb shell input swipe $((x + w / 2)) $((y + h / 2)) $((w / 2)) $((sh / 2 + 200)) 4000 < /dev/null &  # emu-check: ok the overlay frames are compared
  sleep 1; t=""
  for i in 1 2 3 4 5 6 7 8; do t=$(get target); [ -n "$t" ] && break; sleep 0.4; done
  wait $!
  emu_sleep 2
  read -r _ w h x y _ <<< "$(get bubble)"
  if [ -n "${x:-}" ] && [ "$x" -ge 0 ] && [ "$x" -le "$(dp 8)" ] && [ "$y" -ge 0 ] && [ $((y + h)) -le "$sh" ]; then
    ok "$c" "dragged to the left edge: $(get bubble), the x during the drag: $t"
  else fail "check $c: dragged to the left: $(all)"; fi
  # a touch under the transparent window, right of the bubble
  read -r tx ty <<< "$(row_under $((wx + ww / 3)) "$wy" $((wx + ww)) $((wy + wh)))"
  if [ -n "${ty:-}" ]; then
    f0=$(focus); touch_at "$tx" "$ty"; emu_sleep 2; f1=$(focus); snap "$c-3-under"
    if [ "$f0" != "$f1" ]; then ok "$c" "the touch at $tx,$ty reached Settings: $f0 -> $f1"
    else fail "check $c: the touch at $tx,$ty did not reach Settings: $f0"; fi
  else fail "$c: no row of Settings under the window"; fi
  expand "$c" || return 1
  emu_sleep 7
  after=$(get window); snap "$c-4-expanded"
  if [ "$after" = "$rest" ]; then ok "$c" "expanded: $after"; else fail "check $c: expanded $after, before $rest"; fi
  minimize "$c" || return 1
  read -r _ w h x y _ <<< "$(get bubble)"
  read -r _ tx ty wx wy _ <<< "$t"
  [ -n "${wy:-}" ] || { fail "$c: the x was not seen during the drag"; return 1; }
  closed=$(closed_lines)
  adb shell input swipe $((x + w / 2)) $((y + h / 2)) $((wx + tx / 2)) $((wy + ty / 2)) 3000 < /dev/null &  # emu-check: ok the drop on the x is checked by the overlays
  sleep 2.2; snap "$c-5-target"; wait $!
  emu_sleep 4
  if [ -z "$(all)" ] && [ "$(closed_lines)" -gt "$closed" ] &&
    [ -n "$(adb shell pidof "$PKG" < /dev/null | tr -d '\r')" ]; then ok "$c" "dropped on the x: closed, no overlay is left, QZ runs"
  else fail "check $c: dropped on the x: $(all)"; snap "$c-5-left"; fi
}

emu_init
DEN=$(adb shell wm density < /dev/null | tr -d '\r' | tail -n 1 | grep -o '[0-9]*$')
case "$DEN" in ''|*[!0-9]*) proves_nothing "no density: '$DEN'" ;; esac
adb shell svc power stayon true < /dev/null
# Settings hides the windows of other apps over itself unless this is 1 (T-1212, lesson 3)
adb shell settings put secure secure_overlay_settings 1 < /dev/null
[ "$(adb shell settings get secure secure_overlay_settings < /dev/null | tr -d "[:space:]")" = 1 ] ||
  proves_nothing "secure_overlay_settings not written"
logcat_start
say "== Android $(adb shell getprop ro.build.version.release < /dev/null | tr -d '\r'), $(adb shell getprop ro.build.fingerprint < /dev/null | tr -d '\r')"
for side in b h; do
  apk=apk-head/android-debug.apk
  [ "$side" = b ] && apk=apk-base/android-debug.apk
  side_on "$side" "$apk" || continue
  say "== $side: start"
  install_apk "$apk"
  adb shell appops set "$PKG" SYSTEM_ALERT_WINDOW allow < /dev/null > /dev/null 2>&1
  # shellcheck disable=SC2086
  {
    open_case "$side" "${side}o1" $H ui_modern=false
    open_case "$side" "${side}o2" $V ui_modern=true
  }
  if [ "$side" = h ] && [ -n "$OPENED" ] && [ "${EMU_API:-0}" -lt 30 ]; then
    # shellcheck disable=SC2086
    {
      old_case "${side}6" $H ui_modern=false
      old_case "${side}7" $V ui_modern=true
    }
  fi
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
done
finish
