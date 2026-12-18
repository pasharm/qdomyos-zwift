#!/bin/bash
# Test only (T-1076): "Console weight in kg" (sole_elliptical_weight_kg, off by default) in Settings > Elliptical
# Options > Sole Elliptical Options, after "E55 elliptical", with a hint under it. soleelliptical::btinit() reads it
# for the weight byte of the user data frame - no Sole console here, the byte is proved by tst/ (linux-x86-build).
#   head (apk-head): test/t1076 = fix/sole-elliptical-weight-kg (master beb8ca8dc + the change) + CI trim
#   base (apk-base): test/t1076-base = the same master + the same trim
# Cases <side><x>:
#   m: modern - the section open; head: the switch off, the hint shown, one tap on its indicator - on, a restart,
#      qz.conf sole_elliptical_weight_kg=true and the switch on again; base: no such switch in the section
#   c: classic - the same
#   q: modern, the search "Console weight" (not on API 30: no typing there) - head: the result; base: none
# Anchors: settings.qml of the head - AccordionElement "Elliptical Options" (16580), "Sole Elliptical Options"
# (16856), IndicatorOnlySwitch "Inclination Supported" (16863, the first row of the section, on master too),
# "E55 elliptical" (16877), "Console weight in kg" (16891), the hint Label (16904)
. .github/lib.sh
. .github/qz.sh

# no device: a device name with no device keeps the first-run wizard closed (homeform.h firstRun())
DEV="bluetooth_lastdevice_name=T1076-NONE"
# a section header: the title, since master bc15563b4 with its state for TalkBack (", Collapsed")
ELL_RX='^Elliptical Options(, [^,]+)?$'
SOLE_RX='^Sole Elliptical Options(, [^,]+)?$'
FIRST_RX='^Inclination Supported$'
KG_RX='^Console weight in kg$'
HINT_RX='^Turn on if the console shows your weight in kg\..*'
# the card of a search result: '^Name(: .*)?$' (settings_search in qz.sh)
RESULT_RX='^Console weight in kg(: .*)?$'

