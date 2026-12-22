#!/bin/bash
# emu-split: sides
# Test only (T-1109): the elevation profile and the workout metrics over the map page, 2D and 3D.
# Base (b): origin/master - the 2D map has nothing over it, the 3D map a draggable green box with the metrics and a
# chart of 300 m. Head (h): the PR - on both maps the profile of the whole GPX with the current place, the metrics
# with icons, and a button for each (map-panels.js); the metrics are hidden at first on the 2D map, shown on 3D.
# The sides are not compared here: each says what it shows, frames side by side after the run.
# Cases (each: menu -> Open GPX -> Box Hill, started, "More options" -> Map):
#   <side>m2 - modern look, light, 2D: head - both buttons, the profile (its "0.0 / 16.8 km"), no metrics; the
#     metrics button - "Cadence:"; landscape with both; portrait, the profile button - no profile;
#     base - neither button;
#   <side>m3 - modern look, dark, 3D: head - both buttons, the profile and the metrics at once; the metrics
#     button - no metrics; base - no buttons;
#   <side>c2 - classic look, 2D: as m2 without landscape. The rows of the classic GPX list are not in the dump: Box
#     Hill by its place.
# Every case: the scripts of the map page say no "Uncaught" in the log (head - red, base - a note), and they did log
# something (main_ws_manager.js, about once a second) - else "no error" proves nothing.
# Not here: the place moving along the profile (the fake bike stands) - the phone; the look by sizes - the stand.
. .github/lib.sh
. .github/qz.sh

QZDIR=/sdcard/Documents/QZ
ROUTE='Box Hill'
# an old WebView (Chromium 52) puts the title after the name
B_PROFILE='^Elevation profile( Elevation profile)?$'
B_METRICS='^Workout metrics( Workout metrics)?$'
B_ZOOM='^\+( Zoom in)?$'
# ridden / whole length of the route, the first line of the profile: Box Hill is 16.8 km
T_PROFILE='^[0-9.]+ / 16\.8 km$'
T_METRICS='^Cadence:.*$'

# wipe_files: Documents/QZ of the previous side removed by the app uid while it is installed - files of an
# uninstalled app belong to another uid and bring the "previous installation" box on the GPX page (T-514,
# run 43015224696; from test/t529-emu)
wipe_files() {
  local uid
  uid=$(app_uid)
  if [ -n "$uid" ]; then
    adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
    adb shell "su $uid,$uid,9997 sh -c 'rm -rf $QZDIR'" < /dev/null >> "$STEPLOG" 2>&1
  fi
  adb uninstall "$PKG" < /dev/null > /dev/null 2>&1
}

# the restore question on the GPX page of a fresh install answered No (from test/t529-emu)
QUESTION_RX='(?s).*previous installation.*'
no_restore() {
  if ! wait_ui "$QUESTION_RX" 9 --any; then
    say "$1: no restore question on the GPX page"
    return 0
  fi
  if ! find_ui '^&?No$'; then
    fail "$1: the restore question without a No ($EMU_WHY)"
    return 1
  fi
  set -- "$1" $EMU_AT
  say "restore question: No at $2 $3"
  adb shell input tap "$2" "$3" < /dev/null > /dev/null 2>&1
  wait_gone "$QUESTION_RX" 15 || { fail "$1: the restore question still there after No"; return 1; }
}

log_lines() { wc -l < full_logcat.txt | tr -d ' '; }

# gpx_run <case>: menu -> Open GPX -> Box Hill, started, then the first ticks of the program
gpx_run() {
  local c=$1
  say "== $c: GPX"
  if [ "$LOOK" = modern ]; then
    open_drawer '^Open GPX$' && tap_ui '^Open GPX$' "^$ROUTE\$" 60 && no_restore "$c" || return 1
    shot "$c-1-gpx"
    tap_ui '^Open$' '^More options$' 30 || return 1
  else
    open_drawer '^Open GPX$' && tap_ui '^Open GPX$' '^Other folders$' 60 && no_restore "$c" || return 1
    shot "$c-1-gpx"
    # Box Hill, the first row of the classic list: 76 dp, 138 dp (6T of T-634, after-classic-3load.png), 3.5 px per dp
    adb shell input tap 267 485 < /dev/null > /dev/null 2>&1
    emu_sleep 4
    shot "$c-1-loaded"
    # "Program has been loaded correctly" closes at a tap outside of it
    adb shell input tap 720 2100 < /dev/null > /dev/null 2>&1
    wait_ui '^More options$' 30 || { fail "$c: the home page not shown after the GPX ($EMU_WHY)"; return 1; }
  fi
  # a GPX opened during a running session is not started; Pause then Start starts it (ios_t604.py, T-604)
  tap_ui '^Pause$' '^Start$' && tap_ui '^Start$' '^Pause$' || return 1
  emu_sleep 15
}

