#!/bin/bash
# Test only (T-396): the Auto app language on a Chinese system locale. The translation files go by script
# (qdomyos-zwift_zh_TW Traditional, _zh_CN Simplified), a system locale is named by region: master loads no
# file for zh_HK, zh_MO, zh_SG (English), and on Android Qt 5.15.0 drops the script of the system locale
# (qandroidsystemlocale.cpp:71-74: language + country), so zh-Hant-US is zh_CN.
#   head (apk-head): test/t396 - fix/auto-language-chinese-script with the CI trimmed
#   base (apk-base): master e3b50fd30 with the CI trimmed (test/t858-base, run 47905554457); loadAppTranslation
#                    and main.cpp are the same as on master 6c018fb55
# The language: persist.sys.locale and a restart of zygote (root of the google_apis image), as T-588.
# The check: the line of homeform::loadAppTranslation in the log of the case (log_debug=true):
#   'Translation loaded successfully for "locale" : "<file>"' or 'No translation available for locale: ...'.
# Expected (file loaded; none - English):
#   system       head    base
#   zh-HK        zh_TW   none
#   zh-MO        zh_TW   none
#   zh-SG        zh_CN   none
#   zh-TW        zh_TW   zh_TW
#   zh-CN        zh_CN   zh_CN
#   zh-Hant-US   zh_TW   zh_CN   (API 24+: the first entry of uiLanguages() keeps Hant)
#   zh-Hans-HK   zh_CN   none
#   zh-Hant-US with app_language=zh_CN (an explicit choice): zh_CN on both sides
# The home page in Chinese: Start/Stop/Pause of zh_CN and zh_TW; no wait for the support button (its text
# is translated too).
# Each side on an emulator of its own: 18 restarts of the system per side (review of 408ae713f: ~25-35 min of
# one job against the limit of 48)
# emu-split: sides
HOME_RX='^(Start|Stop|Pause|开始|停止|暂停|開始|暫停)$'
HOME_READY_RX=
. .github/lib.sh
. .github/qz.sh

# sys_locale <locale> <qualifier>: the system language, the system restarted, the configuration of Android
# has it - the locale qualifier of `am get-config` (zh-rHK; b+zh+Hant+US with a script), or the case would
# run on the language of the case before (review of 408ae713f: mo after hk expects zh_TW too)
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
      # the qualifier may come first, right after "config: "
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

# lang_case <case> <want: file | none> [key=value ...]: QZ started, the language line of this start checked
lang_case() {
  local c=$1 want=$2 from got
  shift 2
  # a partial run (EMU_CASES): a case not selected is not checked (start_case gives 1 for it too)
  case_on "$c" "${FUNCNAME[*]}" || { say "== $c: skipped (cases: $EMU_CASES)"; return 0; }
  from=$(($(wc -l < full_logcat.txt) + 1))
  # no home page (start_case took its frame): the line of the log is checked all the same
  start_case "$c" fakedevice_treadmill=true "$@" && shot "$c-home" now
  got=$(tail -n +"$from" full_logcat.txt | grep -a -m1 -oE \
    'Translation loaded successfully for "[a-z]+" : "[A-Za-z_]+"|No translation available for locale: "[A-Za-z_]+"')
  if [ -z "$got" ]; then
    fail "check $c: no line of loadAppTranslation in the log of the start"
    return 1
  fi
  say "$c: $got"
  case $want in
    none) case $got in "No translation available"*) say "check $c: English, expected none: OK" ;;
                       *) fail "check $c: '$got', expected none" ;; esac ;;
    *) case $got in *": \"$want\"") say "check $c: $want, expected $want: OK" ;;
                    *) fail "check $c: '$got', expected $want" ;; esac ;;
  esac
}

emu_init
logcat_start

for side in h b; do
  if [ "$side" = b ]; then apk=apk-base/android-debug.apk; else apk=apk-head/android-debug.apk; fi
  side_on "$side" "$apk" || continue
  say "== $side: start"
  install_apk "$apk"
  # system locale, its qualifier in `am get-config`, case, expected of head, of base, app_language
  while read -r loc qual name h b extra; do
    [ -n "$loc" ] || continue
    sys_locale "$loc" "$qual"
    if [ "$side" = h ]; then want=$h; else want=$b; fi
    lang_case "$side$name" "$want" "app_language=${extra:-auto}"
  done <<'EOF'
zh-HK zh-rHK hk zh_TW none
zh-MO zh-rMO mo zh_TW none
zh-SG zh-rSG sg zh_CN none
zh-TW zh-rTW tw zh_TW zh_TW
zh-CN zh-rCN cn zh_CN zh_CN
zh-Hant-US b+zh+Hant+US hant zh_TW zh_CN
zh-Hans-HK b+zh+Hans+HK hans zh_CN none
zh-Hant-US b+zh+Hant+US pick zh_CN zh_CN zh_CN
EOF
done

sys_locale en-US en-rUS
finish
