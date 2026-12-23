#!/bin/bash
# Test only (T-1024): two new rows of General UI Options, "iOS Live Activity Left/Right Metric (treadmill)" - the
# metrics of the compact Dynamic Island on a treadmill. The rows show on Android too (no platform condition in
# settings.qml), so the page is checked here; what the island shows - the iOS simulator, .github/ios_t1024.py.
#   head (apk-head): test/t1024-head = t1024-ios-treadmill-metrics (master + the change) + CI trim
#   base (apk-base): test/t1024-base = the same master + the same trim
# emu-split: sides
# Saved before the start: the pair of all machines (Speed, Cadence), as a user who changed it - the new pair must
# keep its own defaults, not take these (the decision of the task).
# Cases <side><x>:
#   m: modern look, c: classic look -
#      b: the two old rows, no "(treadmill)" iOS row between them and the Android ones
#      h: the new rows with the defaults Heart Rate / Odometer; the right one -> Calories, the left one -> Watt
#         saved in qz.conf in English; the old pair unchanged; QZ started again with that qz.conf shows the saved
#   l: modern look at 170 % text - the new rows and the hint on the frame (b: the old rows)
#   s: the settings search "Live Activity" - h: the cards of the new settings, b: none (API 35 only)
. .github/lib.sh
. .github/qz.sh

CONF_L="app_language=en bluetooth_lastdevice_name=T1024-NONE ios_live_activity_compact_leading_metric=Speed ios_live_activity_compact_trailing_metric=Cadence"
KL=ios_live_activity_compact_leading_metric
KT=ios_live_activity_compact_trailing_metric
LT='iOS Live Activity Left Metric \(treadmill\):'
RT='iOS Live Activity Right Metric \(treadmill\):'
# the hint under the new rows: scrolled to, it has both rows right above it on the frame
HINT='^iOS only: on a treadmill, .*'
# the first row after the iOS ones on both sides
AND='^Android Live Update Metric: .*$'
SEC='^General UI Options(, [^,]+)?$'

# conf_get <key>: the value stored in qz.conf
conf_get() {
  adb shell "run-as $PKG cat '$CONF'" < /dev/null 2>/dev/null | tr -d '\r' | grep -a "^$1=" | head -n 1 | cut -d= -f2-
}

# conf_is <case-step> <key> <value>
conf_is() {
  local got
  got=$(conf_get "$2")
  if [ "$got" = "$3" ]; then
    say "check $1: qz.conf $2=$got: OK"
  else
    fail "check $1: qz.conf $2='$got', expected '$3'"
  fi
}

# rec_start <case> / rec_stop <case>: screenrecord into rec/<case>.mp4 for the before/after video of the PR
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

# open_section <case>: the settings page, General UI Options open
open_section() {
  local c=$1
  settings_open || { shot "$c-0-no-settings" now; fail "$c: settings not opened"; return 1; }
  settle
  scroll_to "$SEC" 30 --first --exact || { shot "$c-0-no-section" now; return 1; }
  # landing: the first row of the section, near its title (as t826)
  tap_ui "$SEC" '^Modern interface$' --first --land-below || { shot "$c-0-not-opened" now; return 1; }
}

# to_row <case> <regex>: the row on the screen, not under the pinned title of the open section (T-561)
to_row() {
  local at
  scroll_to "$2" 40 --first --exact || { shot "$1-0-no-row" now; return 1; }
  read -r -a at <<< "$EMU_AT"
  if [ "${at[1]:-0}" -lt 500 ]; then
    EMU_SWIPE_X=250 swipe_page down short
    scroll_to "$2" 5 --first --exact || return 1
  fi
  settle
}

# pick <case> <step> <modern true|false> <label regex> <old> <new> <key>: the list of the row opened, the item
# chosen, saved (modern: the choice saves itself, the OK is hidden - T-826 run 47566646506; classic: the OK), in qz.conf
pick() {
  local c=$1 n=$2 modern=$3 lab=$4 old=$5 new=$6 key=$7 at y
  bring_in "^$lab $old\$" 15 --first || { fail "$c-$n: no row '$lab $old': $EMU_WHY"; shot "$c-$n-no-row" now; return 1; }
  tap_ui "^$lab $old\$" "^$new\$" --first || { shot "$c-$n-no-list" now; return 1; }
  settle
  shot "$c-$n-list"
  expect "$c-$n-list" "^$new\$" "the list is open, the item '$new'"
  tap_ui "^$new\$" "^$lab $new\$" --first || { shot "$c-$n-no-choice" now; return 1; }
  if [ "$modern" = true ]; then
    say "$c-$n: modern look - the choice saves itself, no OK"
  else
    settle
    find_ui "^$lab $new\$" --first || { fail "$c-$n: the box after the choice: $EMU_WHY"; return 1; }
    read -r -a at <<< "$EMU_AT"
    # the OK of the row: the topmost OK below the top of the box less a row (the OK of the row above is higher)
    y=$(( ${at[5]:-0} - 60 ))
    find_ui '^OK$' --below "$y" --first || { fail "$c-$n: no OK of the row: $EMU_WHY"; shot "$c-$n-no-ok" now; return 1; }
    set -- $EMU_AT
    say "$c-$n: tap OK at $1 $2"
    adb shell input tap "$1" "$2" < /dev/null > /dev/null 2>&1
  fi
  # the toast "Setting saved!" on the frame, for the eye
  shot "$c-$n-toast" now
  emu_sleep 6
  shot "$c-$n-saved"
  expect "$c-$n-saved" "^$lab $new\$" "the box shows '$new'"
  conf_is "$c-$n" "$key" "$new"
}

