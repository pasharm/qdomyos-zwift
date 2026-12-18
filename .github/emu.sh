#!/bin/bash
# Test only (T-990): the top bar keeps the menu button on the left, auto resistance and a new "More options" (⋮)
# button on the right; floating window, chart, map, video and the tile lock move into the "⋮" menu. A toggled item
# is drawn in the accent while its view is on (the classic Menu and the modern UiPopup).
#   head (apk-head): test/t990 = feat/topbar-more-menu (master + the change) + CI trim
#   base (apk-base): test/t990-base = the same master + the same trim
# One job for both sides on the first run (the split mark only after a green full run, qz-ci-build)
# Cases <side><x>:
#   c: classic, home page (fake treadmill) - the bar, the menu open (head: Floating window, Edit tiles), Edit
#      tiles from the menu turns the edit mode on (its notice), the menu again - the item in the accent (frame),
#      off again (head: no grey row left on it); Edit tiles again and Android Back -> still in the app, the item
#      not in the accent; head: no "⋮" on an inner page (the program list)
#   m: modern, home page - head: "More options" on the bar, no Floating window / Unlock tiles buttons; the menu
#      items; Edit tiles -> only Done on the bar (no "More options"); Done -> back; Edit tiles again and
#      Android Back -> the edit mode off. Base: the buttons of master on the bar, Unlock tiles -> Done
#   w: modern, a program with speed and incline targets and an empty .mp4 next to it (chart and video icons of
#      homeform::trainProgramSignals / trainprogram_open_clicked) - head: Chart and Video in the menu, Chart turns
#      the chart on, the menu again: Chart checked and the chart WebView hidden (Q-135); a tap on the place of the
#      chart closes the menu, the WebView back; the same in landscape. Base: the Chart and Video buttons of the bar
#   k: the same program in the classic look (frames; the classic Menu items by label if the dump has them, else by
#      place)
#      Then (head) Video from the menu: the menu again - Video checked (modern), in the accent (classic frame)
#   x: modern at 170 % text - the menu open (frame: the items whole); y: the same in the classic look
#   g: head, modern, a GPX route (Open GPX, the card, Open - homeform::gpx_open_clicked loads it and starts the
#      workout, setMapsVisible): Map in the menu; Map pushes the map page (log "coordinate is valid for map", a
#      WebView, no "⋮" there); Back - the home page, "⋮" again
#   n: head, modern, dark theme (ui_theme_mode=dark), the program: Chart from the menu, the menu again - Chart checked
#      (frame: the accent on the dark menu)
#   l / q: head, home page in landscape, modern / classic: the menu items, Edit tiles -> the edit mode, out again
#   f / z: head, the Android font scale 1.3 (settings system font_scale, ui_text_scale_system=true), modern /
#      classic: the menu open (frame: the items whole); the scale back to 1.0 after the case
#   t: head, modern, API 34+: TalkBack - "More options" by touch, a double tap opens the menu, its items in the
#      tree; Edit tiles by double tap -> Done, no "More options"; Done -> "More options" again
#   d: modern, API 34+, TalkBack, both sides - the Drawer (Main menu) opened 3 times: at which look after the
#      double tap its Settings comes to the tree (tb_time_case); tm / tc (head, modern / classic) - the same for
#      the "⋮" menu and its Floating window
# Not here: the map item in the classic look (the same headerToolbar.loadMaps; the classic GPX list has unnamed rows).
. .github/lib.sh
. .github/qz.sh

CONF_D="app_language=en bluetooth_lastdevice_name=T990 fakedevice_treadmill=true android_documents_folder=true ui_zoom=100"
QZDIR=/sdcard/Documents/QZ
PROG=A1t990
GPX=A1t990route
MORE_RX='^More options$'
# the place of the "⋮" button of the last more_tap (right, bottom), for the classic items by place
MORE_R=0
MORE_B=0

# rec_start <case> / rec_stop <case>: screenrecord of the case into rec/<case>.mp4 for the before/after video of
# the PR (as t826 - one file per case, screenrecord stops by itself at 180 s)
rec_start() {
  mkdir -p rec
  adb shell pkill -INT screenrecord < /dev/null > /dev/null 2>&1
  adb shell rm -f "/sdcard/$1.mp4" < /dev/null > /dev/null 2>&1
  adb shell screenrecord --time-limit 175 "/sdcard/$1.mp4" < /dev/null > /dev/null 2>&1 &
  REC_PID=$!
  emu_sleep 1
}
rec_stop() {
  adb shell pkill -INT screenrecord < /dev/null > /dev/null 2>&1
  wait "$REC_PID" 2>/dev/null
  emu_sleep 2
  adb pull "/sdcard/$1.mp4" "rec/$1.mp4" < /dev/null > /dev/null 2>&1 \
    && say "rec $1: $(wc -c < "rec/$1.mp4") bytes" || near rec "$1: no recording"
}

