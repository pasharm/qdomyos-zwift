#!/bin/bash
# Test only (T-826): the lists of metrics of the settings page show translated names, the setting keeps the English
# name (bluetoothdevice::metricValueForSetting() and the iOS Live Activity compare it).
#   head (apk-head): test/t826 = feat/metric-labels-translated (master + the change) + CI trim
#   base (apk-base): test/t826-base = the same master + the same trim
# emu-split: sides
# German UI (app_language=de, a started language with search_lang de of qz.sh), no device (a last device name keeps the
# first-run wizard closed). Saved before the start, English as every old install has them:
# android_live_update_chip_metric=Speed, ios_live_activity_compact_leading_metric=Cadence (the iOS rows show on
# Android too - no platform condition in settings.qml).
# Cases <side><x>:
#   m: modern look, General UI Options - the boxes show the saved names (head: Geschwindigkeit, Trittfrequenz; base:
#      Speed, Cadence), the open list shows translated items (head: Neigung; base: Inclination), the choice of the
#      second item and OK save the English 'Inclination' in qz.conf
#   c: the same in the classic look
#   s: the settings search "Live Update" - the card shows the saved value (head: Geschwindigkeit; base: Speed)
. .github/lib.sh
. .github/qz.sh

search_lang de
CONF_D="app_language=de bluetooth_lastdevice_name=T826-NONE android_live_update_chip_metric=Speed ios_live_activity_compact_leading_metric=Cadence"
LU='Android Live Update-Metrik:'
SEC='^Allgemeine UI-Optionen$'

# names <side>: the shown names of the side - N_SPEED, N_CAD, N_INC
names() {
  if [ "$1" = b ]; then
    N_SPEED=Speed; N_CAD=Cadence; N_INC=Inclination
  else
    N_SPEED=Geschwindigkeit; N_CAD=Trittfrequenz; N_INC=Neigung
  fi
}

# conf_is <case> <key> <value>: the value stored in qz.conf
conf_is() {
  local got
  got=$(adb shell "run-as $PKG cat '$CONF'" < /dev/null 2>/dev/null | tr -d '\r' | grep -a "^$2=" | head -n 1 | cut -d= -f2-)
  if [ "$got" = "$3" ]; then
    say "check $1: qz.conf $2=$got: OK"
  else
    fail "check $1: qz.conf $2='$got', expected '$3'"
  fi
}

# rec_start <case> / rec_stop <case>: screenrecord of the case into rec/<case>.mp4 for the before/after video of
# the PR (Visual validation; as t824 - one file per case, screenrecord stops by itself at 180 s)
rec_start() {
  mkdir -p rec
  # a recorder left by an early return of the previous case
  adb shell pkill -INT screenrecord < /dev/null > /dev/null 2>&1
  adb shell rm -f "/sdcard/$1.mp4" < /dev/null > /dev/null 2>&1
  adb shell screenrecord --time-limit 175 "/sdcard/$1.mp4" < /dev/null > /dev/null 2>&1 &
  REC_PID=$!
  emu_sleep 1
}
rec_stop() {
  adb shell pkill -INT screenrecord < /dev/null > /dev/null 2>&1
  wait "$REC_PID" 2>/dev/null
  emu_sleep 2
  adb pull "/sdcard/$1.mp4" "rec/$1.mp4" < /dev/null > /dev/null 2>&1 \
    && say "rec $1: $(wc -c < "rec/$1.mp4") bytes" || near rec "$1: no recording"
}

