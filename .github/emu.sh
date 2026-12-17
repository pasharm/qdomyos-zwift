#!/bin/bash
# Test only (T-1023): the frames before/after for the PR into feat/sportstech-f75-android-serial (upstream PR 5324).
# The PR moves the description of "Treadmill as a Bike" above the F75 switch (settings.qml, Treadmill Options).
#   head (apk-head): test/t1023-f75-fixes = fix/f75-pr-fixes e3d0f9da1 + CI trim
#   base (apk-base): test/t1023-base = the author's branch df63ab8f4 + the same trim
# emu-split: sides
# The author's branch has no modern look (no window.ui.modern in its main.qml), the classic look only.
# No device: a last device name keeps the first-run wizard closed.
# Cases <side>c: the settings page, Treadmill Options opened - its first rows on one screen (settings.qml of
# df63ab8f4 :10545-10600: Treadmill as a Bike, the F75 switch, then the two descriptions; head e3d0f9da1: the
# description of Treadmill as a Bike between the two switches).
. .github/lib.sh
. .github/qz.sh

SEC='^Treadmill Options(, [^,]+)?$'
BIKE='^Treadmill as a Bike$'
F75='^Sportstech F75 Android serial$'
DESC='^Turn on to convert your treadmill output.*'
F75_DESC='^Enable the Sportstech F75/ZY-Treadmill.*'
# the row right after both descriptions (settings.qml of df63ab8f4 and e3d0f9da1)
NEXT_ROW='^Treadmill Speed Forcing$'
# no SupportHelpButton in the author's branch: no wait for it at the start
HOME_READY_RX=

# y_of <rx>: the top of the node in ui.xml (empty - not in the dump)
y_of() {
  find_ui "$1" --first --any > /dev/null 2>&1 || return 1
  local at
  read -r -a at <<< "$EMU_AT"
  # EMU_AT: "x y checkable checked x1 y1 x2 y2" (lib.sh)
  echo "${at[5]:-}"
}

section_case() {
  local c=$1 side=${1%?} yb yf yd
  start_case "$c" bluetooth_lastdevice_name=T1023-NONE || return 1
  settings_open || { shot "$c-0-no-settings" now; fail "$c: settings not opened"; return 1; }
  settle
  scroll_to "$SEC" 40 --first --exact || { shot "$c-0-no-section" now; return 1; }
  tap_ui "$SEC" "$BIKE" --first --land-below || { shot "$c-0-not-opened" now; return 1; }
  # The section opens near the bottom (scroll_to stops as its title comes in from below): pull it up to the row
  # right after both descriptions, then the first rows back in if they went above the screen. The old look has
  # no pinned section title (AccordionElement of df63ab8f4 - a plain Rectangle)
  scroll_to "$NEXT_ROW" 8 --first --exact || { shot "$c-0-no-next-row" now; return 1; }
  local at
  if ! find_ui "$BIKE" --first || { read -r -a at <<< "$EMU_AT"; [ "${at[1]:-0}" -lt 400 ]; }; then
    EMU_SWIPE_X=250 swipe_page down short
  fi
  settle
  shot "$c-1-section"
  expect "$c-1-section" "$BIKE" "the Treadmill as a Bike switch on the screen"
  expect "$c-1-section" "$F75" "the F75 switch on the screen"
  expect "$c-1-section" "$DESC" "the Treadmill as a Bike description on the screen"
  expect "$c-1-section" "$F75_DESC" "the F75 description on the screen"
  # the order of the rows: head - the description between the switches, base - below the F75 switch
  yb=$(y_of "$BIKE"); yf=$(y_of "$F75"); yd=$(y_of "$DESC")
  say "$c: tops - Treadmill as a Bike ${yb:-none}, description ${yd:-none}, F75 ${yf:-none}"
  if [ -z "$yd" ] || [ -z "$yf" ]; then
    fail "check $c: the order not measured (description ${yd:-none}, F75 ${yf:-none})"
  elif [ "$side" = h ] && [ "$yd" -lt "$yf" ]; then
    say "check $c: the description is above the F75 switch: OK"
  elif [ "$side" = b ] && [ "$yd" -gt "$yf" ]; then
    say "check $c: the description is below the F75 switch (before the change): OK"
  else
    fail "check $c: side $side, description top $yd, F75 top $yf - not the order of this side"
  fi
  return 0
}

emu_init
logcat_start
for side in b h; do
  if [ "$side" = b ]; then apk=apk-base/android-debug.apk; else apk=apk-head/android-debug.apk; fi
  side_on "$side" "$apk" || continue
  say "== $side: start"
  install_apk "$apk"
  section_case "${side}c"
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
done
logcat_stop
finish