# put_program: the program of the user in Documents/QZ/training (speed and incline rows - a treadmill chart) and
# an empty <name>.mp4 next to it (trainprogram_open_clicked: the file name less 3 chars + "mp4" exists - the video
# icon), written as the app (uid with the storage group 9997)
put_program() {
  local uid
  uid=$(app_uid)
  [ -n "$uid" ] || proves_nothing "put_program: $PKG not installed"
  printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>' '<rows>' \
    '<row duration="00:05:00" speed="9.5" inclination="1.5"/>' \
    '<row duration="00:05:00" speed="11" inclination="3"/>' '</rows>' > "$PROG.xml"
  : > "$PROG.mp4"
  adb push "$PROG.xml" "/data/local/tmp/$PROG.xml" < /dev/null > /dev/null 2>&1
  adb push "$PROG.mp4" "/data/local/tmp/$PROG.mp4" < /dev/null > /dev/null 2>&1
  adb shell "su $uid,$uid,9997 sh -c 'mkdir -p $QZDIR/training && cp /data/local/tmp/$PROG.xml /data/local/tmp/$PROG.mp4 $QZDIR/training/'" \
    < /dev/null >> "$STEPLOG" 2>&1
  dev_exists "$QZDIR/training/$PROG.xml" || proves_nothing "$PROG.xml not in the training folder"
  dev_exists "$QZDIR/training/$PROG.mp4" || proves_nothing "$PROG.mp4 not in the training folder"
}

# put_gpx: a route of 12 track points (gpx.cpp reads trkpt lat/lon, ele, time) ~55 m apart, 20 s each, in
# Documents/QZ/gpx (GPXList.qml: getWritableAppDir() + 'gpx'), written as the app
put_gpx() {
  local uid i
  uid=$(app_uid)
  [ -n "$uid" ] || proves_nothing "put_gpx: $PKG not installed"
  {
    printf '%s\n' '<?xml version="1.0" encoding="UTF-8"?>' \
      '<gpx version="1.1" creator="t990" xmlns="http://www.topografix.com/GPX/1/1">' '<trk><name>t990</name><trkseg>'
    for i in 0 1 2 3 4 5 6 7 8 9 10 11; do
      printf '<trkpt lat="50.%04d" lon="30.5234"><ele>%d</ele><time>2026-01-01T10:%02d:%02dZ</time></trkpt>\n' \
        $((4500 + i * 5)) $((100 + i)) $((i * 20 / 60)) $((i * 20 % 60))
    done
    printf '%s\n' '</trkseg></trk>' '</gpx>'
  } > "$GPX.gpx"
  adb push "$GPX.gpx" "/data/local/tmp/$GPX.gpx" < /dev/null > /dev/null 2>&1
  adb shell "su $uid,$uid,9997 sh -c 'mkdir -p $QZDIR/gpx && cp /data/local/tmp/$GPX.gpx $QZDIR/gpx/'" \
    < /dev/null >> "$STEPLOG" 2>&1
  dev_exists "$QZDIR/gpx/$GPX.gpx" || proves_nothing "$GPX.gpx not in the gpx folder"
}

# open_program <case> <modern>: the program from the list and Start Workout, back on the home page. Modern cards
# are named; the classic rows have no name - row 1 170 px below the filter field (T-495, t187 open_program)
open_program() {
  local c=$1 x y
  open_drawer '^Open Train Program$' && tap_ui '^Open Train Program$' '^Other folders$' || return 1
  emu_sleep 3
  dump
  if [ "$2" = true ] && find_ui "^$PROG\$"; then
    tap_ui "^$PROG\$" '^Start Workout$' 20 || return 1
  else
    find_ui '^Search \(recursive\)\.\.\.$' || { fail "$c: the filter field not on the screen ($EMU_WHY)"; return 1; }
    set -- $EMU_AT
    x=720
    y=$(( $8 + 170 ))
    say "tap the program row 1 ($PROG) at $x $y"
    adb shell input tap "$x" "$y" < /dev/null > /dev/null 2>&1
    wait_ui '^Start Workout$' 20 || { fail "$c: the preview of $PROG did not open"; shot "$c-0-no-preview" now; return 1; }
  fi
  tap_ui '^Start Workout$' "$HOME_RX" 30 --first || return 1
  emu_sleep 4
  still
}

# more_tap <shot>: the "⋮" button of the bar (head), its place kept; the menu open - frame <shot>
more_tap() {
  dump
  find_ui "$MORE_RX" || { fail "$1: no 'More options' on the bar ($EMU_WHY)"; shot "$1-no-more" now; return 1; }
  set -- "$1" $EMU_AT
  MORE_R=$8
  MORE_B=$9
  say "tap 'More options' at $2 $3"
  adb shell input tap "$2" "$3" < /dev/null > /dev/null 2>&1
  emu_sleep 2
  settle
  shot "$1"
}

# item_tap <shot> <label> <n>: an item of the open menu - by label when the dump has it (modern: AbstractButton
# with Accessible.name in a Popup - such items are in the dump: T-528 run 43714213077, xm-2-menu-1.xml
# "Import from QZ Folder..." as a VirtualChild; check_emu_script menu-item-anchor warns by the classic MenuItem
# of the same text; classic MenuItem: Accessible.name text, not seen in a dump before - T-182, T-550 had
# none), else by place: the item <n> of the shown ones, 112 px + (n-1) * 168 px under the bottom of the button
# (Material Menu: 8 dp padding, 48 dp items, 3.5 px per dp - as T-182 measured 283 px for the second), x 1000 (the
# menu ends 8 dp from the right edge and is 200 dp wide at least: 440 px left of the right of the button - 1000
# upright, as before; in landscape the right edge is further)
item_tap() {
  local s=$1 label=$2 n=$3 x y
  dump
  if find_ui "^$label\$"; then
    set -- $EMU_AT
    x=$1; y=$2
    say "tap item '$label' by label at $x $y"
  else
    x=1000
    [ "$MORE_R" -gt 0 ] && x=$(( MORE_R - 440 ))
    y=$(( MORE_B + 112 + (n - 1) * 168 ))
    near menu "$s: no '$label' in the dump of the menu - by its place $x $y"
  fi
  adb shell input tap "$x" "$y" < /dev/null > /dev/null 2>&1
  emu_sleep 3
}

