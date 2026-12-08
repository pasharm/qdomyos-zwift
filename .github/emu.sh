#!/bin/bash
# Test only (T-875): the Indonesian tile labels on the home page - do the longest fit their tile?
#   head (apk-head): test/t875-id = i18n/indonesian-translation 2406f44ce (master 6c018fb55 + qdomyos-zwift_id.ts)
#   + CI trim. The tile cases - this side only: no "before" (the English labels are not the question).
# The classic tile label (Home.qml of master, Text id myText ~2122): one line, Text.Fit down to 8 pt, no elide,
# no wrap - a label too long for 8 pt runs out of its tile. The modern tile (Home.qml ~1596): 13 px, elide.
# The tiles (homeform.cpp of master; name set by setName(tr(...)), the tile node is "<name>: <value>"):
#   treadmill (fakedevice_treadmill, homeform.cpp:3340-4140):
#     heart 3106 "Heart (bpm)"                 -> "Detak jantung (bpm)"      19
#     speed "Speed (%1/h)"                     -> "Kecepatan (km/jam)"       18
#     avg_pace 3087 "Avg Pace (m/%1)"          -> "Laju rata-rata (mnt/km)"  23
#     elevation 3083 "Elev. Gain (%1)"         -> "Kenaikan elev. (m)"       18
#     negative_inclination 3081 "Descent (%1)" -> "Penurunan total (m)"      19
#     peloton_offset 3120 "Peloton Offset"     -> "Selisih waktu Peloton"    21
#     target_speed 3098 "T.Speed (%1/h)"       -> "T.kecepatan (km/jam)"     20
#     weightLoss 3101 "Weight Loss(%1)"        -> "Penurunan berat (...)"    20
#   bike (applewatch_fakedevice, homeform.cpp:4140-4619):
#     peloton_resistance 3092 "Peloton R(%)"   -> "Resist. Peloton (%)"      19
#     target_peloton_resistance 3094           -> "T.resist. Peloton (%)"    21
#   rower (fakedevice_rower, homeform.cpp:4619-, avg_pace 4801 "Avg Pace (m/500m)") -> "Laju rata-rata (mnt/500m)" 25
# Cases: <device><dp><look>: t/b/r, 411 (density 560, the Nexus 6 as is) / 360 (density 640), c classic / m modern.
# The verdict (fits or not) - by the frames: the label Text is Accessible.ignored, the dump has no bounds of it.
#
# Visual validation of the PR (docs/android-testing/visual-pr-validation.md of master: translations are a visible
# change; decision of the user 08.12): cases <side>v<look> (bvc, bvm, hvc, hvm), both sides:
#   base (apk-base): master 6c018fb55 + the same trim (id has 361 of 2529 strings there)
#   head (apk-head): the PR branch + the trim
# The system language id-ID, App Language Auto (the default "auto"): the path a real Indonesian phone takes.
# The log line 'Translation loaded successfully for "locale" : "id_ID"' (homeform::loadAppTranslation): Auto
# reached the id file. Below API 35 Android may hand Qt the legacy code "in" (as iw/he of t588: iw-rIL on 30,
# he-rIL on 35), which Qt 5.15.0 maps to id (qlocale.cpp v5.15.0:134-138) - on API 36 likely id-rID already,
# so this run does not prove that mapping; the configuration of Android is in steps.log.
# Steps under screenrecord (dumps/video/<case>.mp4): the home page of a fake treadmill, the side menu, the settings page
# and one swipe down it. Assertions: base - "Settings" in the menu (English), head - "Pengaturan", no "Settings".
# emu-split: sides
HOME_READY_RX='^(Hubungi dukungan QZ|Contact QZ support)$'
# the home buttons in id (homeform Start/Pause/Stop): the library default knows en/uk/ru/de only; master has
# "Hentikan" for Stop only
HOME_RX='^(Start|Stop|Pause|Mulai|Hentikan|Jeda)$'
# the menu entry and the settings page: English on master (main/settings of master id.ts empty), id on the PR
SET_ENTRY_RX='^(Settings|Pengaturan)$'
SET_PAGE_RX='^(General Options|Opsi umum)$'
. .github/lib.sh
. .github/qz.sh

