#!/bin/bash
# Test only (T-878): the Greek UI (app_language=el) on the emulator, before/after frames for the PR of the Greek
# translation (docs/android-testing/visual-pr-validation.md: translations are a visible change).
#   head (apk-head): the build under test (master + the Greek .ts)
#   base (apk-base): master without the change (the partial Greek of master), the same screens for "before"
# Fake bike (applewatch_fakedevice) for the tiles: API 30 and 35 (no Bluetooth below 30 - no tiles there).
# Cases <side><look>: c - classic, m - modern, mz - modern at tile size 170 (narrow tiles).
# The check on the dumps: Greek text on the screen (a node with a Greek letter); cut or overflowing text is read
# by eye on the frames (survey-* of each page).
# emu-split: sides
. .github/lib.sh
. .github/qz.sh

# The home page and the menu in Greek or English (master has no Greek for Start/Pause/Settings yet);
# words from localization-el/chunks (head) and src/translations/qdomyos-zwift_el.ts of master
HOME_RX='^(Start|Stop|Pause|Έναρξη|Διακοπή|Στοπ|Παύση)$'
HOME_READY_RX='^(Contact QZ support|Επικοινωνία με την υποστήριξη QZ)$'
SET_ENTRY_RX='^(Settings|Ρυθμίσεις)$'
SET_PAGE_RX='^(General Options|Γενικές επιλογές)$'
EL_RX='.*[Α-Ωα-ωΆ-ώ].*'

# The permission box of QZ in Greek (qz_dialogs of qz.sh): run 48012167189 (API 35, head, classic) stayed on
# "Απαιτούνται άδειες" - the head translates it, master does not
QZ_BOX_EXTRA='Απαιτούνται άδειες|Υπενθύμιση'
QZ_NO_EXTRA='Όχι'

# el_check <shot>: the dump of the shot has Greek text
el_check() {
  expect "$1" "$EL_RX" 'Greek text on the screen'
}

el_case() {
  local c=$1 zoom=$2
  shift 2
  start_case "$c" "$@" app_language=el applewatch_fakedevice=true || return 1
  survey_page "$c-home" 6
  el_check "survey-$c-home-1"
  [ -n "$zoom" ] && return 0
  open_drawer "$SET_ENTRY_RX" || return 1
  settle
  shot "$c-menu"
  el_check "$c-menu"
  tap_ui "$SET_ENTRY_RX" "$SET_PAGE_RX" || return 1
  survey_page "$c-settings" 8
  el_check "survey-$c-settings-1"
}

emu_init
logcat_start

for side in b h; do
  if [ "$side" = b ]; then apk=apk-base/android-debug.apk; else apk=apk-head/android-debug.apk; fi
  side_on "$side" "$apk" || continue
  say "== $side: start"
  install_apk "$apk"
  el_case "${side}c" "" ui_modern=false
  el_case "${side}m" "" ui_modern=true
  el_case "${side}mz" z ui_modern=true ui_zoom=170
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
done

logcat_stop
finish