# page_case <case> <ui_modern>
page_case() {
  local c=$1 side=${1%?} at y
  names "$side"
  # shellcheck disable=SC2086
  start_case "$c" $CONF_D "ui_modern=$2" || return 1
  settings_open || { shot "$c-0-no-settings" now; fail "$c: settings not opened"; return 1; }
  settle
  rec_start "$c"
  scroll_to "$SEC" 30 --first --exact || { shot "$c-0-no-section" now; rec_stop "$c"; return 1; }
  # landing: the first row of the section (the Live Update row is ~1600 dp below its title - beyond the swipes of
  # --land-below), then scroll_to goes down to it (as t647)
  tap_ui "$SEC" '^Moderne Oberfläche$' --first --land-below || { shot "$c-0-not-opened" now; return 1; }
  scroll_to "^$LU .*\$" 30 --first --exact || { shot "$c-0-no-box" now; return 1; }
  # not under the pinned title of the open section (T-561)
  read -r -a at <<< "$EMU_AT"
  if [ "${at[1]:-0}" -lt 500 ]; then
    EMU_SWIPE_X=250 swipe_page down short
    scroll_to "^$LU .*\$" 5 --first --exact || return 1
  fi
  settle
  shot "$c-1-saved"
  expect "$c-1-saved" "^$LU $N_SPEED\$" "Live Update: the saved 'Speed' shown as '$N_SPEED'"
  # the iOS row is two rows above - in the tree, maybe above the screen
  expect "$c-1-saved" "^$N_CAD\$" "iOS Live Activity left: the saved 'Cadence' named '$N_CAD' in the tree" --any
  [ "$side" = h ] && expect_not "$c-1-saved" "^$LU Speed\$" "no English name in the Live Update box"
  # the list open: its items
  tap_ui "^$LU $N_SPEED\$" "^$N_INC\$" --first || { shot "$c-2-no-list" now; return 1; }
  settle
  shot "$c-2-list"
  expect "$c-2-list" "^$N_INC\$" "the list item 'Inclination' shown as '$N_INC'"
  [ "$side" = h ] && expect_not "$c-2-list" '^Inclination$' "no English item in the list"
  # the choice: the box shows it, OK saves the English name
  tap_ui "^$N_INC\$" "^$LU $N_INC\$" --first || { shot "$c-3-no-choice" now; return 1; }
  settle
  find_ui "^$LU $N_INC\$" --first || { fail "$c: the box after the choice: $EMU_WHY"; return 1; }
  if [ "$2" = true ]; then
    # modern look: the OK after a list is hidden and saves on the choice (UiButton applyOnSelect, Qt.callLater
    # after the list's own onActivated - run 47566646506: no OK in hm-3/bm-3)
    say "$c: modern look - the choice saves itself, no OK"
  else
    read -r -a at <<< "$EMU_AT"
    # the OK of the row: the topmost OK below the top of the box less a row (the OK of the row above is higher)
    y=$(( ${at[5]:-0} - 60 ))
    find_ui '^OK$' --below "$y" --first || { fail "$c: no OK of the row: $EMU_WHY"; shot "$c-3-no-ok" now; return 1; }
    set -- $EMU_AT
    say "$c: tap OK at $1 $2"
    adb shell input tap "$1" "$2" < /dev/null > /dev/null 2>&1
  fi
  emu_sleep 6
  shot "$c-3-saved"
  rec_stop "$c"
  conf_is "$c-3" android_live_update_chip_metric Inclination
  expect "$c-3-saved" "^$LU $N_INC\$" "the box after OK shows '$N_INC'"
}

# search_case <case>: the card of the settings search
search_case() {
  local c=$1 side=${1%?} rc
  names "$side"
  # shellcheck disable=SC2086
  start_case "$c" $CONF_D ui_modern=true || return 1
  settings_search "$c" "Live Update" '^Android Live Update.*'
  rc=$?
  [ "$rc" = 0 ] || { [ "$rc" = 1 ] && [ "${EMU_API:-35}" = 30 ] && return 0; fail "check $c-1: the search found nothing (rc $rc)"; return 1; }
  expect "$c-1-results" ".*$N_SPEED.*" "the card shows the saved 'Speed' as '$N_SPEED'"
  [ "$side" = h ] && expect_not "$c-1-results" '.*Speed.*' "no English value on the card"
  return 0
}

emu_init
logcat_start
for side in b h; do
  if [ "$side" = b ]; then apk=apk-base/android-debug.apk; else apk=apk-head/android-debug.apk; fi
  side_on "$side" "$apk" || continue
  say "== $side: start"
  install_apk "$apk"
  page_case "${side}m" true
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
  page_case "${side}c" false
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
  search_case "${side}s"
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
done
logcat_stop
finish
