#!/bin/bash
# Test only (T-979): the iConsole console type bar - the console answered F0 B0 with meter 01 (bike or elliptical)
# or C8 (bike), and QZ connected it as a treadmill. The emulator has no console: both builds of the head carry the
# test hook of T-979 (homeform constructor): with t979_fake_hint=<kind> in qz.conf homeform gets the console answer
# 15 s after it starts (homeform::consoleTypeHintFound(kind, t979_fake_hint_name)) - the real path from there on:
# the first-setup check, Don't ask again by name, the bar, the buttons.
#   head (apk-head): test/t979 = t979-iconsole-hint (master + the change) + the hook + CI trim
#   base (apk-base): test/t979-base = the same master + the same CI trim (no hook: master has no such bar)
# emu-split: sides
# Cases <side><x>:
#   m1 - modern, TOORX-1234, kind 1: title, the FTMS tip, Bike / Elliptical / Not now / Don't ask again; Bike opens
#        the settings page at Toorx/iConsole Bike, the bar gone
#   c1 - classic, the same; Elliptical opens the settings page at iConsole Elliptical
#   m2 - modern, I-CONSOLE+0023, kind 2: "Try JLL IC400 Bike." (no FTMS tip: Toorx FTMS Bike doesn't route
#        I-CONSOLE+), Open settings opens JLL IC400 Bike
#   c2 - classic, TOORX-1234, kind 2: the tip with FTMS; Not now closes the bar, the home page stays
#   z1 - modern at 170 % (ui_text_scale 170), kind 1: all buttons inside the screen
#   y1 - classic at 170 %, kind 1: the same
#   d  - modern, Don't ask again: the bar gone, console_type_hint_dismissed=TOORX-1234 in qz.conf; QZ started again
#        with the same answer - no bar ("dismissed before true" in the log)
#   e  - an existing install (log_debug_first_setup=false): the answer comes, no bar ("first setup false")
#   b side: m1 only - master shows nothing for the same qz.conf (the "before" of the PR)
. .github/lib.sh
. .github/qz.sh

T1='^TOORX-1234 says it is a bike or an elliptical, not a treadmill\. Which one is it\?$'
TIP1='^No data with Bike\? Then try Toorx FTMS Bike\.$'
T2I='^I-CONSOLE\+0023 says it is a bike, not a treadmill\.$'
TIP2I='^Try JLL IC400 Bike\.$'
T2T='^TOORX-1234 says it is a bike, not a treadmill\.$'
TIP2T='^Try JLL IC400 Bike, then Toorx FTMS Bike\.$'
ANY_BAR='.* says it is a bike.*'
DONT="^Don't ask again$"

# today: the date of the emulator, ISO (log_debug_first_setup_since)
today() { adb shell date +%F < /dev/null | tr -d '\r'; }

# hinted <case> <look> <kind> <name> [key=value ...]: QZ started with the hook, the log line of the answer seen
hinted() {
  local c=$1 look=$2 kind=$3 name=$4 modern=false
  shift 4
  [ "$look" = m ] && modern=true
  # the console connected once already (a home page, not the wizard of the first start) during the first-setup
  # period of a new install: startFirstSetupLog() keeps a saved log_debug_first_setup, so it is given with today
  start_case "$c" ui_modern=$modern ui_theme_mode=light app_language=en "bluetooth_lastdevice_name=$name" \
    "log_debug_first_setup=${FIRST_SETUP:-true}" "log_debug_first_setup_since=$(today)" \
    t979_fake_hint="$kind" "t979_fake_hint_name=$name" "$@" || return 1
  wait_log "T-979 test: fake console answer" 60 || return 1
}

# bar_shown <case> <title rx>: the bar on the screen, its frame
bar_shown() {
  if ! wait_ui "$2" 30; then
    fail "check $1: the bar '$2' not shown ($EMU_WHY)"
    shot "$1-0-no-bar" now
    return 1
  fi
  shot "$1-1-bar"
  say "check $1-1-bar: the bar shown: OK"
}