# checked_told <shot> <label> <want>: the checked state of a menu item in the dump; modern - a check (AbstractButton
# checkable: modelData.toggle, checked: modelData.active - its own, Qt 5.15 writes them over Accessible.*),
# classic - told only (the items of a classic Menu were not in the dumps, T-182, T-550), the frame shows the accent
checked_told() {
  local s=$1 got
  got=$(checked_of "dumps/$s.xml" "^$2\$")
  case $s in
    ?m*|?w*|?x*|?g*|?n*|?l*|?f*)
      if [ "$got" = "$3" ]; then say "check $s: '$2' checked=$got: OK"
      else fail "check $s: '$2' checked='$got', expected $3"; fi ;;
    *) say "~~ $s: '$2' checked='${got:-not in the dump}' (classic: the frame shows the accent)" ;;
  esac
}

# menu_close: a press outside closes the open menu (both are modal with CloseOnPressOutside, the press does not
# reach the page) - not Back: on the home page Back may leave the app (T-424). On the left tiles, not at the
# bottom: the chart under the tiles is a native WebView, Qt does not see a press there and the menu stays open
# (run 48782625532, hw-5-closed)
# (landscape: 200 700, as in workout_case)
menu_close() {
  local y=1250
  [ "$EMU_ROT" = land ] && y=700
  say "tap outside the menu at 200 $y"
  adb shell input tap 200 "$y" < /dev/null > /dev/null 2>&1
  emu_sleep 2
}

# in_dump <shot> <label>: classic - the Menu item in the dump told, not checked (T-182, T-550: none in a dump);
# a frame shows it
in_dump() {
  if uifind "dumps/$1.xml" "^$2\$" --any > /dev/null 2>&1; then
    say "check $1: the menu item '$2' in the dump: OK"
  else
    near menu "$1: the menu item '$2' not in the dump (the classic Menu) - see the frame"
  fi
}

# classic_case <case>: the classic look, home page
classic_case() {
  local c=$1 side=${1%?}
  # shellcheck disable=SC2086
  start_case "$c" $CONF_D ui_modern=false || return 1
  rec_start "$c"
  shot "$c-1-bar"
  if [ "$side" = h ]; then
    expect "$c-1-bar" "$MORE_RX" "the '⋮' button on the bar"
    more_tap "$c-2-menu" || { rec_stop "$c"; return 1; }
    in_dump "$c-2-menu" 'Floating window'
    in_dump "$c-2-menu" 'Edit tiles'
    item_tap "$c-3" 'Edit tiles' 2
    shot "$c-3-unlocked"
    # the notice of the classic lock (popuplockTiles) closes by itself
    emu_sleep 4
    more_tap "$c-4-menu-on" && { checked_told "$c-4-menu-on" 'Edit tiles' true; item_tap "$c-5" 'Edit tiles' 2; }
    emu_sleep 4
    shot "$c-5-locked"
    more_tap "$c-6-menu-off" && { checked_told "$c-6-menu-off" 'Edit tiles' false; menu_close; }
    # Android Back in the classic edit mode: main.qml clicks toolButtonLockTiles, hidden in the classic look
    # now (its action in headerToolbar.toggleLockTiles, which logs "lock tiles toggled <state>"). Outside the edit
    # mode the first Back only shows "Press back again to exit" (main.qml backToExitTimer), so the proof is the log
    local t0
    t0=$(dev_now)
    more_tap "$c-8-menu" && item_tap "$c-8" 'Edit tiles' 2
    if [ "$(lock_n true "$t0")" -ge 1 ]; then say "check $c-8: the edit mode on (log): OK"
    else fail "check $c-8: no 'lock tiles toggled true' after Edit tiles"; fi
    emu_sleep 4
    t0=$(dev_now)
    say "$c: Android Back in the edit mode"
    adb shell input keyevent 4 < /dev/null > /dev/null 2>&1
    emu_sleep 3
    shot "$c-9-back"
    expect "$c-9-back" "$MORE_RX" "after Back: still in the app, the '⋮' on the bar"
    if [ "$(lock_n false "$t0")" -ge 1 ]; then say "check $c-9-back: Back turned the edit mode off (log): OK"
    else fail "check $c-9-back: no 'lock tiles toggled false' after Back"; fi
    # the frame: Edit tiles not in the accent
    more_tap "$c-10-menu-after-back" && { checked_told "$c-10-menu-after-back" 'Edit tiles' false; menu_close; }
    # an inner page (the program list is a WebView page): no "⋮" - its menu would open under the native WebView
    if open_drawer '^Open Train Program$' && tap_ui '^Open Train Program$' '^Other folders$'; then
      emu_sleep 2
      shot "$c-7-inner"
      expect_not "$c-7-inner" "$MORE_RX" "no '⋮' on an inner page"
    fi
  else
    say "before $c: the classic bar of master (buttons without names) - frame $c-1-bar"
  fi
  rec_stop "$c"
}

