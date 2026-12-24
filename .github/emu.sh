#!/bin/bash
# Test only (T-1162): the bar about an FTMS machine QZ does not know (kind 4), about a connected one with no data
# (kind 5) and the offer to send the log once the chosen type works (kind 6). The emulator has no machine: the head
# carries the test hook (homeform constructor): t1162_fake_hint=<kind> in qz.conf, from 15 s after the start and
# every 15 s again, as the search would. Kind 4 goes through the signal of the bluetooth class, 5 and 6 straight
# into homeform::consoleTypeHintFound(). The search, the 60 s without data and the workout are not proved here:
# tst/ and a phone with a simulated machine do that.
#   head (apk-head): test/t1162 = feat/unknown-ftms-hint + the hook + CI trim
#   base (apk-base): test/t1162-base = the same master + the same CI trim (no such bar)
# emu-split: sides
# Cases <side><x>: m - modern, c - classic
#   m4 / c4 - kind 4: texts, buttons, no "?" under the bar; Rower (m) / Bike (c) opens its FTMS setting, the name
#             kept in ftms_hint_device
#   m5 / c5 - kind 5: Treadmill (m) / Elliptical (c)
#   m6 / c6 - kind 6: no type, no Help; Don't ask again (m) forgets the machine, Not now (c) keeps it
#   p  - modern: Help opens the support window and the bar is there after it; Not now: the search finds the machine
#        again, no bar, the "?" is back
#   d  - Don't ask again, QZ started again: no bar
#   e  - an existing install: no bar
#   z5 / y5 - kind 5 at 170 %, modern / classic: every control inside the screen
#   g  - modern, kind 4: the settings page open - no bar over it; back on the home page - the bar again
#   s  - kind 6, Send log with the mail apps the image has (a look, no verdict on the mail app)
#   b side: m4, c4 - master shows nothing for the same qz.conf
. .github/lib.sh
. .github/qz.sh

NAME=TITAN-1234
T4="^QZ found $NAME but doesn't know it\\. What is it\\?\$"
T5="^$NAME is connected but sends no data\\. If you are already exercising, what is it\\?\$"
T6="^$NAME works with QZ now\\. Send the debug log.*"
TIP='^Your choice opens the setting to turn on\. QZ changes nothing by itself\.$'
TIP6='^You see the email before it is sent\.$'
ANY_BAR="^(QZ found $NAME but|$NAME is connected but|$NAME works with QZ).*"
DONT="^Don't ask again$"
HELP_BUTTON='^Contact QZ support$'

REC=""
rec_start() {
  adb shell screenrecord --time-limit 180 --bit-rate 8000000 "/sdcard/$1.mp4" < /dev/null > /dev/null 2>&1 &
  REC=$!
  say "$1: screenrecord started"
  emu_sleep 1
}
rec_stop() {
  adb shell pkill -INT screenrecord < /dev/null > /dev/null 2>&1
  for _ in 1 2 3 4 5; do kill -0 "$REC" 2>/dev/null || break; emu_sleep 3; done
  kill "$REC" 2>/dev/null
  wait "$REC" 2>/dev/null
  REC=""
  emu_sleep 2
  mkdir -p dumps
  if adb pull "/sdcard/$1.mp4" "dumps/$1.mp4" < /dev/null >> "$STEPLOG" 2>&1; then
    say "$1: screenrecord in dumps/$1.mp4 ($(wc -c < "dumps/$1.mp4") bytes)"
  else
    near rec "$1: screenrecord not pulled"
  fi
}
# recorded <function> <case> [args]: the case under screenrecord, stopped and pulled on any exit
recorded() {
  local rc
  if ! case_on "$2" "$1"; then
    "$@"
    return $?
  fi
  rec_start "$2"
  "$@"
  rc=$?
  emu_sleep 3
  rec_stop "$2"
  return $rc
}

today() { adb shell date +%F < /dev/null | tr -d '\r'; }

# hinted <case> <look> <kind> [key=value ...]: QZ started with the hook, its log line seen
hinted() {
  local c=$1 look=$2 kind=$3 modern=false
  shift 3
  [ "$look" = m ] && modern=true
  # the bar of kinds 4 and 5 hides the ? button start_case waits for
  local HOME_READY_RX='^(Contact QZ support|Rower|Send log)$'
  start_case "$c" ui_modern=$modern ui_theme_mode=light app_language=en "bluetooth_lastdevice_name=OTHER" \
    "log_debug_first_setup=${FIRST_SETUP:-true}" "log_debug_first_setup_since=$(today)" \
    t1162_fake_hint="$kind" "t1162_fake_hint_name=$NAME" "$@" || return 1
  wait_log "T-1162 test: fake hint" 60 || return 1
}

bar_shown() {
  if ! wait_ui "$2" 30; then
    fail "check $1: the bar '$2' not shown ($EMU_WHY)"
    shot "$1-0-no-bar" now
    return 1
  fi
  shot "$1-1-bar"
  say "check $1-1-bar: the bar shown: OK"
}