T_TILES="tile_heart_enabled=true tile_heart_order=0 tile_speed_enabled=true tile_speed_order=1 \
tile_avg_pace_enabled=true tile_avg_pace_order=2 tile_elevation_enabled=true tile_elevation_order=3 \
tile_negative_inclination_enabled=true tile_negative_inclination_order=4 \
tile_peloton_offset_enabled=true tile_peloton_offset_order=5 \
tile_target_speed_enabled=true tile_target_speed_order=6 tile_weight_loss_enabled=true tile_weight_loss_order=7"
B_TILES="tile_peloton_resistance_enabled=true tile_peloton_resistance_order=0 \
tile_target_peloton_resistance_enabled=true tile_target_peloton_resistance_order=1"
R_TILES="tile_avg_pace_enabled=true tile_avg_pace_order=0"

# tile_shot <case> <n> <name rx> <keys...>: the tile on the screen and its frame; scroll_to goes down only, so
# a miss (the tile passed above) - QZ anew and once more
tile_shot() {
  local c=$1 n=$2 name=$3
  shift 3
  # emu-check: ok the home page (tiles take a long press - no --exact)
  if ! scroll_to "^$name: .*"; then
    near tile "$c: '$name' not reached from here - QZ anew"
    start_case "$c" "$@" || return 1
    # emu-check: ok the home page (tiles take a long press - no --exact)
    scroll_to "^$name: .*" || return 1
  fi
  # scroll_to takes a tile 40 px on the screen; the label sits at the top of the tile, so a tile cut at
  # either edge proves nothing - a short swipe and bring_in (EMU_AT: the visible rect, --any: the whole node)
  local vy1 vy2 ry1 ry2
  read -r _ _ _ _ _ vy1 _ vy2 <<< "$EMU_AT"
  read -r _ _ _ _ _ ry1 _ ry2 <<< "$(uifind ui.xml "^$name: .*" --any 2> /dev/null)"
  if [ -n "$ry2" ] && [ -n "$vy2" ] && [ "$vy2" -lt "$ry2" ]; then
    near tile "$c: '$name' cut at the bottom ($vy2 < $ry2) - a short swipe up"
    swipe_page up short
    bring_in "^$name: .*" 10 || return 1
  elif [ -n "$ry1" ] && [ -n "$vy1" ] && [ "$vy1" -gt "$ry1" ]; then
    near tile "$c: '$name' cut at the top ($vy1 > $ry1) - a short swipe down"
    swipe_page down short
    bring_in "^$name: .*" 10 || return 1
  fi
  settle
  shot "$c-$n"
  expect "$c-$n" "^$name: .*" "tile '$name' on the frame"
}