# modern_case <case>: the modern look, home page, the edit mode of the tiles
modern_case() {
  local c=$1 side=${1%?}
  # shellcheck disable=SC2086
  start_case "$c" $CONF_D ui_modern=true || return 1
  wait_ui '^(Unlock tiles|Edit tiles|More options)$' 30 --first || { fail "$c: no tile lock or '⋮' on the bar: $EMU_WHY"; shot "$c-0-no-bar" now; return 1; }
  settle
  rec_start "$c"
  shot "$c-1-bar"
  if [ "$side" = b ]; then
    expect "$c-1-bar" '^Floating window$' "master: the Floating window button on the bar"
    expect "$c-1-bar" '^Unlock tiles$' "master: the Unlock tiles button on the bar"
    tap_ui '^Unlock tiles$' '^Done$' 15 || { rec_stop "$c"; return 1; }
    settle
    shot "$c-3-unlocked"
    tap_ui '^Done$' '^Unlock tiles$' 15
    settle
    shot "$c-5-locked"
    rec_stop "$c"
    return 0
  fi
  expect "$c-1-bar" "$MORE_RX" "the '⋮' button on the bar"
  expect_not "$c-1-bar" '^Floating window$' "no Floating window button on the bar"
  expect_not "$c-1-bar" '^(Unlock|Edit) tiles$' "no tile lock button on the bar"
  more_tap "$c-2-menu" || { rec_stop "$c"; return 1; }
  expect "$c-2-menu" '^Floating window$' "the menu: Floating window"
  expect "$c-2-menu" '^Edit tiles$' "the menu: Edit tiles"
  expect_not "$c-2-menu" '^Chart$' "no Chart item without a program"
  checked_told "$c-2-menu" 'Edit tiles' false
  item_tap "$c-3" 'Edit tiles' 2
  settle
  shot "$c-3-unlocked"
  expect "$c-3-unlocked" '^Done$' "the edit mode: Done on the bar"
  expect_not "$c-3-unlocked" "$MORE_RX" "the edit mode: no '⋮' on the bar"
  tap_ui '^Done$' "$MORE_RX" 15 || { rec_stop "$c"; return 1; }
  settle
  shot "$c-4-done"
  expect_not "$c-4-done" '^Done$' "after Done: the edit mode off"
  # once more, out by Android Back (main.qml: Back in the edit mode clicks toolButtonLockTiles)
  more_tap "$c-5-menu" && item_tap "$c-5" 'Edit tiles' 2
  wait_ui '^Done$' 10 || { fail "$c: the edit mode not on the second time ($EMU_WHY)"; rec_stop "$c"; return 1; }
  say "$c: Android Back in the edit mode"
  adb shell input keyevent 4 < /dev/null > /dev/null 2>&1
  emu_sleep 3
  settle
  shot "$c-6-back"
  expect "$c-6-back" "$MORE_RX" "after Back: the '⋮' on the bar again"
  expect_not "$c-6-back" '^Done$' "after Back: no Done"
  rec_stop "$c"
}

