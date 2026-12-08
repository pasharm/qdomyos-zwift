#!/bin/bash
# Test only (T-875): the Indonesian tile labels on the home page - do the longest fit their tile?
#   head (apk-head): test/t875-id = i18n/indonesian-translation 2406f44ce (master 6c018fb55 + qdomyos-zwift_id.ts)
#   + CI trim. One side: no "before" (the English labels are not the question).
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
HOME_READY_RX='^(Hubungi dukungan QZ|Contact QZ support)$'
# the home buttons in id (homeform Start/Pause/Stop): the library default knows en/uk/ru/de only
HOME_RX='^(Start|Stop|Pause|Mulai|Hentikan|Jeda)$'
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

emu_init
logcat_start

for side in h; do
  apk=apk-head/android-debug.apk
  side_on "$side" "$apk" || continue
  say "== $side: start"
  install_apk "$apk"
  dev_case ht411c 560 t ui_modern=false
  dev_case hb411c 560 b ui_modern=false
  dev_case hr411c 560 r ui_modern=false
  dev_case ht360c 640 t ui_modern=false
  dev_case hb360c 640 b ui_modern=false
  dev_case hr360c 640 r ui_modern=false
  dev_case ht360m 640 t ui_modern=true
  dev_case hb360m 640 b ui_modern=true
  dev_case hr360m 640 r ui_modern=true
done

logcat_stop
finish
