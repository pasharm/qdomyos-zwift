#!/bin/bash
# Test only (T-876): the Vietnamese UI (app_language=vi) on the emulator - two stacked marks above a letter
# (ế, ộ, ẩ) rise above the usual cap height: the frames show whether the top of a line is cut in tiles, buttons,
# fields of fixed height and the drawer.
#   head (apk-head): the build under test (master + the Vietnamese .ts)
#   base (apk-base): master without the change (the author's partial Vietnamese), the same screens for "before"
# Fake bike (applewatch_fakedevice) for the tiles: API 30 and 35 (no Bluetooth below 30 - no tiles there).
# Cases <side><look>: c - classic, m - modern, mz - modern at tile size 170 (narrow tiles).
# The check on the dumps: Vietnamese text on the screen (a node with a Vietnamese letter); the cut tops are read
# by eye on the frames (survey-* of each page).
# emu-split: sides
. .github/lib.sh
. .github/qz.sh

# The home page and the menu in Vietnamese or English (master has no Vietnamese for Start/Pause/Settings yet);
# words from localization-vi/chunks (head) and src/translations/qdomyos-zwift_vi.ts of master
HOME_RX='^(Start|Stop|Pause|Bắt đầu|Dừng|Tạm dừng)$'
HOME_READY_RX='^(Contact QZ support|Liên hệ bộ phận hỗ trợ QZ)$'
SET_ENTRY_RX='^(Settings|Cài đặt)$'
SET_PAGE_RX='^(General Options|Tùy chọn chung)$'
VI_RX='.*[ăâđêôơưĂÂĐÊÔƠƯẠ-ỹ].*'

# vi_check <shot>: the dump of the shot has Vietnamese text
vi_check() {
  expect "$1" "$VI_RX" 'Vietnamese text on the screen'
}

vi_case() {
  local c=$1 zoom=$2
  shift 2
  start_case "$c" "$@" app_language=vi applewatch_fakedevice=true || return 1
  survey_page "$c-home" 6
  vi_check "survey-$c-home-01"
  [ -n "$zoom" ] && return 0
  open_drawer "$SET_ENTRY_RX" || return 1
  settle
  shot "$c-menu"
  vi_check "$c-menu"
  tap_ui "$SET_ENTRY_RX" "$SET_PAGE_RX" || return 1
  survey_page "$c-settings" 8
  vi_check "survey-$c-settings-01"
}

emu_init
logcat_start

for side in b h; do
  if [ "$side" = b ]; then apk=apk-base/android-debug.apk; else apk=apk-head/android-debug.apk; fi
  side_on "$side" "$apk" || continue
  say "== $side: start"
  install_apk "$apk"
  vi_case "${side}c" "" ui_modern=false
  vi_case "${side}m" "" ui_modern=true
  vi_case "${side}mz" z ui_modern=true ui_zoom=170
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
done

logcat_stop
finish
