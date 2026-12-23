#!/bin/bash
# Test only (T-1136, issue 6454): the Peloton question of the floating window on a new Android (API 36).
#   head (apk-head): test/t1136 = fix/floating-peloton-question + CI trim
#   base (apk-base): test/t1136-base = the same master + the same trim
# emu-split: sides
# The question comes as peloton_ask_start of the workout message of QZ (t1136-ask.js changes that field on the page: no
# Peloton class here), the answer is a touch on the screen, QZ writes peloton_start/abort_workout! to the log.
# Cases (b - base, h - head), the answer in brackets; sizes in dp, the bottom - the saved y is below the screen:
#   1 horizontal 370, classic, bottom (Yes)      2 horizontal 370, modern, middle (No)
#   3 horizontal 370, modern, bottom (Yes)       4 vertical 150x150, classic, middle (Yes)
#   5 vertical 150x150, modern, bottom (No)      6 horizontal 370, modern, the screen turned while asking (Yes)
# head: the button is inside the window, one touch answers, then the window is as before the question.
# base: the button is outside of the window and a touch on the last row of its page answers nothing.
. .github/lib.sh
. .github/qz.sh

CONF_D="app_language=en bluetooth_lastdevice_name=T1136 fakedevice_treadmill=true ui_zoom=100 log_debug=true floating_startup=true heart_rate_belt_name=Disabled floating_height_v2=210"
H="floatingwindow_type=1 floating_width_v2=370"
V="floatingwindow_type=0 floating_width_v2=150 floating_height_v2=150"
PORT=9536
WS=""