# inside <shot> <rx> <what>: the control wholly on the screen in the dump of that frame. --any: its own bounds, not
# the part uifind clips by the header; uiautomator itself clips bounds by the display, so a control cut by the edge
# comes with x2 = W or y2 = H: the controls of the bar sit inside its padding, touching an edge means cut
inside() {
  local at W H
  read -r W H <<< "$(frame_wh)"
  at=$(uifind "dumps/$1.xml" "$2" --any 2>/dev/null) || { fail "check $1: $3 not in the dump (or twice)"; return 1; }
  set -- $at "$1" "$3"
  if [ "$5" -gt 0 ] && [ "$6" -ge 0 ] && [ "$7" -lt "$W" ] && [ "$8" -lt "$H" ] && [ "$7" -gt "$5" ]; then
    say "check $9: ${10} inside the screen ($5 $6 $7 $8 of ${W}x$H): OK"
  else
    fail "check $9: ${10} at $5 $6 $7 $8, the screen ${W}x$H"
  fi
}

# kind1_bar <case> <shot>: the controls of the bar of kind 1 with the FTMS tip
kind1_bar() {
  expect "$2" "$TIP1" "the FTMS tip"
  expect "$2" '^Bike$' "Bike"
  expect "$2" '^Elliptical$' "Elliptical"
  expect "$2" '^Not now$' "Not now"
  expect "$2" "$DONT" "Don't ask again"
  expect_not "$2" '^Open settings$' "no Open settings on kind 1"
}

# opens <case> <button rx> <setting rx>: the button opens the settings page at the setting, the bar gone
opens() {
  local c=$1
  tap_ui "$2" "$3" 30 || { fail "check $c: '$2' did not open '$3'"; return 1; }
  shot "$c-2-settings"
  expect "$c-2-settings" "$3" "the setting on the screen"
  expect_not "$c-2-settings" "$ANY_BAR" "the bar gone"
}

# conf_has <case> <line>: the saved qz.conf has the line
conf_has() {
  if adb shell "run-as $PKG cat '$CONF'" < /dev/null | tr -d '\r' | grep -q -a -x -F -- "$2"; then
    say "check $1: qz.conf has '$2': OK"
  else
    fail "check $1: qz.conf has no '$2'"
  fi
}

base_case() {
  local c=$1
  # the same qz.conf as hm1; master has no hook (no log line) and no bar: 40 s after the start (the head shows it
  # at 15 s), nothing of it
  start_case "$c" ui_modern=true ui_theme_mode=light app_language=en bluetooth_lastdevice_name=TOORX-1234 \
    log_debug_first_setup=true "log_debug_first_setup_since=$(today)" \
    t979_fake_hint=1 t979_fake_hint_name=TOORX-1234 || return 1
  emu_sleep 40
  shot "$c-1-home"
  expect_not "$c-1-home" "$ANY_BAR" "master: no console type bar"
}

m1_case() {
  local c=$1
  hinted "$c" m 1 TOORX-1234 || return 1
  bar_shown "$c" "$T1" || return 1
  kind1_bar "$c" "$c-1-bar"
  opens "$c" '^Bike$' '^Toorx/iConsole Bike.*'
}

c1_case() {
  local c=$1
  hinted "$c" c 1 TOORX-1234 || return 1
  bar_shown "$c" "$T1" || return 1
  kind1_bar "$c" "$c-1-bar"
  opens "$c" '^Elliptical$' '^iConsole Elliptical.*'
}

m2_case() {
  local c=$1
  hinted "$c" m 2 I-CONSOLE+0023 || return 1
  bar_shown "$c" "$T2I" || return 1
  expect "$c-1-bar" "$TIP2I" "the tip without FTMS"
  expect_not "$c-1-bar" '^Bike$' "no Bike on kind 2"
  expect "$c-1-bar" '^Not now$' "Not now"
  opens "$c" '^Open settings$' '^JLL IC400 Bike.*'
}