# map_open <case> <page folder> <from line>: "More options" -> Map; the page asked for from the QZ web server
map_open() {
  local c=$1 page=$2 from=$3 i
  tap_ui '^More options$' '^Map$' 20 || return 1
  # no landing by a control: the page is told by the request below
  find_ui '^Map$' || { fail "$c: no Map in the menu ($EMU_WHY)"; return 1; }
  adb shell input tap $(echo "$EMU_AT" | cut -d' ' -f1,2) < /dev/null > /dev/null 2>&1
  for i in $(seq 1 40); do
    if tail -n +"$from" full_logcat.txt | grep -a -q -F "\"Path\" \"$page/maps.htm\""; then
      say "check $c-map: $page/maps.htm requested: OK"
      # the tiles, the GPX and the first metrics
      emu_sleep 25
      return 0
    fi
    emu_sleep 1
  done
  shot "$c-no-map" now
  fail "check $c-map: no request of $page/maps.htm in 40 s"
  return 1
}

# the terrain of Cesium refused without a key (the builds of the fork have none): the same line on both sides,
# 50 times in the log of the 6T (T-634, log-after-3d.txt). An error of the panels has a type: "... TypeError: ..."
KNOWN_3D='"Uncaught \(in promise\) \[object Object\]", source: http://localhost:[0-9]+/googlemaps/maps\.htm'
# scripts_ok <case> <from line>: no uncaught error in the scripts of the map page, and the page did log
scripts_ok() {
  local c=$1 from=$2 lines errors known
  tail -n +"$from" full_logcat.txt | grep -a -E 'localhost:[0-9]+/(googlemaps|maps2d)/' | grep -a -v '"Path"' > .map_log
  known=$(grep -a -c -E "$KNOWN_3D" .map_log)
  if [ "$known" != 0 ]; then
    say "$c: $known lines of the refused Cesium terrain left out"
    grep -a -v -E "$KNOWN_3D" .map_log > .map_log2
    mv .map_log2 .map_log
  fi
  lines=$(wc -l < .map_log | tr -d ' ')
  if [ "$lines" = 0 ]; then
    fail "check $c-scripts: the map page logged nothing - no error proves nothing"
    return 1
  fi
  errors=$(grep -a -c -E 'Uncaught|TypeError|ReferenceError|SyntaxError' .map_log)
  grep -a -E 'Uncaught|TypeError|ReferenceError|SyntaxError' .map_log | sed 's/^.*CONSOLE/CONSOLE/' | cut -c1-300 \
    | sort | uniq -c | head -8 >> "$STEPLOG"
  if [ "$errors" = 0 ]; then
    say "check $c-scripts: $lines lines of the map page, 0 errors: OK"
  elif [ "$SIDE" = b ]; then
    near base-errors "$c: $errors of $lines lines of the map page are errors on the base"
  else
    fail "check $c-scripts: $errors of $lines lines of the map page are errors"
  fi
}

# no_buttons <shot> <regex>: the base - the page is in the dump (a control of the map), the buttons are not
no_buttons() {
  expect "$1" "$2" "the map page in the dump"
  expect_not "$1" "$B_PROFILE" "no profile button on the base"
  expect_not "$1" "$B_METRICS" "no metrics button on the base"
}

