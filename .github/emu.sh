#!/bin/bash
# Test only (T-969): the Live Update chip of the QZ notification (Android 16 QPR1+, API 37 image) takes its metric
# from android_live_update_chip_metric_treadmill (default Odometer) on a treadmill, from
# android_live_update_chip_metric (default Heart Rate, as before) on the other machines.
#   head (apk-head): test/t969-chip = t969-treadmill-chip (master + the change) + CI trim
#   base (apk-base): test/t969-base = the same master + the same CI trim
# emu-split: sides
# The assertion is the notification as the system holds it (dumpsys notification --noredact, "Notification List",
# android.shortCriticalText - the chip text, scenario of T-824: notes/emu/t824-47542244310/emu.sh); the status bar
# frame from the home screen is evidence for the eye (the chip of the app in front is hidden).
# Cases <side><x>:
#   t: fake treadmill, km, no chip settings - head: the distance '<n.nn> km' (Odometer); base: no heart rate on the
#      fake treadmill, so Heart Rate gives the workout time 'mm:ss'
#   s: fake treadmill, android_live_update_chip_metric_treadmill=Speed and android_live_update_chip_metric=Date Time -
#      head: the speed '<n.n>' (the treadmill setting wins; '3.0 km/h' is over 7 characters); base: the clock 'HH:mm' (the old setting, the new key unknown)
#   k: fake bike (applewatch_fakedevice), android_live_update_chip_metric=Date Time and
#      android_live_update_chip_metric_treadmill=Speed - both sides the clock 'HH:mm' (a bike keeps the old setting)
#   c: the settings search "Live Update" - head: the card 'Android Live Update Metric (treadmill)'; base: none
. .github/lib.sh
. .github/qz.sh

HOME_READY_RX=
PLUS='^Increase Speed \((km|mi)/h\)$'
CONF_T="fakedevice_treadmill=true miles_unit=false app_language=en"
CONF_K="applewatch_fakedevice=true miles_unit=false app_language=en"
# the old card of the search: the title, then nothing, ": <value>" or a line break - not " (treadmill)"
OLD_CARD='^Android Live Update Metric(:.*|\n.*)?$'
mkdir -p notif

# notif_read <case-step>: the QZ records of "Notification List" into notif/<case-step>.txt; sets N_COUNT, N_TITLE,
# N_FLAGS (the record's flags by name), N_SHORT (android.shortCriticalText - the chip text)
notif_read() {
  local f="notif/$1.txt"
  adb shell dumpsys notification --noredact < /dev/null 2>/dev/null | tr -d '\r' > notif/raw.txt
  grep -q '^  Notification List:' notif/raw.txt || proves_nothing "$1: no 'Notification List:' in dumpsys notification"
  awk -v pkg="pkg=$PKG " '
    /^  Notification List:/ { inl = 1; next }
    inl && /^  [A-Za-z]/ { inl = 0 }
    !inl { next }
    /NotificationRecord\(/ { take = (index($0, pkg) > 0) }
    take { print }
  ' notif/raw.txt > "$f"
  N_COUNT=$(grep -c 'NotificationRecord(.*channel=ForegroundServiceChannel' "$f")
  N_TITLE=$(grep -m1 'android.title=' "$f" | sed 's/.*android.title=[A-Za-z]* (//; s/)$//')
  # the record's own flags line, by name; a flags=0x.. of the audio attributes is another thing (run 47510050400)
  N_FLAGS=$(grep -m1 -E '^ +flags=[A-Z_|]+$' "$f" | sed 's/^ *flags=//')
  N_SHORT=$(grep -m1 'android.shortCriticalText=' "$f" | sed 's/.*android.shortCriticalText=[A-Za-z]* (//; s/)$//')
  say "notif $1: records ${N_COUNT:-0}, title '${N_TITLE}', flags ${N_FLAGS:--}, chip text '${N_SHORT}'"
}

plus() {
  ensure_app
  dump || { fail "$1: no dump for the +"; return 1; }
  find_ui "$PLUS" --first || { fail "$1: no '+' of the speed tile: $EMU_WHY"; return 1; }
  set -- $EMU_AT
  adb shell input tap "$1" "$2" < /dev/null > /dev/null 2>&1
  emu_sleep 1
}

# status_bar <shot>: the frame with the status bar from the home screen, then QZ to the front by its activity
# (ensure_app does not leave the launcher - T-824, run 47510890145)
status_bar() {
  adb shell cmd statusbar collapse < /dev/null > /dev/null 2>&1
  adb shell input keyevent KEYCODE_HOME < /dev/null > /dev/null 2>&1
  emu_sleep 3
  shot "$1"
  adb shell am start -W -n "$PKG/$PKG.CustomQtActivity" < /dev/null > /dev/null 2>&1
  emu_sleep 3
}

# rec_start <case> / rec_stop <case>: screenrecord of the case into rec/<case>.mp4 (before/after video of the PR)
rec_start() {
  mkdir -p rec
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

# run_treadmill <case> <conf...>: QZ started with the conf, the treadmill workout running at a speed above 0
run_treadmill() {
  local c=$1 i
  shift
  # shellcheck disable=SC2086
  start_case "$c" "$@" || return 1
  wait_ui "$PLUS" 60 --first || { fail "$c: no '+' of the speed tile: $EMU_WHY"; shot "$c-0-no-plus" now; return 1; }
  for i in 1 2 3 4 5 6; do plus "$c" || return 1; done
  # Pause is there from the start (homeform::startText); the speed above 0 shows in the chip numbers only
  wait_ui '^Pause$' 20 --first || { fail "$c: no Pause on the home page: $EMU_WHY"; return 1; }
}

# clock_check <case-step> <text>: the chip text is the clock of the emulator (HH:mm, this or the last minute)
clock_check() {
  local now before secs
  [ -n "$2" ] || { fail "check $1: empty chip text, want the clock (Date Time of android_live_update_chip_metric)"; return 1; }
  now=$(adb shell date +%H:%M < /dev/null | tr -d '\r')
  secs=$(adb shell date +%s < /dev/null | tr -d '\r')
  case "$secs" in
    '' | *[!0-9]*) before= ; near clock "$1: no epoch seconds from the emulator ('$secs') - only this minute" ;;
    *) before=$(adb shell date -d "@$((secs - 60))" +%H:%M < /dev/null | tr -d '\r') ;;
  esac
  if [ "$2" = "$now" ] || [ "$2" = "$before" ]; then
    say "check $1: chip text the clock '$2' (now $now): OK"
  else
    fail "check $1: chip text '$2', want the clock $now (Date Time of android_live_update_chip_metric)"
  fi
}