# win: the floating window of QZ, "W H X Y" in px
win() {
  adb shell dumpsys window windows < /dev/null | tr -d '\r' | awk -v p="$PKG" '
    /^  Window #/ {w=$0; own=0; ov=0}
    index($0, p) && w != "" {own=1}
    /ty=APPLICATION_OVERLAY/ {ov=1}
    /mFrame=|[^a-zA-Z]frame=\[/ && own && ov && !done[w] {
      s=$0; sub(/.*[^a-zA-Z]frame=\[|.*mFrame=\[/, "", s); split(s, a, /[^0-9-]+/)
      printf "%d %d %d %d", a[3]-a[1], a[4]-a[2], a[1], a[2]; done[w]=1; exit }'
}

page() { node .github/t1136-cdp.mjs "$WS" "$1" < /dev/null 2>&1 | tr -d '\\"'; }

# window_at <x> <y>: the saved place of the window, read by its service at the start (QZ is stopped here)
window_at() {
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
  printf '%s\n' "<?xml version='1.0' encoding='utf-8' standalone='yes' ?>" '<map>' \
    "    <int name=\"floatWindowLayoutUpdateParamX\" value=\"$1\" />" \
    "    <int name=\"floatWindowLayoutUpdateParamY\" value=\"$2\" />" '</map>' > t1136-prefs.xml
  adb push t1136-prefs.xml /data/local/tmp/t1136-prefs.xml < /dev/null > /dev/null 2>&1
  adb shell "run-as $PKG mkdir -p shared_prefs" < /dev/null > /dev/null 2>&1
  adb shell "run-as $PKG cp /data/local/tmp/t1136-prefs.xml shared_prefs/FloatingWindowGFG.xml" < /dev/null > /dev/null 2>&1
  adb shell "run-as $PKG cat shared_prefs/FloatingWindowGFG.xml" < /dev/null 2>&1 | grep -q "value=\"$2\"" ||
    { fail "window_at: FloatingWindowGFG.xml not written"; return 1; }
}

# connect <case>: the page of the floating window in the debugger of the WebView
connect() {
  local pid i
  pid=$(adb shell pidof "$PKG" < /dev/null | tr -d '\r' | awk '{print $1}')
  adb forward "tcp:$PORT" "localabstract:webview_devtools_remote_$pid" < /dev/null > /dev/null
  WS=""
  for i in 1 2 3 4 5 6 7 8 9 10; do
    WS=$(curl -s "localhost:$PORT/json/list" | tr -d '\n' |
      grep -o '"url": "[^"]*floating.htm[^"]*"[^}]*webSocketDebuggerUrl": "[^"]*' | grep -o 'ws://.*')
    [ -n "$WS" ] && return 0
    emu_sleep 2
  done
  fail "$1: no page of the floating window in the debugger"
  return 1
}

# the answers QZ got so far: by the whole log of the run, the buffer of the device drops old lines
answers() { tr -d '\r' < full_logcat.txt | grep -a -o 'peloton_[a-z]*_workout!'; }

snap() { adb exec-out screencap -p < /dev/null > "$1.png"; }

# ask_case <case> <x> <y> <yes|no> <land|port> <key=value ...>
ask_case() {
  local c=$1 px=$2 py=$3 answer=$4 rot=$5 i=0 n0 n1 rest ask after b bx by ph pw w h x y m den tx ty inside word got
  shift 5
  window_at "$px" "$py" || return 1
  # shellcheck disable=SC2086
  start_case "$c" $CONF_D "$@" || return 1
  for i in 1 2 3 4 5 6 7 8 9 10 11 12; do [ -n "$(win)" ] && break; emu_sleep 2; done
  [ -n "$(win)" ] || { fail "$c: no floating window"; snap "$c-0-no-window"; return 1; }
  emu_sleep 4
  connect "$c" || { snap "$c-0-no-page"; return 1; }
  # land: the window before the question in landscape too, then the question in portrait and the turn while asking
  [ "$rot" = land ] && { rotate land "$c" || return 1; emu_sleep 3; }
  rest=$(win)
  [ "$rot" = land ] && { rotate port "$c" || return 1; emu_sleep 3; say "   $c: portrait before the question $(win)"; }
  snap "$c-1-rest"
  n0=$(answers | wc -l)
  say "   $c: $(page "$(cat .github/t1136-ask.js)")"
  emu_sleep 4
  [ "$rot" = land ] && { say "   $c: asking in portrait $(win)"; rotate land "$c" || return 1; emu_sleep 4; }
  ask=$(win)
  [ -n "$rest" ] && [ -n "$ask" ] || { fail "$c: no floating window: rest '$rest', asking '$ask'"; return 1; }
  snap "$c-2-asking"
  i=0; word=start
  [ "$answer" = no ] && { i=1; word=abort; }
  # the middle of the button and its bottom against the part of the page seen in the window, that part h w, CSS px
  b=$(page "(function(){var b=document.querySelectorAll('#overlay button')[$i].getBoundingClientRect(),v=visualViewport;return [b.left+b.width/2-v.offsetLeft,b.top+b.height/2-v.offsetTop,b.bottom-v.offsetTop,v.height,v.width].map(Math.round).join(' ')})()")
  read -r bx by _ ph pw <<< "$b"
  read -r w h x y <<< "$ask"
  den=$(adb shell wm density < /dev/null | tr -d '\r' | tail -n 1 | grep -o '[0-9]*$')
  case "$pw" in ''|*[!0-9]*) fail "$c: no place of the button: '$b'"; return 1 ;; esac
  m=$((2 * den / 160))
  tx=$((x + m + bx * (w - 2 * m) / pw)); ty=$((y + m + by * (w - 2 * m) / pw))
  inside=yes
  [ "$ty" -lt "$((y + h))" ] || { inside=no; ty=$((y + h - m - 2)); }
  adb shell input tap "$tx" "$ty" < /dev/null
  emu_sleep 3
  snap "$c-3-touched"
  n1=$(answers | wc -l)
  got=$(answers | tail -n $((n1 - n0)) | tr '\n' ' ')
  [ "$n1" -gt "$n0" ] || got=nothing
  # the drag margins stay 5 s after the touch
  emu_sleep 6
  after=$(win)
  for i in 1 2 3 4 5; do [ "$after" = "$rest" ] && break; emu_sleep 3; after=$(win); done
  snap "$c-4-after"
  say "   $c: rest $rest | asking $ask | $answer (x y bottom, page h w) $b | inside the window: $inside | tap $tx,$ty | QZ got: $got | after the answer $after | $den dpi"
  if [ "$side" = h ]; then
    if [ "$inside" = yes ] && [ "$got" = "peloton_${word}_workout! " ]; then say "check $c: $answer answered with one touch: OK"
    else fail "check $c: $answer: inside=$inside, QZ got: $got"; fi
    if [ "$after" = "$rest" ]; then say "check $c: the window is back at $rest: OK"
    else fail "check $c: the window $after after the answer, $rest before the question"; fi
  else
    if [ "$inside" = no ] && [ "$got" = nothing ]; then say "check $c: the button is cut, no answer: OK (the defect of master)"
    else fail "check $c: base: inside=$inside, QZ got: $got - the defect is not seen"; fi
  fi
  adb forward --remove "tcp:$PORT" < /dev/null > /dev/null 2>&1
  [ "$rot" = land ] && rotate port "$c"
  return 0
}

emu_init
[ "${EMU_API:-0}" -ge 30 ] || proves_nothing "API $EMU_API: this scenario is for API 30+"
node -e 'process.exit(typeof WebSocket === "function" ? 0 : 1)' || proves_nothing "node $(node --version) has no WebSocket"
logcat_start
for side in b h; do
  if [ "$side" = b ]; then apk=apk-base/android-debug.apk; else apk=apk-head/android-debug.apk; fi
  side_on "$side" "$apk" || continue
  say "== $side: start"
  install_apk "$apk"
  adb shell appops set "$PKG" SYSTEM_ALERT_WINDOW allow < /dev/null > /dev/null 2>&1
  # shellcheck disable=SC2086
  {
    ask_case "${side}1" 20 5000 yes port $H ui_modern=false
    ask_case "${side}2" 20 1400 no port $H ui_modern=true
    ask_case "${side}3" 20 5000 yes port $H ui_modern=true
    ask_case "${side}4" 20 1400 yes port $V ui_modern=false
    ask_case "${side}5" 20 5000 no port $V ui_modern=true
    ask_case "${side}6" 20 700 yes land $H ui_modern=true
  }
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
done
finish