# map2d <case> <look> <theme>
map2d() {
  local c=$1 from
  LOOK=$2
  if [ "$LOOK" = modern ]; then
    start_case "$c" ui_modern=true ui_theme_mode="$3" maps_type=2D applewatch_fakedevice=true \
      bluetooth_lastdevice_name=TestBike continuous_moving=true || return 1
  else
    start_case "$c" ui_modern=false maps_type=2D applewatch_fakedevice=true \
      bluetooth_lastdevice_name=TestBike continuous_moving=true || return 1
  fi
  gpx_run "$c" || return 1
  from=$(log_lines)
  map_open "$c" maps2d "$from" || return 1
  # the tree of the page may come later than its picture (T-665); the verdict is by expect below
  if [ "$SIDE" = b ]; then wait_ui "$B_ZOOM" 30 --first; else wait_ui "$B_METRICS" 30 --first; fi
  shot "$c-2-map"
  if [ "$SIDE" = b ]; then
    # the zoom button of OpenLayers
    no_buttons "$c-2-map" "$B_ZOOM"
  else
    expect "$c-2-map" "$B_PROFILE" "the profile button"
    expect "$c-2-map" "$B_METRICS" "the metrics button"
    expect "$c-2-map" "$T_PROFILE" "the profile shown at first"
    expect_not "$c-2-map" "$T_METRICS" "the metrics hidden at first on the 2D map"
    if tap_ui "$B_METRICS" "$T_METRICS" 20; then
      emu_sleep 3
      shot "$c-3-both"
      expect "$c-3-both" "$T_METRICS" "the metrics after their button"
      expect "$c-3-both" "$T_PROFILE" "the profile next to the metrics"
      if [ "$LOOK" = modern ]; then
        rotate land "$c"
        emu_sleep 6
        wait_ui "$T_METRICS" 30 --first
        shot "$c-4-land"
        expect "$c-4-land" "$T_METRICS" "the metrics in landscape"
        expect "$c-4-land" "$T_PROFILE" "the profile in landscape"
        rotate port "$c"
        emu_sleep 4
      fi
      if tap_ui "$B_PROFILE" "$B_METRICS" 20; then
        emu_sleep 2
        shot "$c-5-metrics-only"
        expect "$c-5-metrics-only" "$T_METRICS" "the metrics stay"
        expect_not "$c-5-metrics-only" "$T_PROFILE" "the profile hidden by its button"
        # both hidden, then each shown again: WebView 99-135 lost what a button brings back (run 51143543620)
        if tap_ui "$B_METRICS" "$B_PROFILE" 20; then
          emu_sleep 2
          shot "$c-6-none"
          expect "$c-6-none" "$B_METRICS" "the metrics button with both panels hidden"
          expect_not "$c-6-none" "$T_METRICS" "the metrics hidden by their button"
          expect_not "$c-6-none" "$T_PROFILE" "the profile still hidden"
          if tap_ui "$B_METRICS" "$T_METRICS" 20; then
            shot "$c-7-metrics-again"
            expect "$c-7-metrics-again" "$T_METRICS" "the metrics shown with nothing next to them"
            expect_not "$c-7-metrics-again" "$T_PROFILE" "the profile still hidden after the metrics"
          fi
          if tap_ui "$B_PROFILE" "$T_PROFILE" 20; then
            shot "$c-8-both-again"
            expect "$c-8-both-again" "$T_PROFILE" "the profile shown again"
            expect "$c-8-both-again" "$T_METRICS" "the metrics next to it"
          fi
        fi
      fi
    fi
  fi
  scripts_ok "$c" "$from"
  back_to '^More options$' 20
  return 0
}

# map3d <case> <theme>: modern look
map3d() {
  local c=$1 from
  LOOK=modern
  start_case "$c" ui_modern=true ui_theme_mode="$2" maps_type=3D applewatch_fakedevice=true \
    bluetooth_lastdevice_name=TestBike continuous_moving=true || return 1
  gpx_run "$c" || return 1
  from=$(log_lines)
  map_open "$c" googlemaps "$from" || return 1
  if [ "$SIDE" = b ]; then wait_ui '^View Home$' 30 --first; else wait_ui "$B_METRICS" 30 --first; fi
  shot "$c-2-map"
  if [ "$SIDE" = b ]; then
    # the home button of Cesium
    no_buttons "$c-2-map" '^View Home$'
  else
    expect "$c-2-map" "$B_PROFILE" "the profile button"
    expect "$c-2-map" "$B_METRICS" "the metrics button"
    expect "$c-2-map" "$T_PROFILE" "the profile shown at first"
    expect "$c-2-map" "$T_METRICS" "the metrics shown at first on the 3D map"
    if tap_ui "$B_METRICS" "$B_PROFILE" 20; then
      emu_sleep 2
      shot "$c-3-profile-only"
      expect "$c-3-profile-only" "$T_PROFILE" "the profile stays"
      expect_not "$c-3-profile-only" "$T_METRICS" "the metrics hidden by their button"
      if tap_ui "$B_METRICS" "$T_METRICS" 20; then
        shot "$c-4-both-again"
        expect "$c-4-both-again" "$T_METRICS" "the metrics shown again"
        expect "$c-4-both-again" "$T_PROFILE" "the profile next to them"
      fi
    fi
  fi
  scripts_ok "$c" "$from"
  back_to '^More options$' 20
  return 0
}

# --- probe2d: only by its name in `cases` (hp2) - why the metrics panel shown by its button is not in the dump of
# API 35 (runs 51120839643, 51137192637), and what brings it back. No verdict: each step says what it saw.
# run 51143543620 and the source of Chromium: WebView 99-135 caches a node with the list of its children and drops
# it when a child is deleted or the name of the node changes, not when a child is added. Here three ways to drop it
# from the page, each after a control look where the metrics must be missing.
# probe_look <label>: both panels in the dump, after 5 s and again after 10 s more
probe_look() {
  local i m p b
  for i in 1 2; do
    if [ $i = 1 ]; then emu_sleep 5; else emu_sleep 10; fi
    shot "hp2-$1-$i"
    if [ -s "dumps/hp2-$1-$i.xml" ]; then
      m=$(uifind "dumps/hp2-$1-$i.xml" --count "$T_METRICS")
      p=$(uifind "dumps/hp2-$1-$i.xml" --count "$T_PROFILE")
      # the button is there in every step: 0 - the page itself is not in the dump, the step says nothing
      b=$(uifind "dumps/hp2-$1-$i.xml" --count "$B_METRICS")
      say "probe $1 look $i: metrics $m, profile $p, button $b"
    else
      say "probe $1 look $i: no dump"
    fi
  done
}

