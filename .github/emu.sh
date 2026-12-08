#!/bin/bash
# Test only (T-877): the Romanian UI (app_language=ro) on the emulator, before and after the full Romanian .ts -
# the frames and videos for "Visual validation" of the PR (docs/android-testing/visual-pr-validation.md of master,
# translations are a user-visible change).
#   head (apk-head): master 6c018fb55 + the full Romanian .ts (i18n/romanian-translation)
#   base (apk-base): master 6c018fb55 itself - 361 Romanian strings of the author, the rest in English
# Fake bike (applewatch_fakedevice) for the tiles: API 30 and 35 (no Bluetooth below 30 - no tiles there).
# Cases <side><look>: c - classic, m - modern, mz - modern at tile size 170 (narrow tiles).
# The checks are on the dumps:
#   - the menu entry Settings and the first section of the settings page: on master they have no Romanian
#     ("Settings", "General Options": <translation type="unfinished"/> without text in
#     src/translations/qdomyos-zwift_ro.ts of master, contexts main and settings), in the PR "Setări",
#     "Opțiuni generale" - head: the Romanian one is there and the English one is not, base: the English one;
#   - Romanian letters (ă â î ș ț) on the home page, the menu and the settings page: head - expect, base - counted.
# The frames themselves are read by eye (survey-* of each page).
# emu-split: sides
. .github/lib.sh
. .github/qz.sh

# words from src/translations/qdomyos-zwift_ro.ts of the PR branch (head) and of master (base)
HOME_RX='^(Start|Stop|Pause|Pornește|Oprește|Pauză)$'
HOME_READY_RX='^(Contact QZ support|Contactează asistența QZ|Contactați asistența QZ)$'
SET_ENTRY_RX='^(Settings|Setări)$'
SET_PAGE_RX='^(General Options|Opțiuni generale)$'
RO_RX='.*[ăâîșțĂÂÎȘȚ].*'

# Video for the PR "Visual validation": one recording per part of a case, under 180 s (the limit of
# screenrecord); saved in dumps/video/ - a folder the workflow uploads (from test/t879-emu, f098b79dc).
REC_NAME=""
rec_start() {
  rec_stop
  REC_NAME=$1
  adb shell "rm -f /sdcard/rec.mp4" < /dev/null > /dev/null 2>&1
  adb shell "screenrecord --time-limit 175 /sdcard/rec.mp4" < /dev/null > /dev/null 2>&1 &
  REC_PID=$!
  sleep 1
}
rec_stop() {
  local i
  [ -n "$REC_NAME" ] || return 0
  adb shell "pkill -INT screenrecord" < /dev/null > /dev/null 2>&1
  # the mp4 is finished only when screenrecord exits: wait for the adb shell that runs it (up to 20 s)
  for i in $(seq 1 20); do
    kill -0 "$REC_PID" 2> /dev/null || break
    sleep 1
  done
  kill -0 "$REC_PID" 2> /dev/null && near video "$REC_NAME: screenrecord still running after 20 s"
  sleep 1
  mkdir -p dumps/video
  adb pull /sdcard/rec.mp4 "dumps/video/$REC_NAME.mp4" < /dev/null > /dev/null 2>&1
  if [ -s "dumps/video/$REC_NAME.mp4" ]; then
    say "-- video $REC_NAME: $(wc -c < "dumps/video/$REC_NAME.mp4") bytes"
  else
    near video "$REC_NAME: no recording"
  fi
  REC_NAME=""
}

# ro_seen <shot> <what>: Romanian letters in the dump of the frame - head must have them, base: the count only
# (master has 361 strings, some of them on these screens)
ro_seen() {
  local n
  if [ "$side" = h ]; then
    expect "$1" "$RO_RX" "$2: Romanian text"
  else
    app_frame "$1" "$2" || return 1
    n=$(uifind "dumps/$1.xml" --count "$RO_RX")
    say "-- $1: $2: ${n:-0} nodes with Romanian letters (master)"
  fi
}

# ro_word <shot> <english regex> <romanian regex> <what>: head shows the Romanian word and not the English one,
# base the English one (master has no translation for it - see the header)
ro_word() {
  if [ "$side" = h ]; then
    expect "$1" "$3" "$4: Romanian"
    expect_not "$1" "$2" "$4: no English"
  else
    expect "$1" "$2" "$4: English on master"
  fi
}

# survey_page numbers the screens with seq -w: 6 or 8 screens - survey-<name>-1, not -01
ro_case() {
  local c=$1 zoom=$2
  shift 2
  start_case "$c" "$@" app_language=ro applewatch_fakedevice=true || return 1
  rec_start "$c-1-home"
  survey_page "$c-home" 6
  ro_seen "survey-$c-home-1" home
  # Start and Pause have no Romanian on master (homeform, unfinished without text); Pause - if the fake bike
  # starts a workout
  ro_word "survey-$c-home-1" '^(Start|Pause)$' '^(Pornește|Pauză)$' 'Start on the home page'
  if [ -n "$zoom" ]; then rec_stop; return 0; fi
  rec_start "$c-2-menu"
  open_drawer "$SET_ENTRY_RX" || { rec_stop; return 1; }
  settle
  shot "$c-menu"
  ro_seen "$c-menu" menu
  ro_word "$c-menu" '^Settings$' '^Setări$' 'menu entry Settings'
  tap_ui "$SET_ENTRY_RX" "$SET_PAGE_RX" || { rec_stop; return 1; }
  # the survey of 8 screens takes ~2-3 min: its own recording, under the 175 s of screenrecord
  rec_start "$c-3-settings"
  survey_page "$c-settings" 8
  ro_seen "survey-$c-settings-1" settings
  ro_word "survey-$c-settings-1" '^General Options$' '^Opțiuni generale$' 'section General Options'
  rec_stop
}

emu_init
logcat_start

for side in b h; do
  if [ "$side" = b ]; then apk=apk-base/android-debug.apk; else apk=apk-head/android-debug.apk; fi
  side_on "$side" "$apk" || continue
  say "== $side: start"
  install_apk "$apk"
  ro_case "${side}c" "" ui_modern=false
  ro_case "${side}m" "" ui_modern=true
  ro_case "${side}mz" z ui_modern=true ui_zoom=170
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
done

logcat_stop
finish
