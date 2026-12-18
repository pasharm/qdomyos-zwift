#!/bin/bash
# Test only (T-265, with T-427 and T-1077): what TalkBack can reach under the modal windows, PR 4645 with and
# without the modality of the JNI copy (main.cpp reachableChildren: with a modal popup open the window gives a
# screen reader only it and the popups opened after it). Qt 5.15 keeps the items under a modal Popup in the
# accessibility tree (QTBUG-138496, QTBUG-140200); uiautomator reads the same child lists TalkBack walks, so a
# dump at an open window shows what a swipe reaches. Each case opens one window and checks the dump with
# expect_modal --header (modal_bg.py, T-1074): a node of the page, of the app header or of a layer over it
# that can be pressed - "!!".
#   head (apk-head): test/t265-4645 - PR 4645 ab9c4a916 + fix/t265-modal-4645 + CI trim
#   base (apk-base): test/t265-4645-base - PR 4645 ab9c4a916 + the same CI trim
# Expected (run 50276423531, T-1074, on PR 4645): base - the list of UiComboBox fails (page and header under
# it), the support window, the calendar and the import menu are clean (window.modalOpen of PR 4645); head -
# all clean. The side menu (Drawer, modal) - new here.
# Cases (ui_modern=true unless said, no device - bluetooth_lastdevice_name only closes the wizard):
#   <side>hs  home: the support window (SupportHelpButton, Dialog modal) - "Open email"
#   <side>sl  settings: the list of App Language (UiComboBox, modal) - "English"
#   <side>yc  workouts history: the calendar (calendarPopup) - "Close"
#   <side>yi  workouts history: the import menu (modernImportMenu) - "Import FIT File..."
#   <side>dm  the side menu, modern look - "Settings"
#   <side>dc  the side menu, classic look - "Settings"
# emu-split: sides
. .github/lib.sh
. .github/qz.sh

docs_key() {
  if [ "${EMU_API:-35}" -lt 34 ]; then echo android_documents_folder=true; fi
}

# history_open <case>: the page from the menu, the offer to look for the workouts of a previous
# installation (an empty history) - No
history_open() {
  open_drawer '^Workouts History$' || return 1
  tap_ui '^Workouts History$' '^Calendar$' --first || return 1
  if wait_ui '^&?No$' 6; then
    say "$1: the recovery offer - No"
    tap_ui '^&?No$' '^Calendar$' --first || return 1
  fi
  return 0
}

support_case() {
  local c=$1
  start_case "$c" ui_modern=true bluetooth_lastdevice_name=T265 || return 1
  tap_ui '^Contact QZ support$' '^Open email$' || { shot "$c-0-no-window" now; return 1; }
  shot "$c-1-window"
  expect "$c-1-window" '^Open email$' 'support window open'
  expect_modal "$c-1-window" '^Open email$' 'support window' --header
  # Back closes the window (closePolicy CloseOnEscape); back_to with no "Back" on the screen taps the menu
  # button (qz.sh) - here covered by the window (T-1074, run 50268520293)
  adb shell input keyevent KEYCODE_BACK < /dev/null > /dev/null 2>&1
  emu_sleep 3
  wait_ui "$HOME_RX" 6 --first || back_to "$HOME_RX" 20
}

settings_list_case() {
  local c=$1
  start_case "$c" ui_modern=true bluetooth_lastdevice_name=T265 || return 1
  settings_open || { shot "$c-0-no-settings" now; fail "$c: settings not opened"; return 1; }
  if ! wait_ui '^App Language:$' 6; then
    tap_ui '^General Options$' '^App Language:$' --first || { shot "$c-0-no-section" now; return 1; }
  fi
  # the combo of PR 4645 is named with its label ("App Language: Auto (System)", run 50274995605)
  tap_ui '^(App Language: )?Auto \(System\)$' '^English$' --first || { shot "$c-0-no-list" now; return 1; }
  shot "$c-1-list"
  expect "$c-1-list" '^English$' 'list open'
  expect_modal "$c-1-list" '^English$' 'list of App Language' --header
  back_to "$HOME_RX" 20
}

history_case() {
  local c=$1 button=$2 anchor=$3 what=$4
  start_case "$c" ui_modern=true bluetooth_lastdevice_name=T265 $(docs_key) || return 1
  history_open "$c" || { shot "$c-0-no-history" now; return 1; }
  tap_ui "$button" "$anchor" || { shot "$c-0-no-window" now; return 1; }
  shot "$c-1-window"
  expect "$c-1-window" "$anchor" "$what open"
  expect_modal "$c-1-window" "$anchor" "$what" --header
  back_to "$HOME_RX" 20
}

# drawer_case <case> <ui_modern>: the side menu open over the home page - the page and the header under it
drawer_case() {
  local c=$1 modern=$2
  start_case "$c" ui_modern=$modern bluetooth_lastdevice_name=T265 || return 1
  open_drawer '^Settings$' || { shot "$c-0-no-menu" now; return 1; }
  shot "$c-1-menu"
  expect "$c-1-menu" '^Settings$' 'side menu open'
  expect_modal "$c-1-menu" '^Settings$' 'side menu' --header
  adb shell input keyevent KEYCODE_BACK < /dev/null > /dev/null 2>&1
  emu_sleep 3
  wait_ui "$HOME_RX" 6 --first || back_to "$HOME_RX" 20
}

emu_init
logcat_start

for side in h b; do
  if [ "$side" = b ]; then apk=apk-base/android-debug.apk; else apk=apk-head/android-debug.apk; fi
  side_on "$side" "$apk" || continue
  say "== $side: start"
  install_apk "$apk"
  support_case "${side}hs"
  settings_list_case "${side}sl"
  history_case "${side}yc" '^Calendar$' '^Close$' 'calendar'
  # emu-check: ok the modern import menu is UiPopup modernImportMenu with AbstractButton items, in the dump (t528h xm-2-menu-1.xml); the Menu of the warning is the classic one
  history_case "${side}yi" '^Import workouts$' '^Import FIT File\.\.\.$' 'import menu'
  drawer_case "${side}dm" true
  drawer_case "${side}dc" false
done

logcat_stop
finish