# probe_tap <regex>: a tap on the button of a panel, without a landing
probe_tap() {
  if ! wait_ui "$1" 20 --first; then fail "probe: no button '$1' ($EMU_WHY)"; return 1; fi
  adb shell input tap $(echo "$EMU_AT" | cut -d' ' -f1,2) < /dev/null > /dev/null 2>&1
}

# probe_js <label> <expression>
probe_js() {
  printf '%s' "$2" > .probe.js
  say "probe $1: $("$EMU_PY" .github/ax_probe.py eval .probe.js 2>&1 | tail -1)"
}

probe2d() {
  local from pid shown="getComputedStyle(document.querySelector('.qz-metrics')).display"
  LOOK=classic
  start_case hp2 ui_modern=false maps_type=2D applewatch_fakedevice=true \
    bluetooth_lastdevice_name=TestBike continuous_moving=true || return 1
  gpx_run hp2 || return 1
  from=$(log_lines)
  map_open hp2 maps2d "$from" || return 1
  wait_ui "$B_METRICS" 30 --first
  say "probe: $(adb shell dumpsys webviewupdate < /dev/null 2>/dev/null | grep -a -i 'current webview package' | tr -d '\r')"
  pid=$(app_pid)
  adb forward tcp:9444 "localabstract:webview_devtools_remote_$pid" < /dev/null >> "$STEPLOG" 2>&1
  probe_look 0-start
  local box="document.querySelector('.qz-panels')"
  probe_tap "$B_METRICS" && probe_look 1-control
  probe_js 1-display "$shown"
  # A: the box of the panels gets a name: how the dump shows it, does it bring the metrics
  probe_js A-name "(function () { var b = $box; b.setAttribute('role', 'group'); b.setAttribute('aria-label', 'Panels one'); return b.getAttribute('aria-label'); })()"
  probe_look A-named
  probe_tap "$B_METRICS" && probe_look A-off
  probe_tap "$B_METRICS" && probe_look A-control
  probe_js A-rename "(function () { var b = $box; b.setAttribute('aria-label', 'Panels two'); return b.getAttribute('aria-label'); })()"
  probe_look A-renamed
  probe_js A-end "(function () { var b = $box; b.removeAttribute('role'); b.removeAttribute('aria-label'); return b.outerHTML.slice(0, 40); })()"
  # H: a thin line in the box, put while the metrics are hidden, deleted after they are shown
  probe_tap "$B_METRICS" && probe_look H-off
  probe_js H-add "(function () { var h = document.createElement('hr'); h.id = 'qzhr'; h.style.cssText = 'height:1px;margin:0;border:0'; $box.appendChild(h); return !!document.getElementById('qzhr'); })()"
  probe_tap "$B_METRICS" && probe_look H-control
  probe_js H-delete "(function () { var h = document.getElementById('qzhr'); h.parentNode.removeChild(h); return !document.getElementById('qzhr'); })()"
  probe_look H-deleted
  # R, the last (the script of the page keeps the old row): both panels moved into a new row, the old one deleted
  probe_tap "$B_METRICS" && probe_look R-off
  probe_tap "$B_METRICS" && probe_look R-control
  probe_js R-swap "(function () { var r = document.querySelector('.qz-panel-row'), n = r.cloneNode(false); while (r.firstChild) n.appendChild(r.firstChild); r.parentNode.replaceChild(n, r); return document.querySelectorAll('.qz-panel-row > .qz-panel').length; })()"
  probe_look R-swapped
  scripts_ok hp2 "$from"
  back_to '^More options$' 20
  return 0
}

emu_init
logcat_start

for SIDE in b h; do
  case $SIDE in
    b) apk=apk-base/android-debug.apk ;;
    h) apk=apk-head/android-debug.apk ;;
  esac
  side_on "$SIDE" "$apk" || continue
  say "== $SIDE: start"
  wipe_files
  install_apk "$apk"
  map2d "${SIDE}m2" modern light
  # Cesium 1.94 has async methods (Chrome 55 and newer), the WebView of the API 24 image is older: no 3D map there
  if [ "$EMU_API" -lt 28 ]; then
    say "== ${SIDE}m3: not run on API $EMU_API - Cesium 1.94 needs a newer WebView"
  else
    map3d "${SIDE}m3" dark
  fi
  map2d "${SIDE}c2" classic
  if [ "$SIDE" = h ]; then
    case " $(emu_cases) " in *" hp2 "*) probe2d ;; esac
  fi
done

logcat_stop
finish