c2_case() {
  local c=$1
  hinted "$c" c 2 TOORX-1234 || return 1
  bar_shown "$c" "$T2T" || return 1
  expect "$c-1-bar" "$TIP2T" "the tip with FTMS"
  expect "$c-1-bar" '^Open settings$' "Open settings"
  tap_ui '^Not now$' "$HOME_RX" 20 --first || { fail "check $c: Not now"; return 1; }
  wait_gone "$ANY_BAR" 10 || fail "check $c: the bar stays after Not now"
  shot "$c-2-closed"
  expect_not "$c-2-closed" "$ANY_BAR" "the bar gone after Not now"
}

zoom_case() {
  local c=$1 look=$2
  case_on "$c" zoom_case || { say "== $c: skipped (zoom_case; cases: $EMU_CASES)"; return 1; }
  adb shell settings put system font_scale 1.7 < /dev/null > /dev/null 2>&1
  say "$c: font_scale $(adb shell settings get system font_scale < /dev/null | tr -d '\r')"
  # the system scale is capped at 1.5 in main.qml (textScale), the app's own scale reaches 1.7
  if hinted "$c" "$look" 1 TOORX-1234 ui_text_scale_system=false ui_text_scale=170 && bar_shown "$c" "$T1"; then
    inside "$c-1-bar" "$T1" "the title"
    inside "$c-1-bar" "$TIP1" "the tip"
    inside "$c-1-bar" '^Bike$' "Bike"
    inside "$c-1-bar" '^Elliptical$' "Elliptical"
    inside "$c-1-bar" '^Not now$' "Not now"
    inside "$c-1-bar" "$DONT" "Don't ask again"
  fi
  adb shell settings put system font_scale 1.0 < /dev/null > /dev/null 2>&1
}

dismiss_case() {
  local c=$1
  hinted "$c" m 1 TOORX-1234 || return 1
  bar_shown "$c" "$T1" || return 1
  tap_ui "$DONT" "$HOME_RX" 20 --first || { fail "check $c: Don't ask again"; return 1; }
  wait_gone "$ANY_BAR" 10 || fail "check $c: the bar stays after Don't ask again"
  shot "$c-2-closed"
  conf_has "$c-2" "console_type_hint_dismissed=TOORX-1234"
  # the same console again: QZ started with the qz.conf it saved (no put_conf - start_case would write a new one)
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
  emu_sleep 2
  adb shell am start -W -n "$PKG/$PKG.CustomQtActivity" < /dev/null > /dev/null 2>&1
  wait_home || { fail "$c: home page not shown after the restart"; return 1; }
  wait_log "dismissed before true" 60 || return 1
  emu_sleep 5
  shot "$c-3-again"
  expect_not "$c-3-again" "$ANY_BAR" "no bar for a console of Don't ask again"
}

existing_case() {
  local c=$1
  FIRST_SETUP=false hinted "$c" m 1 TOORX-1234 || return 1
  wait_log "first setup false" 30 || return 1
  emu_sleep 5
  shot "$c-1-home"
  expect_not "$c-1-home" "$ANY_BAR" "an existing install: no bar"
}

emu_init
logcat_start
SDK=$(adb shell getprop ro.build.version.sdk < /dev/null | tr -d '\r')
say "API $SDK ($(adb shell getprop ro.build.version.sdk_full < /dev/null | tr -d '\r'))"

for side in b h; do
  if [ "$side" = b ]; then apk=apk-base/android-debug.apk; else apk=apk-head/android-debug.apk; fi
  side_on "$side" "$apk" || continue
  say "== $side: start"
  install_apk "$apk"
  if [ "$side" = b ]; then
    base_case bm1
    adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
    continue
  fi
  m1_case hm1
  c1_case hc1
  m2_case hm2
  c2_case hc2
  zoom_case hz1 m
  zoom_case hy1 c
  dismiss_case hd
  existing_case he
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
done

logcat_stop
finish
