#!/bin/bash
# Test only (T-879): the Finnish UI (app_language=fi) on the emulator - the length of the labels. Finnish compound
# words do not break (no hyphenation in Qt Text): the frames show the tiles of the home page, the menu, the
# settings page and the wizard, where a long word could be cut or shrunk by fontSizeMode.
#   head (apk-head): master 6c018fb55 + the full Finnish .ts (test/t879)
#   base (apk-base): master itself - the same screens with 361 Finnish strings of the author (may be absent)
# Fake bike (applewatch_fakedevice) for the tiles: API 30 and 35 (no Bluetooth below 30 - no tiles there).
# Cases <side><look>: c - classic, m - modern, mz - modern at tile size 170 (narrow tiles), w - the wizard (modern).
# The checks are on the dumps: Finnish text on the screen; the frames are read by eye (survey-* of each page).
# emu-split: sides
. .github/lib.sh
. .github/qz.sh

# The home page and the menu in Finnish or English (master has no Finnish for Start/Pause/Settings yet);
# words from localization-fi/chunks (head) and src/translations/qdomyos-zwift_fi.ts of master
HOME_RX='^(Start|Stop|Pause|Aloita|Pysäytä|Tauko)$'
HOME_READY_RX='^(Contact QZ support|Ota yhteyttä QZ-tukeen)$'
SET_ENTRY_RX='^(Settings|Asetukset)$'
SET_PAGE_RX='^(General Options|Yleiset asetukset)$'
WIZ_ENTRY_RX='^(Wizard|Ohjattu toiminto)$'
# a Finnish word on the screen: a letter ä or ö, or one of the words above
FI_RX='.*([äöÄÖ]|Asetukset|Aloita|Tauko).*'

fi_check() {
  expect "$1" "$FI_RX" 'Finnish text on the screen'
}

# Video for the PR "Visual validation" (docs/android-testing/visual-pr-validation.md of master): one recording per
# part of a case, under 180 s (the limit of screenrecord); saved in dumps/video/ - a folder the workflow uploads.
REC_NAME=""
rec_start() {
  rec_stop
  REC_NAME=$1
  adb shell "rm -f /sdcard/rec.mp4" < /dev/null > /dev/null 2>&1
  adb shell "screenrecord --time-limit 175 /sdcard/rec.mp4" < /dev/null > /dev/null 2>&1 &
  sleep 1
}
rec_stop() {
  [ -n "$REC_NAME" ] || return 0
  adb shell "pkill -INT screenrecord" < /dev/null > /dev/null 2>&1
  sleep 3
  mkdir -p dumps/video
  adb pull /sdcard/rec.mp4 "dumps/video/$REC_NAME.mp4" < /dev/null > /dev/null 2>&1
  if [ -s "dumps/video/$REC_NAME.mp4" ]; then
    say "-- video $REC_NAME: $(wc -c < "dumps/video/$REC_NAME.mp4") bytes"
  else
    near video "$REC_NAME: no recording"
  fi
  REC_NAME=""
}

fi_case() {
  local c=$1 zoom=$2
  shift 2
  start_case "$c" "$@" app_language=fi applewatch_fakedevice=true || return 1
  rec_start "$c-1-home"
  survey_page "$c-home" 6
  fi_check "survey-$c-home-01"
  if [ -n "$zoom" ]; then rec_stop; return 0; fi
  rec_start "$c-2-menu-settings"
  open_drawer "$SET_ENTRY_RX" || { rec_stop; return 1; }
  settle
  shot "$c-menu"
  fi_check "$c-menu"
  tap_ui "$SET_ENTRY_RX" "$SET_PAGE_RX" || { rec_stop; return 1; }
  survey_page "$c-settings" 8
  fi_check "survey-$c-settings-01"
  rec_stop
}

# the wizard from the menu (Wizard.qml of master): Welcome -> Start -> How can I help -> First-time setup ->
# the device type page - the big buttons and titles of the wizard
wiz_case() {
  local c=$1
  shift
  start_case "$c" "$@" app_language=fi applewatch_fakedevice=true || return 1
  rec_start "$c-1-wizard"
  open_drawer "$WIZ_ENTRY_RX" || { rec_stop; return 1; }
  tap_ui "$WIZ_ENTRY_RX" '^(Welcome to QZ|Tervetuloa QZ:aan)$' || { rec_stop; return 1; }
  settle
  survey_page "$c-wiz-welcome" 2
  fi_check "survey-$c-wiz-welcome-01"
  tap_ui '^(Start|Aloita)$' '^(How can I help you\?|Miten voin auttaa\?)$' --first || { rec_stop; return 1; }
  settle
  shot "$c-wiz-help"
  tap_ui '^(First-time setup|Ensimmäinen määritys)$' "^(What's your fitness device\\?|Mikä kuntolaite sinulla on\\?)$" || { rec_stop; return 1; }
  settle
  survey_page "$c-wiz-device" 2
  fi_check "survey-$c-wiz-device-01"
  rec_stop
}

emu_init
logcat_start

for side in b h; do
  if [ "$side" = b ]; then apk=apk-base/android-debug.apk; else apk=apk-head/android-debug.apk; fi
  side_on "$side" "$apk" || continue
  say "== $side: start"
  install_apk "$apk"
  fi_case "${side}c" "" ui_modern=false
  fi_case "${side}m" "" ui_modern=true
  fi_case "${side}mz" z ui_modern=true ui_zoom=170
  wiz_case "${side}w" ui_modern=true
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
done

logcat_stop
finish