# section <case>: the settings page, Elliptical Options and in it Sole Elliptical Options open
section() {
  settings_open || { shot "$1-0-no-settings" now; return 1; }
  scroll_to "$ELL_RX" 30 --exact || { shot "$1-0-no-elliptical" now; return 1; }
  tap_ui "$ELL_RX" "$SOLE_RX" --land-below || { shot "$1-0-elliptical-closed" now; return 1; }
  settle
  scroll_to "$SOLE_RX" 10 --exact || { shot "$1-0-no-sole" now; return 1; }
  tap_ui "$SOLE_RX" "$FIRST_RX" --land-below || { shot "$1-0-sole-closed" now; return 1; }
  settle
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

# restart <case>: back to the home page, a pause for Qt.labs.settings to write, QZ stopped and started again
# (qz.conf kept: not start_case, which writes it anew)
restart() {
  back_to "$HOME_RX" 20 || return 1
  emu_sleep 6
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
  emu_sleep 2
  adb shell am start -n "$PKG/$PKG.CustomQtActivity" < /dev/null > /dev/null 2>&1
  wait_home || { fail "$1: home page not shown after the restart"; shot "$1-0-no-home" now; return 1; }
  say "pid $1 $(adb shell pidof "$PKG" < /dev/null | tr -d '\r')"
  # no dump after the restart (t198 45301968970): the answer of uiautomator into the log, the case goes on (the
  # check of qz.conf needs no dump)
  still && return 0
  near dump "$1: no dump after the restart: $(timeout 25 adb shell uiautomator dump /data/local/tmp/ui.xml < /dev/null 2>&1 | tr -d '\r' | tr '\n' ' ')"
  return 0
}

# kg_state <shot> <want true|false>: the switch on the screen of that frame and its state
kg_state() {
  local got
  got=$(checked_of "dumps/$1.xml" "$KG_RX")
  if [ "$got" = "$2" ]; then
    say "check $1: 'Console weight in kg' $got: OK"
  else
    fail "check $1: 'Console weight in kg' '$got', expected $2"
  fi
}

# kg_tap <case>: one tap on the indicator of the switch (IndicatorOnlySwitch turns by the indicator only - 90 px in
# from the right end of the row, as row_toggle repeats it); one tap, not row_toggle: its off-and-on again leaves
# the stored value as it was, and the case checks the value written
kg_tap() {
  local c=$1 x
  dump && find_ui "$KG_RX" --checkable || { fail "$c: no switch 'Console weight in kg' ($EMU_WHY)"; return 1; }
  set -- $EMU_AT
  x=$(( $7 - 90 ))
  say "$c: tap 'Console weight in kg' (checked $4) at $x $2"
  adb shell input tap "$x" "$2" < /dev/null > /dev/null 2>&1
  emu_sleep 3
  settle
}

# kg_case <case> <modern true|false>
kg_case() {
  local c=$1 side=${1%?}
  start_case "$c" "ui_modern=$2" $DEV || return 1
  section "$c" || return 1
  if [ "$side" = b ]; then
    # the last row of the section on master: E55 elliptical; the next section header under it
    scroll_to '^E55 elliptical$' 5 --exact --checkable || { fail "$c: no 'E55 elliptical' on master ($EMU_WHY)"; return 1; }
    scroll_to '^iConcept Elliptical Options(, [^,]+)?$' 5 --exact
    shot "$c-1-open"
    expect "$c-1-open" '^E55 elliptical$' "the last row of the section on master"
    # the next (nested) section on the same frame: E55 is the end of the section, nothing under it
    expect "$c-1-open" '^iConcept Elliptical Options(, [^,]+)?$' "the next section right after E55"
    expect_not "$c-1-open" "$KG_RX" "no 'Console weight in kg' on master"
    # out of the settings with the section open, as the head does (restart): the QML warnings of leaving the page
    # on master too - else qml_quiet takes them for the PR's (t198 45301968970)
    restart "$c-r1"
    return 0
  fi
  scroll_to "$KG_RX" 5 --exact --checkable || { fail "$c: no switch 'Console weight in kg' ($EMU_WHY)"; shot "$c-1-no-switch" now; return 1; }
  # the hint right under it (no dump of this section in the runs of notes/emu): scroll_to fails the run itself
  # when it is not there
  scroll_to "$HINT_RX" 3 --exact
  shot "$c-1-open"
  expect "$c-1-open" '^E55 elliptical$' "E55 elliptical above the new switch"
  expect "$c-1-open" "$KG_RX" "the switch 'Console weight in kg' in the section" --checkable
  expect "$c-1-open" "$HINT_RX" "the hint under the switch"
  kg_state "$c-1-open" false
  kg_tap "$c" || return 1
  shot "$c-2-on"
  kg_state "$c-2-on" true
  restart "$c-r1" || return 1
  conf_is "$c-r1" sole_elliptical_weight_kg true
  section "$c" || return 1
  scroll_to "$KG_RX" 5 --exact --checkable || { fail "$c: no switch after the restart ($EMU_WHY)"; return 1; }
  shot "$c-3-restart"
  kg_state "$c-3-restart" true
}

# search_case <case>: the modern look, the search "Console weight"; head - the result, base - none
search_case() {
  local c=$1 r
  # no typing into the search field on API 30 (settings_search skips it): no start for nothing
  [ "${EMU_API:-35}" = 30 ] && { near input "$c: settings search skipped on API 30 (T-693 lesson 3)"; return 0; }
  start_case "$c" ui_modern=true $DEV || return 1
  settings_search "$c" "Console weight" "$RESULT_RX"
  r=$?
  [ "$r" = 1 ] && return 1
  if [ "${c%?}" = b ]; then
    expect_not "$c-1-results" "$RESULT_RX" "no 'Console weight in kg' result on master"
    return 0
  fi
  [ "$r" = 0 ] || { fail "check $c: no results for 'Console weight'"; return 1; }
  expect "$c-1-results" "$RESULT_RX" "the 'Console weight in kg' result"
}

emu_init
logcat_start
for side in b h; do
  if [ "$side" = b ]; then apk=apk-base/android-debug.apk; else apk=apk-head/android-debug.apk; fi
  side_on "$side" "$apk" || continue
  say "== $side: start"
  install_apk "$apk"
  kg_case "${side}m" true
  kg_case "${side}c" false
  search_case "${side}q"
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
done
qml_quiet 'settings|main' 'settings'
finish