# dev_case <case> <density> <device> <look keys...>
dev_case() {
  local c=$1 dens=$2 dev=$3 tiles
  shift 3
  case $dev in
    t) tiles="fakedevice_treadmill=true $T_TILES" ;;
    b) tiles="applewatch_fakedevice=true $B_TILES" ;;
    r) tiles="fakedevice_rower=true $R_TILES" ;;
  esac
  case_on "$c" "${FUNCNAME[*]}" || { say "== $c: skipped (cases: $EMU_CASES)"; return 0; }
  adb shell wm density "$dens" < /dev/null > /dev/null 2>&1
  say "density $c: $(adb shell wm density < /dev/null 2>&1 | tr -d '\r' | tr '\n' ' ')"
  # $tiles unquoted on purpose: one key=value per word
  # shellcheck disable=SC2086
  if start_case "$c" "$@" app_language=id $tiles; then
    case $dev in
      # a tile not reached even after QZ anew - the screen is unknown: the rest of the case is skipped (&&)
      t)
        tile_shot "$c" 1 'Detak jantung \(bpm\)' "$@" app_language=id $tiles \
          && tile_shot "$c" 2 'Kecepatan \(.*/jam\)' "$@" app_language=id $tiles \
          && tile_shot "$c" 3 'Laju rata-rata \(mnt/.*\)' "$@" app_language=id $tiles \
          && tile_shot "$c" 4 'Kenaikan elev\. \(.*\)' "$@" app_language=id $tiles \
          && tile_shot "$c" 5 'Penurunan total \(.*\)' "$@" app_language=id $tiles \
          && tile_shot "$c" 6 'Selisih waktu Peloton' "$@" app_language=id $tiles \
          && tile_shot "$c" 7 'T\.kecepatan \(.*/jam\)' "$@" app_language=id $tiles \
          && tile_shot "$c" 8 'Penurunan berat \(.*\)' "$@" app_language=id $tiles
        ;;
      b)
        tile_shot "$c" 1 'Resist\. Peloton \(%\)' "$@" app_language=id $tiles \
          && tile_shot "$c" 2 'T\.resist\. Peloton \(%\)' "$@" app_language=id $tiles
        ;;
      r)
        tile_shot "$c" 1 'Laju rata-rata \(mnt/500m\)' "$@" app_language=id $tiles
        ;;
    esac
  fi
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
  adb shell wm density reset < /dev/null > /dev/null 2>&1
}

# rec_start <case> / rec_stop <case>: screenrecord of the case into dumps/video/<case>.mp4 - dumps/ is in the
# evidence of the workflow as it is (as t826 and t879; screenrecord stops by itself at 175 s)
rec_start() {
  mkdir -p dumps/video
  adb shell pkill -INT screenrecord < /dev/null > /dev/null 2>&1
  adb shell rm -f "/sdcard/$1.mp4" < /dev/null > /dev/null 2>&1
  adb shell screenrecord --time-limit 175 "/sdcard/$1.mp4" < /dev/null > /dev/null 2>&1 &
  REC_PID=$!
  emu_sleep 2
}
rec_stop() {
  adb shell pkill -INT screenrecord < /dev/null > /dev/null 2>&1
  # the recorder writes the moov of the mp4 on its exit (t826)
  wait "$REC_PID" 2> /dev/null
  emu_sleep 3
  adb pull "/sdcard/$1.mp4" "dumps/video/$1.mp4" < /dev/null > /dev/null 2>&1 \
    && say "rec $1: $(wc -c < "dumps/video/$1.mp4") bytes" || near rec "$1: no recording"
}

# set_locale <locale>: the system language, the system restarted (t588: persist.sys.locale and a restart of
# zygote, root of the google_apis image); the configuration of Android in steps.log
set_locale() {
  local loc=$1 i cfg
  say "== locale $loc"
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
  adb shell "su 0 setprop persist.sys.locale $loc" < /dev/null >> "$STEPLOG" 2>&1
  adb shell "su 0 setprop ctl.restart zygote" < /dev/null >> "$STEPLOG" 2>&1
  emu_sleep 15
  timeout 120 adb wait-for-device < /dev/null >> "$STEPLOG" 2>&1 || say "locale $loc: adb wait-for-device: no device in 120 s"
  for i in $(seq 1 40); do
    cfg=$(timeout 30 adb shell am get-config < /dev/null 2>/dev/null | tr -d '\r' | grep -m1 '^config:')
    case $cfg in
      # in-rID (the legacy code, older APIs) or id-rID (API 35+, as he-rIL of t588)
      *-in-rID-*|*-id-rID-*)
        if timeout 30 adb shell dumpsys window < /dev/null 2>/dev/null | grep -q 'mCurrentFocus=Window{'; then
          say "locale $loc: $cfg (look $i)"
          adb shell wm dismiss-keyguard < /dev/null >> "$STEPLOG" 2>&1
          # the Bluetooth permissions again after the restart (t588, run 44176146237)
          if [ "${EMU_API:-35}" -ge 31 ]; then
            for p in BLUETOOTH_ADVERTISE BLUETOOTH_CONNECT BLUETOOTH_SCAN; do
              adb shell pm grant "$PKG" "android.permission.$p" < /dev/null >> "$STEPLOG" 2>&1
            done
          fi
          emu_sleep 10
          return 0
        fi ;;
    esac
    emu_sleep 3
  done
  say "locale $loc: last config '$cfg'"
  proves_nothing "locale $loc: no Indonesian in the configuration of Android"
}