# page_case <case> <ui_modern>
page_case() {
  local c=$1 side=${1%?}
  # shellcheck disable=SC2086
  start_case "$c" $CONF_L "ui_modern=$2" || return 1
  open_section "$c" || return 1
  if [ "$side" = b ]; then
    to_row "$c" "$AND" || return 1
    shot "$c-1-rows"
    # the rows of the page moved up and down for the video, the check is on the frame above
    rec_start "$c"
    swipe_page down short
    emu_sleep 2
    swipe_page up short
    emu_sleep 2
    rec_stop "$c"
    expect "$c-1-rows" "$AND" "the Android row after the iOS ones"
    expect "$c-1-rows" '^iOS Live Activity Right Metric:$' "the old right row on the frame - the place of the new rows is seen"
    expect_not "$c-1-rows" "^($LT|$RT).*" "master: no treadmill rows of the Live Activity"
    return 0
  fi
  to_row "$c" "$HINT" || return 1
  shot "$c-1-rows"
  expect "$c-1-rows" "^$LT Heart Rate\$" "left on a treadmill: its own default, not the saved Speed" --any
  expect "$c-1-rows" "^$RT Odometer\$" "right on a treadmill: its own default, not the saved Cadence"
  expect "$c-1-rows" "$HINT" "the hint under the rows"
  # a recording for each choice, from the rows on: more does not fit into the 175 s of screenrecord
  rec_start "$c-right"
  pick "$c" 2 "$2" "$RT" Odometer Calories "${KT}_treadmill" || { rec_stop "$c-right"; return 1; }
  rec_stop "$c-right"
  rec_start "$c-left"
  pick "$c" 3 "$2" "$LT" 'Heart Rate' Watt "${KL}_treadmill" || { rec_stop "$c-left"; return 1; }
  rec_stop "$c-left"
  conf_is "$c-3" "$KL" Speed
  conf_is "$c-3" "$KT" Cadence
  # started again with the qz.conf the app wrote: the saved values, not the defaults
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
  emu_sleep 2
  adb shell am start -W -n "$PKG/$PKG.CustomQtActivity" < /dev/null > /dev/null 2>&1
  wait_home || { fail "$c-4: no home page after the restart"; shot "$c-4-no-home" now; return 1; }
  still || home_again "$c-4" || return 1
  open_section "$c-4" || return 1
  to_row "$c-4" "^$RT .*\$" || return 1
  shot "$c-4-again"
  expect "$c-4-again" "^$LT Watt\$" "left after the restart: the saved Watt" --any
  expect "$c-4-again" "^$RT Calories\$" "right after the restart: the saved Calories"
}

# large_case <case>: the rows at 170 %
large_case() {
  local c=$1 side=${1%?} rx
  # shellcheck disable=SC2086
  start_case "$c" $CONF_L ui_modern=true ui_text_scale_system=false ui_text_scale=170 || return 1
  open_section "$c" || return 1
  if [ "$side" = b ]; then rx=$AND; else rx=$HINT; fi
  to_row "$c" "$rx" || return 1
  shot "$c-1-rows"
  expect "$c-1-rows" "$rx" "the row at 170 %"
  # the hint under the rows: one step lower
  EMU_SWIPE_X=250 swipe_page up short
  settle
  shot "$c-2-lower"
  [ "$side" = h ] || return 0
  expect "$c-1-rows" "^$LT Heart Rate\$" "the left row at 170 %" --any
  expect "$c-1-rows" "^$RT Odometer\$" "the right row at 170 %"
  expect "$c-2-lower" "$HINT" "the hint at 170 %"
}

# search_case <case>: the cards of the settings search
search_case() {
  local c=$1 side=${1%?} rc
  if [ "${EMU_API:-35}" = 30 ]; then
    say "== $c: skipped on API 30 - adb typing into the search field fails there (T-693)"
    return 0
  fi
  # shellcheck disable=SC2086
  start_case "$c" $CONF_L ui_modern=true || return 1
  settings_search "$c" "Live Activity" '^iOS Live Activity Left Metric(: .*)?$'
  rc=$?
  [ "$rc" = 0 ] || { fail "check $c-1: the search found nothing (rc $rc)"; return 1; }
  expect "$c-1-results" '^iOS Live Activity Left Metric(:.*|\n.*)?$' "the old setting in the search" --any
  if [ "$side" = b ]; then
    expect_not "$c-1-results" '^iOS Live Activity (Left|Right) Metric \(treadmill\).*' "master: no treadmill setting"
    return 0
  fi
  expect "$c-1-results" '^iOS Live Activity Left Metric \(treadmill\).*' "the left treadmill setting in the search" --any
  expect "$c-1-results" '^iOS Live Activity Right Metric \(treadmill\).*' "the right treadmill setting in the search" --any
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
  large_case "${side}l"
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
  search_case "${side}s"
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
done
logcat_stop
finish