# workout_case <case> <modern>: the program with chart and video
workout_case() {
  local c=$1 modern=$2 side=${1%?}
  # shellcheck disable=SC2086
  start_case "$c" $CONF_D "ui_modern=$modern" || return 1
  put_program
  open_program "$c" "$modern" || { shot "$c-0-no-program" now; return 1; }
  rec_start "$c"
  shot "$c-1-bar"
  if [ "$side" = b ]; then
    if [ "$modern" = true ]; then
      expect "$c-1-bar" '^Chart$' "master: the Chart button on the bar"
      expect "$c-1-bar" '^Video$' "master: the Video button on the bar"
      if find_ui '^Chart$' --first; then
        set -- $EMU_AT
        say "tap the Chart button at $1 $2"
        adb shell input tap "$1" "$2" < /dev/null > /dev/null 2>&1
      fi
    else
      say "before $c: the classic bar of master with the chart and video icons - frame $c-1-bar"
      # the chart icon by place (no name in the classic bar of master): the third button from the right,
      # [935,84][1102,251] in bk-1-bar.xml of run 48775896722 (auto resistance, lock, chart) - the before
      # half of the video, as the head taps Chart in the menu
      say "tap the classic chart icon at 1018 167"
      adb shell input tap 1018 167 < /dev/null > /dev/null 2>&1
    fi
    emu_sleep 3
    shot "$c-3-chart"
    rec_stop "$c"
    return 0
  fi
  expect_not "$c-1-bar" '^Chart$' "no Chart button on the bar"
  expect_not "$c-1-bar" '^Video$' "no Video button on the bar"
  more_tap "$c-2-menu" || { rec_stop "$c"; return 1; }
  if [ "$modern" = true ]; then
    expect "$c-2-menu" '^Chart$' "the menu: Chart"
    expect "$c-2-menu" '^Video$' "the menu: Video"
    expect "$c-2-menu" '^Floating window$' "the menu: Floating window"
    expect "$c-2-menu" '^Edit tiles$' "the menu: Edit tiles"
    checked_told "$c-2-menu" 'Chart' false
  else
    in_dump "$c-2-menu" 'Chart'
    in_dump "$c-2-menu" 'Video'
  fi
  # the items: Floating window 1, Chart 2, Video 3, Edit tiles 4
  item_tap "$c-3" 'Chart' 2
  emu_sleep 3
  shot "$c-3-chart"
  webview_n "$c-3-chart" 1 "the chart WebView shown"
  more_tap "$c-4-menu-on" && checked_told "$c-4-menu-on" 'Chart' true
  # Q-135: the chart WebView hidden while the menu is open (ChartFooterInnerJS, as for the drawer) - so a tap
  # on the place of the chart reaches Qt and closes the menu (on 3c00d5187 it stayed: run 48782625532)
  webview_n "$c-4-menu-on" 0 "the menu open: the chart WebView hidden"
  say "tap on the place of the chart at 720 2200"
  adb shell input tap 720 2200 < /dev/null > /dev/null 2>&1
  emu_sleep 2
  shot "$c-5-closed"
  [ "$modern" = true ] && expect_not "$c-5-closed" '^Edit tiles$' "a tap on the chart closed the menu"
  webview_n "$c-5-closed" 1 "the menu closed: the chart WebView back"
  # landscape: the menu is as tall as the chart starts - hidden, the chart cannot cover its items
  if rotate land "$c"; then
    more_tap "$c-6-land-menu" && {
      webview_n "$c-6-land-menu" 0 "landscape, the menu open: the chart WebView hidden"
      [ "$modern" = true ] && expect "$c-6-land-menu" '^Edit tiles$' "landscape: the last item on the screen"
      say "tap outside the menu at 200 700"
      adb shell input tap 200 700 < /dev/null > /dev/null 2>&1
      emu_sleep 2
      shot "$c-7-land-closed"
      webview_n "$c-7-land-closed" 1 "landscape, the menu closed: the chart WebView back"
    }
    rotate port "$c"
  fi
  rec_stop "$c"
  # Video from the menu (headerToolbar.loadVideo: rootItem.videoVisible on - the empty .mp4 plays nothing, the item
  # is checked); the items: Floating window 1, Chart 2, Video 3, Edit tiles 4
  more_tap "$c-8-menu" || return 1
  item_tap "$c-8" 'Video' 3
  emu_sleep 3
  shot "$c-8-video"
  more_tap "$c-9-menu-video" && { checked_told "$c-9-menu-video" 'Video' true; menu_close; }
}

# dev_now: the time of the emulator in the form of logcat -T; lock_n <true|false> <since>: the "lock tiles toggled
# <state>" lines of headerToolbar.toggleLockTiles in the log since then (not a count of the whole buffer: it
# wraps in a long run and old lines drop out)
dev_now() {
  adb shell "date '+%m-%d %H:%M:%S.000'" < /dev/null 2>/dev/null | tr -d '\r'
}
lock_n() {
  adb logcat -d -v threadtime -T "$2" < /dev/null 2>/dev/null | grep -c "lock tiles toggled $1"
}

# webview_n <shot> <0|1> <what>: the native WebView of the chart footer in the dump of that frame (uiautomator
# lists android.webkit.WebView while it is shown: hw-4-menu-on.xml of run 48881753090 had it under the open menu)
webview_n() {
  local n
  # no dump or not the app on top (a crash, the launcher) has no WebView either: not a proof of 0
  app_frame "$1" "$3" || return 1
  n=$(grep -c 'class="android.webkit.WebView"' "dumps/$1.xml" 2>/dev/null)
  n=${n:-0}
  if { [ "$2" = 0 ] && [ "$n" = 0 ]; } || { [ "$2" = 1 ] && [ "$n" -ge 1 ]; }; then
    say "check $1: $3: OK"
  else
    fail "check $1: $3: $n WebView nodes in the dump"
  fi
}

# menu_items <shot> <modern> <what>: the two items of the home page menu - on the screen (modern), in the dump
# (classic: told, the frame shows them)
menu_items() {
  if [ "$2" = true ]; then
    expect "$1" '^Floating window$' "$3: the menu item Floating window on the screen"
    expect "$1" '^Edit tiles$' "$3: the menu item Edit tiles on the screen"
  else
    in_dump "$1" 'Floating window'
    in_dump "$1" 'Edit tiles'
  fi
}

# big_case <case> [modern true|false]: 170 % text, the menu open
big_case() {
  local c=$1 modern=${2:-true} side=${1%?}
  # shellcheck disable=SC2086
  start_case "$c" $CONF_D "ui_modern=$modern" ui_text_scale=170 ui_text_scale_system=false || return 1
  wait_ui '^(Unlock tiles|Edit tiles|More options)$' 30 --first || { fail "$c: no tile lock or '⋮' on the bar: $EMU_WHY"; shot "$c-0-no-bar" now; return 1; }
  settle
  shot "$c-1-bar"
  [ "$side" = h ] || return 0
  more_tap "$c-2-menu" || return 1
  menu_items "$c-2-menu" "$modern" '170 %'
  menu_close
}