# inside <shot> <rx> <what>: the control wholly on the screen: uiautomator clips bounds by the display, so touching
# an edge means cut (the controls sit inside the padding of the bar)
inside() {
  local at W H
  read -r W H <<< "$(frame_wh)"
  at=$(uifind "dumps/$1.xml" "$2" --any 2>/dev/null) || { fail "check $1: $3 not in the dump (or twice)"; return 1; }
  set -- $at "$1" "$3"
  if [ "$5" -gt 0 ] && [ "$6" -gt 0 ] && [ "$7" -lt "$W" ] && [ "$8" -lt "$H" ] && [ "$7" -gt "$5" ]; then
    say "check $9: ${10} inside the screen ($5 $6 $7 $8 of ${W}x$H): OK"
  else
    fail "check $9: ${10} at $5 $6 $7 $8, the screen ${W}x$H"
  fi
}

# type_bar <shot>: the controls of kinds 4 and 5
type_bar() {
  local b
  expect "$1" "$TIP" "what a choice does"
  for b in Bike Treadmill Rower Elliptical Help 'Not now'; do
    expect "$1" "^$b\$" "$b"
  done
  expect "$1" "$DONT" "Don't ask again"
  expect_not "$1" '^Send log$' "no Send log"
  expect_not "$1" "$HELP_BUTTON" "no ? button under the bar"
}

conf_has() {
  local i
  for i in 1 2 3 4 5 6; do
    if adb shell "run-as $PKG cat '$CONF'" < /dev/null | tr -d '\r' | grep -q -a -x -F -- "$2"; then
      say "check $1: qz.conf has '$2': OK"
      return 0
    fi
    emu_sleep 5
  done
  fail "check $1: qz.conf has no '$2'"
}

opens() {
  local c=$1
  tap_ui "$2" "$3" 30 || { fail "check $c: '$2' did not open '$3'"; return 1; }
  shot "$c-2-settings"
  expect "$c-2-settings" "$3" "the setting on the screen"
  expect_not "$c-2-settings" "$ANY_BAR" "the bar gone"
}

base_case() {
  local c=$1 modern=true
  [ "$c" = bc4 ] && modern=false
  start_case "$c" ui_modern=$modern ui_theme_mode=light app_language=en bluetooth_lastdevice_name=OTHER \
    log_debug_first_setup=true "log_debug_first_setup_since=$(today)" \
    t1162_fake_hint=4 "t1162_fake_hint_name=$NAME" || return 1
  emu_sleep 40
  shot "$c-1-home"
  expect_not "$c-1-home" "$ANY_BAR" "master: no bar"
  expect "$c-1-home" "$HELP_BUTTON" "master: the ? button"
}

# type_case <case> <look> <kind> <title> <button> <setting>
type_case() {
  local c=$1
  hinted "$c" "$2" "$3" || return 1
  bar_shown "$c" "$4" || return 1
  type_bar "$c-1-bar"
  opens "$c" "^$5\$" "^$6.*"
  conf_has "$c-2" "ftms_hint_device=$NAME"
}

works_case() {
  local c=$1 look=$2
  hinted "$c" "$look" 6 "ftms_hint_device=$NAME" || return 1
  bar_shown "$c" "$T6" || return 1
  expect "$c-1-bar" "$TIP6" "the email is seen first"
  expect "$c-1-bar" '^Send log$' "Send log"
  expect_not "$c-1-bar" '^(Bike|Rower|Treadmill|Elliptical|Help)$' "no type and no Help"
  if [ "$look" = m ]; then
    tap_ui "$DONT" "$HOME_RX" 20 --first || { fail "check $c: Don't ask again"; return 1; }
    wait_gone "$ANY_BAR" 10 || fail "check $c: the bar stays after Don't ask again"
    conf_has "$c-2" "ftms_hint_device="
  else
    tap_ui '^Not now$' "$HOME_RX" 20 --first || { fail "check $c: Not now"; return 1; }
    wait_gone "$ANY_BAR" 10 || fail "check $c: the bar stays after Not now"
    conf_has "$c-2" "ftms_hint_device=$NAME"
  fi
}

help_case() {
  local c=$1
  hinted "$c" m 4 || return 1
  bar_shown "$c" "$T4" || return 1
  tap_ui '^Help$' '^Close support request$' 30 || { fail "check $c: Help"; return 1; }
  shot "$c-2-help"
  expect "$c-2-help" '^Close support request$' "the support window"
  tap_ui '^Close support request$' '^Rower$' 30 || { fail "check $c: the bar after the support window"; return 1; }
  shot "$c-3-back"
  expect_not "$c-3-back" '^Close support request$' "the support window closed"
  expect "$c-3-back" "$T4" "the bar is there after the support window"
  tap_ui '^Not now$' "$HOME_RX" 20 --first || { fail "check $c: Not now"; return 1; }
  wait_gone "$ANY_BAR" 10 || fail "check $c: the bar stays after Not now"
  # the hook finds the machine again every 15 s
  emu_sleep 35
  shot "$c-4-closed"
  expect_not "$c-4-closed" "$ANY_BAR" "found again after Not now: no bar"
  expect "$c-4-closed" "$HELP_BUTTON" "the ? button is back"
  say "$c: fake hints in the log: $(adb logcat -d --pid="$(app_pid)" < /dev/null 2>/dev/null | grep -c 'T-1162 test: fake hint')"
}

