#!/bin/bash
# Test only (T-894): the QZ logo under the display cutout (modern look). Android 12+ (API 31): the window goes
# under the cutout, UiCutoutLogo.qml fills the outline of the cutout black (CustomQtActivity.sendCutoutLogo(),
# getCutoutPath()) with the round app icon in it. A screencap has no cutout, so the frame shows the logo; on a
# phone the cutout hides it. Below API 31 the window does not reach the cutout: no logo.
#   head (apk-head): feat/cutout-logo on feat/modern-ui
#   base (apk-base): feat/modern-ui without it - no logo anywhere
# The cutout - the emulation overlay "tall" (centred on the top edge in portrait), switched on before QZ starts.
# The question "Camera Cutout" (main.qml, 5 s after a turn to landscape on API 31+) is marked as shown: its dim
# would darken the logo below the thresholds of the check (review of the scenario, finding 1).
# Cases <side><look>: mp - modern light, portrait; ml - modern light, landscape; cp - classic, portrait.
# Check: t894_logo.py on the raw frame - "logo": logo pixels inside the top cutout rectangle of dumpsys and none in
# the top strip outside it; "none": no logo pixels in the top strip.
. .github/lib.sh
. .github/qz.sh

CUTOUT=com.android.internal.display.cutout.emulation.tall

# logo_check <side> <frame name> <logo|none>: the head must give the wanted result, the base only "none"
logo_check() {
  local side=$1 n=$2 want=$3 out rc
  adb exec-out screencap < /dev/null > "$n.raw" 2>/dev/null
  adb shell dumpsys window displays < /dev/null > "dumps/$n.displays.txt" 2>/dev/null
  [ "$side" = b ] && want=none
  out=$("$EMU_PY" .github/t894_logo.py "$n.raw" "dumps/$n.displays.txt" "$want" 2>&1)
  rc=$?
  say "logo $n: $out"
  if [ $rc = 2 ]; then
    proves_nothing "$n: the logo not measured ($out)"
  elif [ $rc = 0 ]; then
    say "check $n: $want on API $EMU_API: OK"
  else
    fail "check $n: not $want on API $EMU_API ($out)"
  fi
  # kept on a failure: the frame the check read
  [ $rc = 0 ] && rm -f "$n.raw"
  return 0
}

# the logo of the head on API 31+, none below
head_want() {
  if [ "${EMU_API:-0}" -ge 31 ]; then echo logo; else echo none; fi
}

emu_init
say "== the QZ logo under the display cutout (T-894)"

# the cutout before anything starts: an overlay switched mid-run restarts SystemUI (check_emu_script)
adb shell cmd overlay list < /dev/null 2>/dev/null | grep -i cutout >> "$STEPLOG"
adb shell cmd overlay enable "$CUTOUT" < /dev/null >> "$STEPLOG" 2>&1
emu_sleep 10
adb shell cmd overlay list < /dev/null 2>/dev/null | grep -q -F "[x] $CUTOUT" ||
  proves_nothing "the cutout overlay $CUTOUT not enabled"
logcat_start

for side in b h; do
  if [ "$side" = b ]; then apk=apk-base/android-debug.apk; else apk=apk-head/android-debug.apk; fi
  side_on "$side" "$apk" || continue
  say "== $side: start"
  install_apk "$apk"

  c="${side}mp"
  if start_case "$c" fakedevice_treadmill=true android_landscape_cutout_prompt_shown=true ui_modern=true ui_theme_mode=light; then
    emu_sleep 3
    shot "$c"
    logo_check "$side" "$c" "$(head_want)"
    grep -a 'cutout logo:' full_logcat.txt | tail -n 1 >> "$STEPLOG"
  fi

  c="${side}ml"
  if start_case "$c" fakedevice_treadmill=true android_landscape_cutout_prompt_shown=true ui_modern=true ui_theme_mode=light; then
    if rotate land "$c"; then
      emu_sleep 3
      shot "$c"
      logo_check "$side" "$c" none
      # back upright: the logo again (the outline sent anew on the turn)
      if rotate port "$c"; then
        emu_sleep 3
        shot "$c-back"
        logo_check "$side" "$c-back" "$(head_want)"
        grep -a 'cutout logo:' full_logcat.txt | tail -n 1 >> "$STEPLOG"
      fi
    else
      rotate port "$c"
    fi
  fi

  c="${side}cp"
  if start_case "$c" fakedevice_treadmill=true android_landscape_cutout_prompt_shown=true ui_modern=false; then
    emu_sleep 3
    shot "$c"
    logo_check "$side" "$c" none
  fi
done

finish