# font_case <case> <modern>: the Android font scale 1.3 (main.qml textScale follows the system text size with
# ui_text_scale_system, capped at 1.5), the menu open; the scale back to 1.0 whatever the case did
font_case() {
  local rc
  adb shell settings put system font_scale 1.3 < /dev/null > /dev/null 2>&1
  say "font_scale: $(adb shell settings get system font_scale < /dev/null 2>/dev/null | tr -d '\r')"
  font_case_run "$@"
  rc=$?
  adb shell settings put system font_scale 1.0 < /dev/null > /dev/null 2>&1
  return $rc
}
font_case_run() {
  local c=$1 modern=$2
  # shellcheck disable=SC2086
  start_case "$c" $CONF_D "ui_modern=$modern" ui_text_scale_system=true || return 1
  wait_ui "$MORE_RX" 30 || { fail "$c: no '⋮' on the bar: $EMU_WHY"; shot "$c-0-no-more" now; return 1; }
  settle
  shot "$c-1-bar"
  more_tap "$c-2-menu" || return 1
  menu_items "$c-2-menu" "$modern" 'font scale 1.3'
  menu_close
}

# land_case <case> <modern>: the home page in landscape - the menu items, Edit tiles -> the edit mode, out again
land_case() {
  local c=$1 modern=$2
  # shellcheck disable=SC2086
  start_case "$c" $CONF_D "ui_modern=$modern" || return 1
  rotate land "$c" || return 1
  wait_ui "$MORE_RX" 30 || { fail "$c: no '⋮' on the bar in landscape: $EMU_WHY"; shot "$c-0-no-more" now; rotate port "$c"; return 1; }
  settle
  shot "$c-1-bar"
  more_tap "$c-2-menu" || { rotate port "$c"; return 1; }
  menu_items "$c-2-menu" "$modern" landscape
  item_tap "$c-3" 'Edit tiles' 2
  settle
  shot "$c-3-edit"
  if [ "$modern" = true ]; then
    expect "$c-3-edit" '^Done$' "landscape, the edit mode: Done on the bar"
    expect_not "$c-3-edit" "$MORE_RX" "landscape, the edit mode: no '⋮' on the bar"
    tap_ui '^Done$' "$MORE_RX" 15
    settle
    shot "$c-4-done"
    expect_not "$c-4-done" '^Done$' "landscape, after Done: the edit mode off"
  else
    # the classic notice of the edit mode closes by itself; the item in the accent (frame), off again
    emu_sleep 4
    more_tap "$c-4-menu-on" && { checked_told "$c-4-menu-on" 'Edit tiles' true; item_tap "$c-5" 'Edit tiles' 2; }
    emu_sleep 4
    shot "$c-5-locked"
  fi
  rotate port "$c"
}

# night_case <case>: modern, dark theme, the program - Chart from the menu, the menu again (Chart checked, frame)
night_case() {
  local c=$1
  # shellcheck disable=SC2086
  start_case "$c" $CONF_D ui_modern=true ui_theme_mode=dark || return 1
  put_program
  open_program "$c" true || { shot "$c-0-no-program" now; return 1; }
  shot "$c-1-bar"
  more_tap "$c-2-menu" || return 1
  expect "$c-2-menu" '^Chart$' "dark: the menu item Chart"
  item_tap "$c-3" 'Chart' 2
  emu_sleep 3
  shot "$c-3-chart"
  more_tap "$c-4-menu-on" && { checked_told "$c-4-menu-on" 'Chart' true; menu_close; }
}

# log_n <text> <since>: the log lines with that text since then (dev_now)
log_n() {
  adb logcat -d -v threadtime -T "$2" < /dev/null 2>/dev/null | grep -c -F "$1"
}

# gpx_case <case>: modern, a GPX route - Map in the menu, the map page from it, Back home
gpx_case() {
  local c=$1 t0
  # shellcheck disable=SC2086
  # continuous_moving: the fake treadmill stands at 0 and trainprogram::scheduler returns before its first tick
  # (the one that emits changeGeoPosition) at zero speed without it - no position, "coordinate is NOT valid"
  # shellcheck disable=SC2086
  start_case "$c" $CONF_D ui_modern=true continuous_moving=true || return 1
  put_gpx
  open_drawer '^Open GPX$' && tap_ui '^Open GPX$' '^Other folders$' || { shot "$c-0-no-list" now; return 1; }
  emu_sleep 3
  dump
  t0=$(dev_now)
  # the modern list makes its first file current by itself (no currentIndex: -1; dumps of t537
  # hm-gpxl-1-rest.xml have Open before any tap), else a tap on the card selects it; Open loads the route and
  # main.qml (drawerAction "opengpx") pops the list - the home page
  if ! find_ui '^Open$'; then
    tap_ui "^$GPX\$" '^Open$' 20 || { shot "$c-0-no-route" now; return 1; }
  fi
  tap_ui '^Open$' "$MORE_RX" 20 || { shot "$c-0-not-loaded" now; return 1; }
  shot "$c-1-loaded"
  if [ "$(log_n gpx_open_clicked "$t0")" -ge 1 ]; then say "check $c-1-loaded: the route loaded (log gpx_open_clicked): OK"
  else fail "check $c-1-loaded: no gpx_open_clicked after Open"; return 1; fi
  # the workout started by the route (trainprogram_autostart_requested): its first position comes with a tick
  emu_sleep 8
  shot "$c-2-home"
  more_tap "$c-3-menu" || return 1
  expect "$c-3-menu" '^Map$' "the route loaded: the menu item Map"
  t0=$(dev_now)
  item_tap "$c-4" 'Map' 3
  emu_sleep 6
  shot "$c-4-map"
  if [ "$(log_n 'coordinate is valid for map' "$t0")" -ge 1 ]; then say "check $c-4-map: Map ran loadMaps with a position (log): OK"
  else fail "check $c-4-map: no 'coordinate is valid for map' after Map ($(log_n 'coordinate is NOT valid' "$t0") NOT valid)"; fi
  expect_not "$c-4-map" "$MORE_RX" "the map page: no '⋮' (an inner page)"
  webview_n "$c-4-map" 1 "the map page: its WebView"
  # the Back arrow of the bar, not KEYCODE_BACK (qz.sh back_to, T-424)
  back_to "$MORE_RX" 20 || fail "$c: no '⋮' after Back from the map ($EMU_WHY)"
  shot "$c-5-home"
}