# vv_case <case> <ui_modern>: the steps of the before/after video
vv_case() {
  local c=$1 side=${1%v?}
  # app_language=auto: the system language decides (the default, set here so a run can not inherit another)
  # log_debug=true: the line of loadAppTranslation is a qDebug (myMessageOutput drops it without the key)
  start_case "$c" app_language=auto "ui_modern=$2" fakedevice_treadmill=true log_debug=true || return 1
  # "locale" : "id_ID": QLocale::system().name() is id_ID and QTranslator::load cut _ID off to the _id.qm (no
  # _id_ID file in the qrc; t384: system de-DE gave "locale" : "de_DE" the same way)
  wait_log 'Translation loaded successfully for "locale" : "id_ID"' 30 \
    && say "check $c: Auto with the system id-ID loaded qdomyos-zwift_id: OK" \
    || fail "check $c: no 'Translation loaded ... \"locale\" : \"id_ID\"' - Auto did not reach the id file"
  rec_start "$c"
  settle
  shot "$c-1-home"
  expect "$c-1-home" "$HOME_RX" "the home page" --first
  emu_sleep 3
  open_drawer "$SET_ENTRY_RX" || { shot "$c-0-no-menu" now; rec_stop "$c"; return 1; }
  settle
  shot "$c-2-menu"
  if [ "$side" = b ]; then
    expect "$c-2-menu" '^Settings$' "master: the menu entry in English" --any
  else
    expect "$c-2-menu" '^Pengaturan$' "PR: the menu entry in Indonesian" --any
    expect_not "$c-2-menu" '^Settings$' "PR: no English menu entry"
  fi
  emu_sleep 2
  tap_ui "$SET_ENTRY_RX" "$SET_PAGE_RX" --first || { shot "$c-0-no-settings" now; rec_stop "$c"; return 1; }
  settle
  shot "$c-3-settings"
  if [ "$side" = b ]; then
    expect "$c-3-settings" '^General Options$' "master: the settings page in English" --any
  else
    expect "$c-3-settings" '^Opsi umum$' "PR: the settings page in Indonesian" --any
  fi
  emu_sleep 2
  swipe_page up
  settle
  shot "$c-4-settings-down"
  emu_sleep 2
  rec_stop "$c"
}

emu_init
logcat_start

for side in b h; do
  if [ "$side" = b ]; then apk=apk-base/android-debug.apk; else apk=apk-head/android-debug.apk; fi
  side_on "$side" "$apk" || continue
  say "== $side: start"
  install_apk "$apk"
  # the tile labels: the PR side only, app_language=id
  if [ "$side" = h ]; then
    dev_case ht411c 560 t ui_modern=false
    dev_case hb411c 560 b ui_modern=false
    dev_case hr411c 560 r ui_modern=false
    dev_case ht360c 640 t ui_modern=false
    dev_case hb360c 640 b ui_modern=false
    dev_case hr360c 640 r ui_modern=false
    dev_case ht360m 640 t ui_modern=true
    dev_case hb360m 640 b ui_modern=true
    dev_case hr360m 640 r ui_modern=true
  fi
  # the before/after cases last: the system language changes for the rest of the job
  if case_on "${side}vc" "vv_case main" || case_on "${side}vm" "vv_case main"; then
    set_locale id-ID
    vv_case "${side}vc" false
    vv_case "${side}vm" true
  fi
done

logcat_stop
finish
