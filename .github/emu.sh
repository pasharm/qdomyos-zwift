#!/bin/bash
# Test only (T-772): the choice of the trainer from the search status, and the "not found" bar.
#   head (apk-head): test/t772 = feat/select-device-on-status (master efd215afe + the change) + CI trim
#   base (apk-base): test/t097-master 2ccb2c054 = master efd215afe + CI trim, the "before" frames of the PR image
#   (bm bd bk bf bc); every check of side h is of the new path (master has no button, no tap on the status, a toast)
# No device is connected in the emulator (the beacon of the emulator is found, it is no trainer), the search
# goes on - the state of the change.
# Cases (side h):
#   hm  modern dark: the empty home page has "Choose your equipment" (HomeForm.ui.qml chooseEquipmentButton);
#       the tap opens the window of Gym mode ("Select Your Gym Device", main.qml popupGymMode)
#   hd  modern dark: the drawer status line is a button "<status>. Select a device" (main.qml
#       drawerStatusArea); the tap closes the drawer and opens the window
#   hk  classic: the status text under the home buttons is the same button (HomeForm.ui.qml statusLabel);
#       the tap opens the window; the classic home has no "Choose your equipment"
#   hf  modern dark, filter_device=T772-MISSING: after the first search the bar "T772-MISSING not found.
#       Choose another device?" (DeviceNotFoundSuggestion.qml), no toast; Choose - the window, the bar gone
#   hc  classic, the same bar; Not now - the bar gone, no window
# Not in the emulator: a connected trainer (the button and the tap off, the bar gone) - a fake device would be
# connected at once, before the search ends; the real bike of the user (FS-495B40) - by hand.
. .github/lib.sh
. .github/qz.sh

# a device name with no device keeps the first-run wizard closed (homeform.h firstRun())
NODEV="bluetooth_lastdevice_name=T772-NONE"
GYM='^Select Your Gym Device$'
STATUS_BTN='.*\. Select a device$'
MISSING=T772-MISSING
BAR="^$MISSING not found\\. Choose another device\\?\$"

# the window of Gym mode is open now; closed by Back (a Popup of QZ closes on Back)
gym_shown() {
  local c=$1
  if wait_ui "$GYM" 20 --first; then
    say "check $c: the window of the choice shown: OK"
  else
    fail "check $c: '$GYM' not shown after the tap"
    shot "$c-0-no-window" now
    return 1
  fi
  still
  shot "$c-2-window"
  adb shell input keyevent 4 < /dev/null > /dev/null 2>&1
  emu_sleep 2
}

home_case() {
  local c=$1
  shift
  start_case "$c" "$@" $NODEV || return 1
  shot "$c-1-home"
  expect "$c-1-home" '^Choose your equipment$' 'the button on the empty home page'
  tap_ui '^Choose your equipment$' "$GYM" || return 1
  gym_shown "$c"
}

drawer_case() {
  local c=$1
  shift
  start_case "$c" "$@" $NODEV || return 1
  open_drawer "$STATUS_BTN" || { shot "$c-0-no-drawer" now; return 1; }
  still
  shot "$c-1-drawer"
  expect "$c-1-drawer" "$STATUS_BTN" 'the status line of the drawer as a button'
  tap_ui "$STATUS_BTN" "$GYM" || return 1
  gym_shown "$c"
}

classic_case() {
  local c=$1
  shift
  start_case "$c" "$@" $NODEV || return 1
  shot "$c-1-home"
  expect "$c-1-home" "$STATUS_BTN" 'the status text of the classic home as a button'
  expect_not "$c-1-home" '^Choose your equipment$' 'no button of the modern look in the classic'
  tap_ui "$STATUS_BTN" "$GYM" || return 1
  gym_shown "$c"
}

# bar_case <case> <answer: Choose | Not now> <look keys...>
bar_case() {
  local c=$1 answer=$2
  shift 2
  start_case "$c" "$@" $NODEV filter_device=$MISSING || return 1
  # the first discoveryFinished of the search (bluetooth::finished): up to 120 s
  if wait_ui "$BAR" 120 --first; then
    say "check $c: the bar shown: OK"
  else
    fail "check $c: the bar '$BAR' not shown in 120 s"
    shot "$c-0-no-bar" now
    return 1
  fi
  still
  shot "$c-1-bar"
  expect_not "$c-1-bar" '.*Manual Device setting.*' 'no toast of master (#4932) besides the bar'
  if [ "$answer" = Choose ]; then
    tap_ui '^Choose$' "$GYM" || return 1
    gym_shown "$c"
  else
    tap_ui '^Not now$' "$STATUS_BTN" || return 1
    still
    shot "$c-2-not-now"
    expect_not "$c-2-not-now" "$GYM" 'Not now opens no window'
  fi
  if wait_gone "$BAR" 10; then
    say "check $c: the bar gone after $answer: OK"
  else
    fail "check $c: the bar still shown after $answer"
  fi
  shot "$c-3-after"
}

DARK="ui_modern=true ui_theme_mode=dark"
TOAST='^QZ is looking for T772-MISSING\. .*Manual Device setting.*'

# Side b (master efd215afe, the "before" frames of the PR image): the same states, no checks of the new path -
# only that master has none of it (no button, no status button, the toast instead of the bar)
base_home_case() {
  local c=$1
  shift
  start_case "$c" "$@" $NODEV || return 1
  still
  shot "$c-1-home"
  expect_not "$c-1-home" '^Choose your equipment$' 'master: no button on the empty home page'
  expect_not "$c-1-home" "$STATUS_BTN" 'master: the status is no button'
}

base_drawer_case() {
  local c=$1
  shift
  start_case "$c" "$@" $NODEV || return 1
  open_drawer '^Settings$' || { shot "$c-0-no-drawer" now; return 1; }
  still
  shot "$c-1-drawer"
  expect_not "$c-1-drawer" "$STATUS_BTN" 'master: the drawer status line is no button'
}

base_toast_case() {
  local c=$1
  shift
  start_case "$c" "$@" $NODEV filter_device=$MISSING || return 1
  if wait_ui "$TOAST" 120 --first; then
    say "check $c: the toast of master shown: OK"
  else
    fail "check $c: the toast '$TOAST' not shown in 120 s"
  fi
  shot "$c-1-toast" now
}

emu_init
logcat_start

for side in b h; do
  if [ "$side" = b ]; then apk=apk-base/android-debug.apk; else apk=apk-head/android-debug.apk; fi
  side_on "$side" "$apk" || continue
  say "== $side: start"
  install_apk "$apk"
  if [ "$side" = b ]; then
    base_home_case bm $DARK
    base_drawer_case bd $DARK
    base_home_case bk ui_modern=false
    base_toast_case bf $DARK
    base_toast_case bc ui_modern=false
    continue
  fi
  home_case "${side}m" $DARK
  drawer_case "${side}d" $DARK
  classic_case "${side}k" ui_modern=false
  bar_case "${side}f" Choose $DARK
  bar_case "${side}c" "Not now" ui_modern=false
done

finish