dismiss_case() {
  local c=$1
  hinted "$c" m 4 || return 1
  bar_shown "$c" "$T4" || return 1
  tap_ui "$DONT" "$HOME_RX" 20 --first || { fail "check $c: Don't ask again"; return 1; }
  wait_gone "$ANY_BAR" 10 || fail "check $c: the bar stays after Don't ask again"
  conf_has "$c-2" "console_type_hint_dismissed=$NAME"
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
  emu_sleep 2
  adb shell am start -W -n "$PKG/$PKG.CustomQtActivity" < /dev/null > /dev/null 2>&1
  wait_home || { fail "$c: home page not shown after the restart"; return 1; }
  wait_log "dismissed before true" 120 || return 1
  emu_sleep 5
  shot "$c-3-again"
  expect_not "$c-3-again" "$ANY_BAR" "no bar after Don't ask again and a restart"
}

home_only_case() {
  local c=$1
  hinted "$c" m 4 || return 1
  bar_shown "$c" "$T4" || return 1
  settings_open || { fail "check $c: Settings"; return 1; }
  shot "$c-2-settings"
  expect_not "$c-2-settings" "$ANY_BAR" "no bar on the settings page"
  back_to "$T4" || return 1
  shot "$c-3-home"
  expect "$c-3-home" "$T4" "the bar on the home page again"
}

existing_case() {
  local c=$1
  FIRST_SETUP=false hinted "$c" m 4 || return 1
  wait_log "first setup false" 30 || return 1
  emu_sleep 5
  shot "$c-1-home"
  expect_not "$c-1-home" "$ANY_BAR" "an existing install: no bar"
}

zoom_case() {
  local c=$1 look=$2 b
  case_on "$c" zoom_case || { say "== $c: skipped (zoom_case; cases: $EMU_CASES)"; return 1; }
  adb shell settings put system font_scale 1.7 < /dev/null > /dev/null 2>&1
  if hinted "$c" "$look" 5 ui_text_scale_system=false ui_text_scale=170 && bar_shown "$c" "$T5"; then
    inside "$c-1-bar" "$T5" "the title"
    inside "$c-1-bar" "$TIP" "the tip"
    for b in Bike Treadmill Rower Elliptical Help 'Not now'; do
      inside "$c-1-bar" "^$b\$" "$b"
    done
    inside "$c-1-bar" "$DONT" "Don't ask again"
  fi
  adb shell settings put system font_scale 1.0 < /dev/null > /dev/null 2>&1
}

send_case() {
  local c=$1
  hinted "$c" m 6 "ftms_hint_device=$NAME" || return 1
  bar_shown "$c" "$T6" || return 1
  set -- "$c" $(uifind "dumps/$c-1-bar.xml" '^Send log$')
  adb shell input tap "$2" "$3" < /dev/null > /dev/null 2>&1
  say "$c: Send log touched at $2 $3"
  emu_sleep 8
  say "$c: $(adb shell dumpsys window < /dev/null 2>&1 | tr -d '\r' | grep -m1 mCurrentFocus | sed 's/^ *//')"
  frame ".$c-sent"
  shot "$c-2-sent" now
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
}

emu_init
logcat_start
SDK=$(adb shell getprop ro.build.version.sdk < /dev/null | tr -d '\r')
say "API $SDK"

for side in b h; do
  if [ "$side" = b ]; then apk=apk-base/android-debug.apk; else apk=apk-head/android-debug.apk; fi
  side_on "$side" "$apk" || continue
  say "== $side: start"
  install_apk "$apk"
  if [ "$side" = b ]; then
    recorded base_case bm4
    recorded base_case bc4
    adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
    continue
  fi
  recorded type_case hm4 m 4 "$T4" Rower 'FTMS Rower'
  recorded type_case hc4 c 4 "$T4" Bike 'FTMS Bike'
  type_case hm5 m 5 "$T5" Treadmill 'FTMS Treadmill'
  type_case hc5 c 5 "$T5" Elliptical 'FTMS Elliptical'
  works_case hm6 m
  works_case hc6 c
  help_case hp
  dismiss_case hd
  existing_case he
  home_only_case hg
  zoom_case hz5 m
  zoom_case hy5 c
  send_case hs
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
done

logcat_stop
finish
