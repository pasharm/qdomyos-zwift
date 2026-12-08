#!/bin/bash
# Test only (T-396): Visual validation of the PR "complete the Traditional Chinese (Taiwan) translation" - the
# same screens on a system in Traditional Chinese (zh-TW, App Language Auto) before and after.
#   head (apk-head): test/t396-tr - i18n/traditional-chinese-translation with the CI trimmed
#   base (apk-base): master 6c018fb55 (the base of the PR) with the same trim - build 47946680170 of
#     test/t876-base bdcfd5699, its tree equal to test/t396-base 0020a9186
# Both sides load qdomyos-zwift_zh_TW (the locale zh_TW has its file on master too): the base shows the strings
# already translated on master and English for the rest, the head the whole translation.
# Per side, in one emulator of its own (# emu-split: sides): the system language zh-TW (persist.sys.locale and
# a restart of zygote, as the T-396 loader scenario), then
#   <s>cl - classic look: home page (fake treadmill), the menu, Settings, the section General Options opened and
#          its rows screen by screen (survey_page, up to 6 screens; the sections alone fit in about two screens)
#   <s>md - modern look: home page, the menu, Settings and its page screen by screen (up to 4 screens)
# with a screen recording of each case (<case>.mp4) for the side-by-side video, and a check of the language line
# of the log (zh_TW loaded on both sides). The share of English labels per screen - from dumps/, after the run.
# Synthetic profile: no name or e-mail, weight 75, FTP 200.
# emu-split: sides
HOME_RX='^(Start|Stop|Pause|開始|停止|暫停)$'
HOME_READY_RX='^(Contact QZ support|聯絡 QZ 支援)$'
SET_ENTRY_RX='^(Settings|設定)$'
SET_PAGE_RX='^(General Options|一般選項)$'
# the first row of the section General Options in the classic look (settings.qml, "App Language:")
SET_ROW_RX='^(App Language:|應用程式語言：)$'
. .github/lib.sh
. .github/qz.sh

# the profile and the device of every case: synthetic, the same on both sides
CONF_D='fakedevice_treadmill=true user_email= user_nickname= weight=75 ftp=200 age=35 height=175 app_language=auto'

# sys_locale <locale> <qualifier>: as the T-396 loader scenario (test/t396-emu 9e6304364)
sys_locale() {
  local loc=$1 want=$2 i p cfg
  say "== locale $loc"
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
  adb shell "su 0 setprop persist.sys.locale $loc" < /dev/null >> "$STEPLOG" 2>&1
  adb shell "su 0 setprop ctl.restart zygote" < /dev/null >> "$STEPLOG" 2>&1
  emu_sleep 15
  timeout 120 adb wait-for-device < /dev/null >> "$STEPLOG" 2>&1 || say "locale $loc: adb wait-for-device: no device in 120 s"
  for i in $(seq 1 40); do
    cfg=$(timeout 30 adb shell am get-config < /dev/null 2>/dev/null | tr -d '\r' | grep -m1 '^config:')
    case $cfg in
      *"-$want-"* | *" $want-"*)
        if timeout 30 adb shell dumpsys window < /dev/null 2>/dev/null | grep -q 'mCurrentFocus=Window{'; then
          say "locale $loc: $cfg (look $i)"
          adb shell wm dismiss-keyguard < /dev/null >> "$STEPLOG" 2>&1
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
  say "locale $loc: last config '$cfg', persist.sys.locale=$(adb shell getprop persist.sys.locale < /dev/null | tr -d '\r')"
  proves_nothing "locale $loc: no $want in the configuration of Android"
}

# rec_start <case> / rec_stop <case>: screenrecord of the case into <case>.mp4 (as t826: stops by itself at 175 s)
rec_start() {
  adb shell pkill -INT screenrecord < /dev/null > /dev/null 2>&1
  adb shell rm -f "/sdcard/$1.mp4" < /dev/null > /dev/null 2>&1
  adb shell screenrecord --time-limit 175 "/sdcard/$1.mp4" < /dev/null > /dev/null 2>&1 &
  REC_PID=$!
  REC_FROM=$SECONDS
  emu_sleep 1
}
rec_stop() {
  local took=$((SECONDS - REC_FROM))
  adb shell pkill -INT screenrecord < /dev/null > /dev/null 2>&1
  wait "$REC_PID" 2>/dev/null
  emu_sleep 2
  adb pull "/sdcard/$1.mp4" "$1.mp4" < /dev/null > /dev/null 2>&1 \
    && say "rec $1: $(wc -c < "$1.mp4") bytes, $took s" || near rec "$1: no recording"
  [ "$took" -lt 170 ] || near rec "$1: $took s - the recording stops by itself at 175 s, its end may be cut"
}

# lang_line <case> <from line of full_logcat>: the file loaded at this start is zh_TW on both sides
lang_line() {
  local got
  got=$(tail -n +"$2" full_logcat.txt | grep -a -m1 -oE \
    'Translation loaded successfully for "[a-z]+" : "[A-Za-z_]+"|No translation available for locale: "[A-Za-z_]+"')
  case $got in
    *': "zh_TW"') say "check $1: language $got: OK" ;;
    '') fail "check $1: no line of loadAppTranslation in the log of the start" ;;
    *) fail "check $1: '$got', expected zh_TW" ;;
  esac
}

# page_case <case> <ui_modern> <screens of the settings page>
page_case() {
  local c=$1 from rc
  case_on "$c" "${FUNCNAME[*]}" || { say "== $c: skipped (cases: $EMU_CASES)"; return 0; }
  from=$(($(wc -l < full_logcat.txt) + 1))
  # shellcheck disable=SC2086
  start_case "$c" $CONF_D "ui_modern=$2"
  rc=$?
  # the language of the start is checked even when the home page did not come (as lang_case of the loader)
  lang_line "$c" "$from"
  [ "$rc" -eq 0 ] || return 1
  rec_start "$c"
  emu_sleep 3
  shot "$c-1-home"
  open_drawer "$SET_ENTRY_RX" || { rec_stop "$c"; return 1; }
  emu_sleep 2
  shot "$c-2-menu"
  if ! tap_ui "$SET_ENTRY_RX" "$SET_PAGE_RX"; then
    fail "$c: the settings page did not open"
    rec_stop "$c"
    return 1
  fi
  emu_sleep 3
  shot "$c-3-settings"
  # the classic page is a list of closed sections: open General Options, its rows are what gets translated
  if [ "$2" = false ]; then
    if ! tap_ui "$SET_PAGE_RX" "$SET_ROW_RX"; then
      fail "$c: the section General Options did not open"
      rec_stop "$c"
      return 1
    fi
    emu_sleep 2
  fi
  survey_page "$c" "$3"
  emu_sleep 2
  rec_stop "$c"
}

emu_init
logcat_start

for side in h b; do
  if [ "$side" = b ]; then apk=apk-base/android-debug.apk; else apk=apk-head/android-debug.apk; fi
  side_on "$side" "$apk" || continue
  say "== $side: start"
  install_apk "$apk"
  sys_locale zh-TW zh-rTW
  page_case "${side}cl" false 6
  page_case "${side}md" true 4
done

sys_locale en-US en-rUS
finish
