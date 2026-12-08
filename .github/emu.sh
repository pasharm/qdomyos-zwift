#!/bin/bash
# Test only (T-398): the Thai UI (app_language=th) on the emulator - the font, the marks above and below the line,
# the line breaks of long Thai text. Qt on Android wraps Thai only at spaces (no libthai: harfbuzz-thai.c:58 of
# v5.15.0, QTBUG-95266); the translation puts U+200B at word boundaries in long runs (localization-th/zwsp.py of
# the work folder) - the frames show whether that point is invisible and breaks the line.
#   head (apk-head): the build under test (master + the Thai .ts, or master itself for the first look)
#   base (apk-base): master without the change, the same screens for "before" (may be absent)
# Fake bike (applewatch_fakedevice) for the tiles: API 30 and 35 (no Bluetooth below 30 - no tiles there).
# Cases <side><look>: c - classic, m - modern, mz - modern at tile size 170 (narrow tiles).
# The checks are on the dumps: Thai text on the screen (a node with a Thai letter) and no U+200B shown as a box -
# the box would be a glyph of its own, not in the dump; the frames are read by eye (survey-* of each page).
# emu-split: sides
. .github/lib.sh
. .github/qz.sh

# The home page and the menu in Thai or English (master has no Thai for Start/Pause/Settings yet);
# words from localization-th/chunks (head) and src/translations/qdomyos-zwift_th.ts of master
HOME_RX='^(Start|Stop|Pause|เริ่ม|หยุด|พัก|หยุดชั่วคราว)$'
HOME_READY_RX='^(Contact QZ support|ติดต่อฝ่ายสนับสนุน QZ)$'
SET_ENTRY_RX='^(Settings|การตั้งค่า)$'
SET_PAGE_RX='^(General Options|ตัวเลือกทั่วไป)$'
THAI_RX='.*[ก-๛].*'

# thai_check <shot>: the dump of the shot has Thai text
thai_check() {
  expect "$1" "$THAI_RX" 'Thai text on the screen'
}

# rec_start <name> / rec_stop: screenrecord into rec/<name>.mp4 for the before/after video of the PR (Visual
# validation, docs/android-testing/visual-pr-validation.md of master). screenrecord stops by itself at 180 s and a
# case takes up to ~250 s (T-398 run 47939860850), so a case is two recordings: start, home and menu; settings
REC_PID=
REC_NAME=
rec_start() {
  mkdir -p rec
  REC_NAME=$1
  adb shell rm -f "/sdcard/$1.mp4" < /dev/null > /dev/null 2>&1
  adb shell screenrecord --time-limit 175 "/sdcard/$1.mp4" < /dev/null > /dev/null 2>&1 &
  REC_PID=$!
  emu_sleep 1
}
rec_stop() {
  [ -n "$REC_PID" ] || return 0
  adb shell pkill -INT screenrecord < /dev/null > /dev/null 2>&1
  wait "$REC_PID" 2>/dev/null
  emu_sleep 2
  adb pull "/sdcard/$REC_NAME.mp4" "rec/$REC_NAME.mp4" < /dev/null > /dev/null 2>&1 \
    && say "rec $REC_NAME: $(wc -c < "rec/$REC_NAME.mp4") bytes" || near rec "$REC_NAME: no recording"
  REC_PID=
}

th_case() {
  local c=$1 zoom=$2
  shift 2
  rec_start "$c-1"
  start_case "$c" "$@" app_language=th applewatch_fakedevice=true || { rec_stop; return 1; }
  survey_page "$c-home" 6
  # survey frames are numbered by seq -w: no leading zero below 10 frames
  thai_check "survey-$c-home-1"
  if [ -n "$zoom" ]; then rec_stop; return 0; fi
  open_drawer "$SET_ENTRY_RX" || { rec_stop; return 1; }
  settle
  shot "$c-menu"
  thai_check "$c-menu"
  rec_stop
  rec_start "$c-2"
  tap_ui "$SET_ENTRY_RX" "$SET_PAGE_RX" || { rec_stop; return 1; }
  survey_page "$c-settings" 8
  thai_check "survey-$c-settings-1"
  rec_stop
}

emu_init
logcat_start

for side in b h; do
  if [ "$side" = b ]; then apk=apk-base/android-debug.apk; else apk=apk-head/android-debug.apk; fi
  side_on "$side" "$apk" || continue
  say "== $side: start"
  install_apk "$apk"
  th_case "${side}c" "" ui_modern=false
  th_case "${side}m" "" ui_modern=true
  th_case "${side}mz" z ui_modern=true ui_zoom=170
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
done

logcat_stop
finish