# talkback_case <case> (API 34+, the image with Google TalkBack): no uiautomator dump between tb_on and tb_off -
# only the driver (as t800)
talkback_case() {
  local c=$1 i
  if [ "${EMU_API:-35}" -lt 34 ]; then
    say "$c: skipped on API ${EMU_API}: the driver injects TalkBack gestures from API 34"
    return 0
  fi
  # shellcheck disable=SC2086
  start_case "$c" $CONF_D ui_modern=true || return 1
  wait_ui "$MORE_RX" 30 || { fail "$c: no '⋮' on the bar: $EMU_WHY"; shot "$c-0-no-more" now; return 1; }
  settle
  shot "$c-0-home"
  a11y_build || { fail "$c: no A11yDriver"; return 1; }
  mkdir -p tbshots
  tb_on
  for i in 1 2 3 4; do
    drv "$c-wait$i" --keep 'sleep:3000' 'find:More options'
    grep -a -q "^find:More options: '" "drv/$c-wait$i.txt" && break
    near tree "$c: 'More options' not in the TalkBack tree, look $i"
  done
  local t0 f="$c-open" look=0
  t0=$(date +%s)
  drv "$c-open" --keep 'touch:More options' 'dtap:More options' 'sleep:2000' 'find:Floating window' 'find:Edit tiles' \
    'find:More options'
  tb_check "^touch:More options: focused 'More options'" "$c-open" "the '⋮' button found by touch and named"
  # Run 48782625532: 3 s after the double tap neither the items nor '⋮' were in the TalkBack tree, ~8 s later
  # they were - how long it takes: looks again (each drv ends with emu_sleep 2), seconds by the clock from the
  # start of the drv with the double tap (its touch included)
  while ! grep -a -q "^find:Floating window: '" "drv/$f.txt" && [ "$look" -lt 6 ]; do
    look=$((look + 1))
    f="$c-menu$look"
    drv "$f" --keep 'sleep:2000' 'find:Floating window' 'find:Edit tiles' 'find:More options'
  done
  if ! grep -a -q "^find:Floating window: '" "drv/$f.txt"; then
    fail "$c: the menu items not in the TalkBack tree $(( $(date +%s) - t0 )) s after the double tap ($look looks more)"
  elif [ "$look" -eq 0 ]; then
    say "check $c: the menu items in the TalkBack tree at the first look: OK"
  else
    fail "$c: the menu items came to the TalkBack tree only at look $look more, by $(( $(date +%s) - t0 )) s from the double tap"
  fi
  tb_check "^find:Floating window: 'Floating window'" "$f" 'a double tap opened the menu: Floating window'
  tb_check "^find:Edit tiles: 'Edit tiles'" "$f" 'the menu: Edit tiles'
  drv "$c-lock" --keep 'touch:Edit tiles' 'dtap:Edit tiles' 'sleep:3000' 'find:Done' 'find:More options'
  tb_check "^touch:Edit tiles: focused 'Edit tiles'" "$c-lock" 'the menu item found by touch'
  tb_check "^find:Done: 'Done'" "$c-lock" 'a double tap on the item opened the edit mode: Done'
  tb_check "^find:More options: NOT FOUND" "$c-lock" "the edit mode: no '⋮'"
  drv "$c-done" --keep 'touch:Done' 'dtap:Done' 'sleep:3000' 'find:More options' 'find:Done'
  tb_check "^touch:Done: focused 'Done'" "$c-done" 'Done found by touch'
  tb_check "^find:More options: 'More options'" "$c-done" "a double tap on Done: the '⋮' back"
  tb_check "^find:Done: NOT FOUND" "$c-done" 'no Done after it'
  adb pull /data/local/tmp/tbshots "tbshots/$c" < /dev/null >> "$STEPLOG" 2>&1
  tb_off
  emu_sleep 3
  shot "$c-9-end"
}