# the workout time: m:ss of the 'mm:ss' Elapsed - what Heart Rate shows without a heart rate (homeform.cpp,
# androidLiveUpdateChipText: no value - timeText(elapsedTime()))
is_workout_time() {
  case "$1" in
    00:[0-5][0-9] | 0[0-9]:[0-5][0-9]) return 0 ;;
  esac
  return 1
}

treadmill_case() {
  local c=$1 side=${1%?}
  # shellcheck disable=SC2086
  run_treadmill "$c" $CONF_T || return 1
  # a few seconds at ~3 km/h: the odometer above 0 (0.01 km takes ~12 s)
  emu_sleep 20
  notif_read "$c-1-running"
  status_bar "$c-1-statusbar"
  if [ "$side" = b ]; then
    is_workout_time "$N_SHORT" && say "check $c-1: master: Heart Rate without heart rate - the workout time '$N_SHORT': OK" \
      || fail "check $c-1: master: chip text '${N_SHORT}', want the workout time mm:ss"
    return 0
  fi
  case "$N_SHORT" in
    [0-9].[0-9][0-9]" km") say "check $c-1: treadmill default Odometer - chip text '$N_SHORT': OK" ;;
    *) fail "check $c-1: chip text '${N_SHORT}', want the distance '<n.nn> km'" ;;
  esac
}

treadmill_speed_case() {
  local c=$1 side=${1%?}
  # shellcheck disable=SC2086
  run_treadmill "$c" $CONF_T android_live_update_chip_metric_treadmill=Speed "android_live_update_chip_metric=Date Time" \
    || return 1
  emu_sleep 6
  notif_read "$c-1-running"
  status_bar "$c-1-statusbar"
  if [ "$side" = b ]; then
    # master does not know the treadmill key: the old one, Date Time
    clock_check "$c-1" "$N_SHORT"
    return 0
  fi
  # '3.0 km/h' is 8 characters - over the 7 of the chip, so only the number (androidLiveUpdateChipText, chipLength)
  case "$N_SHORT" in
    [0-9].[0-9] | [0-9].[0-9]" km/h") say "check $c-1: treadmill setting Speed wins over the old Date Time - chip text '$N_SHORT': OK" ;;
    *) fail "check $c-1: chip text '${N_SHORT}', want the speed '<n.n>'" ;;
  esac
}

bike_case() {
  local c=$1 side=${1%?}
  # shellcheck disable=SC2086
  start_case "$c" $CONF_K "android_live_update_chip_metric=Date Time" android_live_update_chip_metric_treadmill=Speed \
    || return 1
  # the workout runs from the start: Pause on the home page (homeform::startText - Start only if paused or
  # stopped; pause_on_start is false by default)
  wait_ui '^Pause$' 60 --first || { fail "$c: no Pause on the home page: $EMU_WHY"; shot "$c-0-no-pause" now; return 1; }
  emu_sleep 6
  notif_read "$c-1-running"
  status_bar "$c-1-statusbar"
  [ -n "$N_TITLE" ] || { fail "check $c-1: no QZ notification"; return 1; }
  # both sides: a bike keeps android_live_update_chip_metric (head: the treadmill key Speed is not taken)
  clock_check "$c-1" "$N_SHORT"
}

# search_case <case>: the new setting in the settings search - master: only the old card, the change: the new card
search_case() {
  local c=$1 side=${1%?} rc
  # shellcheck disable=SC2086
  start_case "$c" $CONF_T || return 1
  wait_ui "$PLUS" 60 --first || { fail "$c: no home page: $EMU_WHY"; return 1; }
  # the old card only - one node on both sides (on h the treadmill card would match a wider pattern too); the card
  # is named "<title>: <value>" (settings.qml of master, resultArea: plainTitle(titleText) + ": " + valueText)
  settings_search "$c" "Live Update" "$OLD_CARD"
  rc=$?
  [ "$rc" = 0 ] || { fail "check $c-1: the search found nothing (rc $rc)"; return 1; }
  expect "$c-1-results" "$OLD_CARD" "the old setting in the search"
  if [ "$side" = b ]; then
    expect_not "$c-1-results" '^Android Live Update Metric \(treadmill\).*' "master: no treadmill setting"
    return 0
  fi
  expect "$c-1-results" '^Android Live Update Metric \(treadmill\).*' "the treadmill setting in the search"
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
  rec_start "${side}t"
  treadmill_case "${side}t"
  rec_stop "${side}t"
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
  treadmill_speed_case "${side}s"
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
  bike_case "${side}k"
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
  search_case "${side}c"
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
done

logcat_stop
finish