# tb_time_case <case> <modern true|false> <opener> <item> (API 34+, TalkBack): how soon a popup's item comes to
# the TalkBack tree after a double tap on its opener, 3 times, each the first popup after a start of QZ under TalkBack and 20 s. One drv per time: <opener> by touch, a double tap
# (the dtap step listens 2.5 s itself), then 20 x (find:<item>, sleep:500) - look n is ~2.5 + 0.5 (n - 1) s after
# the double tap plus the finds before it. The same steps for the Drawer of master (side b), the same Drawer on
# the head and the new "⋮" menu (classic Menu, modern UiPopup) - run 48789189029: 4.5 s after the double tap on
# "⋮" the window of QZ had no node at all, ~8 s later the items were there; is that any Qt popup or the change?
# Measures: the looks are said ("measure ..."); only a missing opener, a refused double tap or an item that never
# came fail
tb_time_case() {
  local c=$1 modern=$2 opener=$3 item=$4 r i k f
  if [ "${EMU_API:-35}" -lt 34 ]; then
    say "$c: skipped on API ${EMU_API}: the driver injects TalkBack gestures from API 34"
    return 0
  fi
  # shellcheck disable=SC2086
  start_case "$c" $CONF_D "ui_modern=$modern" || return 1
  wait_ui "^$opener\$" 30 || { fail "$c: no '$opener' on the bar: $EMU_WHY"; shot "$c-0-no-opener" now; return 1; }
  settle
  shot "$c-0-home"
  a11y_build || { fail "$c: no A11yDriver"; return 1; }
  mkdir -p tbshots
  tb_on
  for r in 1 2 3; do
    f="$c-r$r"
    # each time the first popup after a start under TalkBack (all 3 alike): not Back to close it (on the home page
    # Back may leave the app, T-424), no uiautomator dump under TalkBack - so QZ again, its opener waited for by
    # the driver, then 20 s for the home page to settle
    adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
    emu_sleep 2
    adb shell am start -W -n "$PKG/$PKG.CustomQtActivity" < /dev/null >> "$STEPLOG" 2>&1
    k=""
    for i in 1 2 3 4 5 6; do
      drv "$f-wait$i" --keep 'sleep:3000' "find:$opener"
      grep -a -q "^find:$opener: '" "drv/$f-wait$i.txt" && { k=found; break; }
      near tree "$f: '$opener' not in the TalkBack tree, look $i"
    done
    if [ -z "$k" ]; then
      fail "$f: '$opener' not in the TalkBack tree after the start"
      continue
    fi
    emu_sleep 20
    # mark:<f>-look<n> - Log.i with the time in the logcat (dtap logs too): the real times, the find walk included
    set -- "touch:$opener" "dtap:$opener"
    for i in $(seq 1 20); do
      set -- "$@" "mark:$f-look$i" "find:$item"
      # TEMP-LOG: T-990 the whole tree as the driver sees it (visible= of the menu items) at looks 1 and 20
      { [ "$i" = 1 ] || [ "$i" = 20 ]; } && set -- "$@" 'list'
      set -- "$@" 'sleep:500'
    done
    drv "$f" --keep "$@"
    if grep -a -q "^dtap:$opener: NOT FOCUSED" "drv/$f.txt" || ! grep -a -q "^dtap:$opener: said" "drv/$f.txt"; then
      fail "$f: no double tap on '$opener' (drv/$f.txt)"
      continue
    fi
    # the result lines of the finds only (a NOT FOUND adds "active window" and "windows" lines)
    # (NO ROOT - no root of the active window at that look - is a look too)
    k=$(grep -a -E "^find:$item: ('|NOT FOUND|NO ROOT)" "drv/$f.txt" | grep -a -n -m1 "^find:$item: '" | cut -d: -f1)
    if [ -z "$k" ]; then
      fail "$f: '$item' not in the TalkBack tree in 20 looks"
    else
      # the look number compares; ms - a floor (the finds take time too), the real times - the marks in the logcat
      say "measure $f: '$item' in the TalkBack tree at look $k of 20 (>= $(( 2500 + 500 * (k - 1) )) ms after the double tap)"
      say "check $f: '$item' came to the TalkBack tree after the double tap on '$opener': OK"
    fi
  done
  adb pull /data/local/tmp/tbshots "tbshots/$c" < /dev/null >> "$STEPLOG" 2>&1
  tb_off
  emu_sleep 3
  shot "$c-9-end"
}

emu_init
# adbd as root before the log on the API of the TalkBack case: adb root in tb_on restarts adbd and the logcat
# would die with it; when adbd is root already, tb_on's adb root restarts nothing (as t800)
if [ "${EMU_API:-35}" -ge 34 ]; then
  adb root >> "$STEPLOG" 2>&1
  timeout 120 adb wait-for-device < /dev/null >> "$STEPLOG" 2>&1 || near adb "wait-for-device after adb root: no device in 120 s"
  emu_sleep 3
fi
logcat_start
for side in b h; do
  if [ "$side" = b ]; then apk=apk-base/android-debug.apk; else apk=apk-head/android-debug.apk; fi
  side_on "$side" "$apk" || continue
  say "== $side: start"
  install_apk "$apk"
  classic_case "${side}c"
  modern_case "${side}m"
  workout_case "${side}w" true
  workout_case "${side}k" false
  big_case "${side}x"
  if [ "$side" = h ]; then
    big_case hy false
    gpx_case hg
    night_case hn
    land_case hl true
    land_case hq false
    font_case hf true
    font_case hz false
  fi
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
  [ "$side" = h ] && talkback_case ht
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
  tb_time_case "${side}d" true 'Main menu' Settings
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
  if [ "$side" = h ]; then
    tb_time_case htm true 'More options' 'Floating window'
    adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
    tb_time_case htc false 'More options' 'Floating window'
    adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
  fi
done
logcat_stop
finish
