#!/bin/bash
# Test only (T-1212, issue 6480): the floating window minimized to a bubble on a new Android (API 36).
#   head (apk-head): test/t1212 = feat/floating-bubble + CI trim. No base: master has no bubble to compare with.
# emu-split: sides
# Cases (all with the bubble over the system Settings, gesture navigation except the last):
#   h1 horizontal, classic: places and limits - the bubble by the side edge, not under the status or navigation bar;
#      a touch on the place of the transparent window goes to Settings (Android 12+ blocks touches under an overlay of
#      another app); a drag that starts on the bubble is not the back gesture, the same swipe beside it is; the page of
#      the window gets messages all the time; expanded - the same frame; dropped on the "x" - no overlay is left
#   h2 vertical, modern: the same
#   h3 horizontal, classic: landscape and back while minimized, opened in both
#   h4 horizontal, classic: minimized for 7 min (Chromium freezes a hidden page after 1-5 min), then the question
#   h5 horizontal, classic, three buttons: limits only
#   h6, h7 below API 30, instead of h1-h5 (no gesture navigation, no page): the window opens, minimized by the
#      button, a touch under it reaches Settings, dragged to the left edge, opened at the same frame, dropped on the "x"
. .github/lib.sh
. .github/qz.sh

CONF_D="app_language=en bluetooth_lastdevice_name=T1212 fakedevice_treadmill=true ui_zoom=100 log_debug=true floating_startup=true heart_rate_belt_name=Disabled"
H="floatingwindow_type=1 floating_width_v2=370 floating_height_v2=210"
V="floatingwindow_type=0 floating_width_v2=250 floating_height_v2=300"
PORT=9536
WS=""
DEN=420

dp() { echo $(($1 * DEN / 160)); }
# overlays: "window|bubble|target W H X Y alpha= touch= shown=" of QZ (t1212-overlays.py)
overlays() { adb shell dumpsys window windows < /dev/null | tr -d '\r' | "$EMU_PY" .github/t1212-overlays.py "$DEN"; }
get() { overlays | grep "^$1 " | head -n 1; }
all() { overlays | tr '\n' ';'; }
page() { node .github/t1136-cdp.mjs "$WS" "$1" < /dev/null 2>&1 | tr -d '\\"'; }
snap() { adb exec-out screencap -p < /dev/null > "$1.png"; }
# swipes below move or drop the bubble: overlays are compared after each one (emu-check: ok own frames)
touch_at() { adb shell input tap "$1" "$2" < /dev/null; emu_sleep 2; }  # emu-check: ok the overlay frames are compared
drag() { adb shell input swipe "$1" "$2" "$3" "$4" "${5:-900}" < /dev/null; emu_sleep 2; }  # emu-check: ok the overlay frames are compared
focus() { adb shell dumpsys window < /dev/null | tr -d '\r' | grep -m1 mCurrentFocus | sed 's/.* //'; }
# bars: the bottom of the status bar and the top of the navigation bar as the apps get them, px of the screen. The
# window of the navigation bar is higher than that with gestures (Android 16: frame 48dp, inset 24dp)
bars() {
  local top sw sh nav=24
  read -r sw sh <<< "$(frame_wh)"
  [ "$(adb shell settings get secure navigation_mode < /dev/null | tr -d '\r')" = 0 ] && nav=48
  top=$(adb shell dumpsys window windows < /dev/null | tr -d '\r' | awk '
    /^  Window #/ {w=$0}
    /[^a-zA-Z]frame=\[/ && w ~ /StatusBar/ && !done {
      s=$0; sub(/.*[^a-zA-Z]frame=\[/, "", s); split(s, a, /[^0-9-]+/); print a[4]; done=1 }')
  echo "${top:-0} $((sh - $(dp $nav)))"
}
ok() { say "check $1: $2: OK"; }

nav_mode() {
  local want i m pkg
  [ "$1" = three ] && { want=0; pkg=threebutton; } || { want=2; pkg=gestural; }
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
  adb shell cmd overlay enable-exclusive --category "com.android.internal.systemui.navbar.$pkg" < /dev/null >> "$STEPLOG" 2>&1
  for i in 1 2 3 4 5 6; do
    emu_sleep 2
    m=$(adb shell settings get secure navigation_mode < /dev/null 2>/dev/null | tr -d '\r')
    [ "$m" = "$want" ] && { say "navigation $1: navigation_mode=$m"; return 0; }
  done
  fail "navigation $1: navigation_mode=$m, want $want"
  return 1
}

# window_at <x> <y>: the saved place of the window; the bubble has none of its own
window_at() {
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
  printf '%s\n' "<?xml version='1.0' encoding='utf-8' standalone='yes' ?>" '<map>' \
    "    <int name=\"floatWindowLayoutUpdateParamX\" value=\"$1\" />" \
    "    <int name=\"floatWindowLayoutUpdateParamY\" value=\"$2\" />" '</map>' > t1212-prefs.xml
  adb push t1212-prefs.xml /data/local/tmp/t1212-prefs.xml < /dev/null > /dev/null 2>&1
  adb shell "run-as $PKG mkdir -p shared_prefs" < /dev/null > /dev/null 2>&1
  adb shell "run-as $PKG cp /data/local/tmp/t1212-prefs.xml shared_prefs/FloatingWindowGFG.xml" < /dev/null > /dev/null 2>&1
  adb shell "run-as $PKG cat shared_prefs/FloatingWindowGFG.xml" < /dev/null 2>&1 | grep -q "value=\"$2\"" ||
    { fail "window_at: FloatingWindowGFG.xml not written"; return 1; }
}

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

# begin <case> <key=value ...>: the window over the first page of Settings, its page watched
begin() {
  local c=$1 i
  shift
  window_at 40 900 || return 1
  # shellcheck disable=SC2086
  start_case "$c" $CONF_D "$@" || return 1
  for i in 1 2 3 4 5 6 7 8 9 10 11 12; do [ -n "$(get window)" ] && break; emu_sleep 2; done
  [ -n "$(get window)" ] || { fail "$c: no floating window"; snap "$c-0-no-window"; return 1; }
  adb shell am force-stop com.android.settings < /dev/null
  adb shell am start -a android.settings.SETTINGS < /dev/null > /dev/null 2>&1
  emu_sleep 5
  connect "$c" || return 1
  say "   $c: $(page "$(cat .github/t1212-watch.js)")"
  emu_sleep 4
  [ "$(page 'window.__n > 0')" = true ] || { fail "$c: no messages from QZ on the page"; return 1; }
  say "   $c: at rest $(all)"
  snap "$c-1-rest"
  case "$(get window)" in *"shown=yes"*) ;;
    *) fail "$c: the window is not on the screen, the app under it hides it: $(all)"; return 1 ;; esac
}

# minimize <case>: a touch on the edge of the window (2dp around the page, so no panel of the page opens) shows the
# drag margins and the button for 5 s, a touch on the button minimizes
minimize() {
  local w h x y i
  for i in 1 2 3; do
    [ -n "$(get bubble)" ] && break   # it came after the look of the last try
    read -r _ w h x y _ <<< "$(get window)"
    [ -n "${w:-}" ] || { fail "$1: no window to minimize"; return 1; }
    adb shell "input tap $((x + w / 2)) $((y + 3)); sleep 1; input tap $((x + $(dp 20))) $((y + $(dp 20)))" < /dev/null
    emu_sleep 2
    [ -n "$(get bubble)" ] && break
    emu_sleep 6
  done
  if [ -n "$(get bubble)" ]; then
    [ "$i" = 1 ] || near minimize "$1: at try $i"
    page 'window.__gap = 0; window.__n0 = window.__n; 1' > /dev/null
    return 0
  fi
  fail "$1: no bubble after a touch on the button: $(all)"
  snap "$1-no-bubble"
  return 1
}

# page_alive <case>: messages came while minimized and still come. The time since the last one counts too: a page that
# stands has no next message to measure the pause with
page_alive() {
  local r
  r=$(page 'window.__n === undefined ? "gone" : [window.__n - window.__n0, Math.max(window.__gap, Date.now() - window.__last)].join(" ")')
  say "   $1: messages while minimized and the longest pause, ms: $r"
  case "$r" in
    [1-9]*" "[0-9]*) [ "${r#* }" -lt 15000 ] && { ok "$1" "the page got messages while minimized"; return 0; } ;;
  esac
  fail "check $1: the page was without messages: $r"
}

# closed_lines: how many times the log says that the window was closed from its bubble
closed_lines() { grep -a -c 'Floating window closed from its bubble' full_logcat.txt; }

# row_under <x1> <y1> <x2> <y2>: the middle of a row of Settings there
row_under() {
  adb shell rm -f /data/local/tmp/t1212.xml < /dev/null   # not the tree of the last case
  adb shell uiautomator dump /data/local/tmp/t1212.xml < /dev/null > /dev/null 2>&1
  adb exec-out cat /data/local/tmp/t1212.xml < /dev/null > t1212-settings.xml
  "$EMU_PY" - t1212-settings.xml "$@" <<'PY'
import sys
import xml.etree.ElementTree as E
x1, y1, x2, y2 = map(int, sys.argv[2:])
for n in E.parse(sys.argv[1]).iter('node'):
    if n.get('clickable') != 'true' or 'settings' not in (n.get('package') or ''):
        continue
    a, b, c, d = map(int, n.get('bounds')[1:-1].replace('][', ',').split(','))
    t, u = max(b, y1), min(d, y2)   # the part of the row under the window
    x, y = (max(a, x1) + min(c, x2)) // 2, (t + u) // 2
    if max(a, x1) < min(c, x2) and u - t >= 40 and d - b < 500:
        print(x, y)
        break
PY
}

expand() {
  local w h x y
  read -r _ w h x y _ <<< "$(get bubble)"
  [ -n "${w:-}" ] || { fail "$1: no bubble to touch: $(all)"; return 1; }
  touch_at $((x + w / 2)) $((y + h / 2))
  case "$(get window)" in *"alpha=1.0 touch=yes"*) [ -z "$(get bubble)" ] && return 0 ;; esac
  fail "$1: a touch on the bubble did not open the window: $(all)"
  return 1
}

# limits <case>: dragged to the top and to the bottom beside the "x": between the system bars, at the side edge
limits() {
  local c=$1 w h x y top bottom sw sh side
  read -r sw sh <<< "$(frame_wh)"
  read -r top bottom <<< "$(bars)"
  say "   $c: screen ${sw}x$sh, status bar down to $top, navigation bar from $bottom"
  [ "$top" -gt 0 ] && [ "$bottom" -gt "$top" ] || { fail "$c: no frames of the system bars"; return 1; }
  for side in left right; do
    read -r _ w h x y _ <<< "$(get bubble)"
    if [ "$side" = left ]; then drag $((x + w / 2)) $((y + h / 2)) $((w / 2)) 5
    else drag $((x + w / 2)) $((y + h / 2)) $((sw - w / 2)) $((sh - 5)); fi
    read -r _ w h x y _ <<< "$(get bubble)"
    [ -n "${w:-}" ] || { fail "$c: no bubble after the drag to the $side"; return 1; }
    snap "$c-limit-$side"
    say "   $c: dragged to the $side: ${w}x$h at $x,$y"
    if [ "$y" -ge "$top" ] && [ $((y + h)) -le "$bottom" ]; then ok "$c" "$side: $y..$((y + h)) between the bars $top..$bottom"
    else fail "check $c: $side: $y..$((y + h)) is not between the bars $top..$bottom"; fi
    [ "$side" = left ] || x=$((sw - x - w))
    if [ "$x" -ge 0 ] && [ "$x" -le "$(dp 8)" ]; then ok "$c" "$side: $x px from the edge"
    else fail "check $c: $side: $x px from the edge"; fi
  done
}

# full_case <case> <key=value ...>
full_case() {
  local c=$1 rest w h x y wx wy ww wh tx ty f0 f1 f2 after sw sh bottom closed
  begin "$@" || return 1
  rest=$(get window)
  read -r _ ww wh wx wy _ <<< "$rest"
  minimize "$c" || return 1
  snap "$c-2-bubble"
  say "   $c: minimized $(all)"
  case "$(get window)" in *"alpha=0.0 touch=no"*) ok "$c" "the window is transparent and takes no touches" ;;
    *) fail "check $c: the minimized window: $(get window)" ;; esac
  limits "$c"
  # a touch under the transparent window; the bubble is out of the way (limits left it at the bottom right)
  read -r tx ty <<< "$(row_under "$wx" "$wy" $((wx + ww)) $((wy + wh)))"
  [ -n "${ty:-}" ] || { fail "$c: no row of Settings under the window"; return 1; }
  f0=$(focus); touch_at "$tx" "$ty"; emu_sleep 2; f1=$(focus); snap "$c-3-under"
  if [ "$f0" != "$f1" ]; then ok "$c" "the touch at $tx,$ty reached Settings: $f0 -> $f1"
  else fail "check $c: the touch at $tx,$ty did not reach Settings: $f0"; fi
  # the back gesture: from the edge over the bubble - no, beside it - yes (the control)
  read -r sw sh <<< "$(frame_wh)"
  # the bubble to the middle of the edge first: Android has no back gesture at the very bottom
  read -r _ w h x y _ <<< "$(get bubble)"; drag $((x + w / 2)) $((y + h / 2)) $((sw - w / 2)) $((sh / 2))
  read -r _ w h x y _ <<< "$(get bubble)"; tx=$((x + w - 6))
  say "   $c: the bubble at the edge: $(get bubble), the swipes from x $tx"
  drag "$tx" $((y + h / 2)) $((sw / 3)) $((y + h / 2)) 250; f2=$(focus)
  if [ "$f2" = "$f1" ]; then ok "$c" "a drag from the edge over the bubble is not the back gesture"
  else fail "check $c: a drag from the edge over the bubble went back: $f1 -> $f2"; fi
  say "   $c: after that drag $(all)"
  read -r _ w h x y _ <<< "$(get bubble)"
  ty=$((sh / 4)); drag "$tx" "$ty" $((sw / 3)) "$ty" 250; f2=$(focus)
  if [ "$f2" != "$f1" ]; then ok "$c" "control: the same swipe beside the bubble goes back"
  else fail "check $c: control: the swipe beside the bubble did not go back: $f2 - the check above proves nothing"; fi
  expand "$c" || return 1
  emu_sleep 7
  after=$(get window); snap "$c-4-expanded"
  if [ "$after" = "$rest" ]; then ok "$c" "expanded: $after"; else fail "check $c: expanded $after, before $rest"; fi
  page_alive "$c"
  # dropped on the "x": 24dp over the navigation bar, 64dp high
  minimize "$c" || return 1
  read -r _ bottom <<< "$(bars)"
  read -r _ w h x y _ <<< "$(get bubble)"
  closed=$(closed_lines)
  adb shell input swipe $((x + w / 2)) $((y + h / 2)) $((sw / 2)) $((bottom - $(dp 56))) 3000 < /dev/null &  # emu-check: ok the drop on the x is checked by the overlays
  sleep 2.2; snap "$c-5-target"; wait $!
  emu_sleep 4
  if [ -z "$(all)" ] && [ "$(closed_lines)" -gt "$closed" ] &&
    [ -n "$(adb shell pidof "$PKG" < /dev/null | tr -d '\r')" ]; then ok "$c" "dropped on the x: closed, no overlay is left, QZ runs"
  else fail "check $c: dropped on the x: $(all)"; snap "$c-5-left"; fi
  adb forward --remove "tcp:$PORT" < /dev/null > /dev/null 2>&1
}

rotate_case() {
  local c=$1 b sw sh w h x y
  begin "$@" || return 1
  minimize "$c" || return 1
  # low on the portrait screen, below the bottom of the landscape one
  read -r sw sh <<< "$(frame_wh)"; read -r _ w h x y _ <<< "$(get bubble)"
  drag $((x + w / 2)) $((y + h / 2)) $((sw - w / 2)) $((sh * 3 / 4)); say "   $c: low $(get bubble)"
  rotate land "$c" || return 1
  read -r sw sh <<< "$(frame_wh)"; b=$(get bubble); read -r _ w h x y _ <<< "$b"
  snap "$c-2-land"; say "   $c: landscape ${sw}x$sh $(all)"
  if [ -n "$b" ] && [ "$x" -ge 0 ] && [ $((x + w)) -le "$sw" ] && [ "$y" -ge 0 ] && [ $((y + h)) -le $((sh - $(dp 24))) ]; then ok "$c" "landscape: the bubble is on the screen, $b"
  else fail "check $c: landscape: the bubble '$b' of ${sw}x$sh"; fi
  expand "$c" || return 1
  read -r _ w h x y _ <<< "$(get window)"; snap "$c-3-land-open"
  if [ "$w" -gt "$(dp 64)" ] && [ "$y" -lt "$sh" ]; then ok "$c" "landscape: opened ${w}x$h at $x,$y"
  else fail "check $c: landscape: opened ${w}x$h at $x,$y"; fi
  emu_sleep 6
  minimize "$c" || return 1
  rotate port "$c" || return 1
  read -r sw sh <<< "$(frame_wh)"; b=$(get bubble); read -r _ w h x y _ <<< "$b"; snap "$c-4-port"
  if [ -n "$b" ] && [ "$x" -ge 0 ] && [ $((x + w)) -le "$sw" ] && [ $((y + h)) -le "$sh" ]; then ok "$c" "portrait again: the bubble is on the screen, $b"
  else fail "check $c: portrait again: the bubble '$b' of ${sw}x$sh"; fi
  expand "$c" && ok "$c" "portrait again: opened $(get window)"
  adb forward --remove "tcp:$PORT" < /dev/null > /dev/null 2>&1
}

long_case() {
  local c=$1 i
  begin "$@" || return 1
  minimize "$c" || return 1
  page 'window.__askAt = Date.now() + 420000' > /dev/null
  for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14; do emu_sleep 30; done
  emu_sleep 12
  snap "$c-2-question"
  say "   $c: after 7 min: messages $(page 'window.__n'), the longest pause $(page 'window.__gap') ms, asked $(page 'window.__asked > 0'), $(all)"
  if [ "$(page 'window.__asked > 0 && window.__gap < 15000')" = true ]; then ok "$c" "the page was alive for 7 min and got the question"
  else fail "check $c: the page was not alive while minimized"; fi
  page_alive "$c"
  expand "$c" || return 1
  snap "$c-3-opened"
  if [ "$(page 'document.querySelectorAll("#overlay button").length > 0 && [].every.call(document.querySelectorAll("#overlay button"), function (b) { var r = b.getBoundingClientRect(); return r.height > 0 && r.bottom <= innerHeight; })')" = true ]; then ok "$c" "opened with the question"
  else fail "check $c: no question on the opened window"; fi
  adb forward --remove "tcp:$PORT" < /dev/null > /dev/null 2>&1
}

limits_case() {
  begin "$@" || return 1
  minimize "$1" || return 1
  limits "$1"
}

# old_case <case> <key=value ...>: Android older than 11
old_case() {
  local c=$1 i rest after w h x y wx wy ww wh sw sh tx ty f0 f1 t closed
  window_at 40 700 || return 1
  # shellcheck disable=SC2086
  start_case "$c" $CONF_D "${@:2}" || return 1
  for i in 1 2 3 4 5 6 7 8 9 10 11 12; do [ -n "$(get window)" ] && break; emu_sleep 2; done
  adb shell am force-stop com.android.settings < /dev/null
  adb shell am start -a android.settings.SETTINGS < /dev/null > /dev/null 2>&1
  emu_sleep 6
  rest=$(get window)
  say "   $c: at rest $(all)"
  snap "$c-1-rest"
  mkdir -p dumps; adb shell dumpsys window windows < /dev/null > "dumps/$c-windows.txt"
  [ -n "$rest" ] || { fail "$c: no floating window"; return 1; }
  case "$rest" in *"shown=yes"*) ;; *) fail "$c: the window is hidden: $rest"; return 1 ;; esac
  read -r _ ww wh wx wy _ <<< "$rest"
  minimize "$c" || return 1
  snap "$c-2-bubble"
  case "$(get window)" in *"alpha=0.0 touch=no"*) ok "$c" "minimized: $(all)" ;;
    *) fail "check $c: the minimized window: $(all)" ;; esac
  # to the left edge, low; the place of the "x" is looked up during the drag
  read -r sw sh <<< "$(frame_wh)"
  read -r _ w h x y _ <<< "$(get bubble)"
  adb shell input swipe $((x + w / 2)) $((y + h / 2)) $((w / 2)) $((sh / 2 + 200)) 4000 < /dev/null &  # emu-check: ok the overlay frames are compared
  sleep 1; t=""
  for i in 1 2 3 4 5 6 7 8; do t=$(get target); [ -n "$t" ] && break; sleep 0.4; done
  wait $!
  emu_sleep 2
  read -r _ w h x y _ <<< "$(get bubble)"
  if [ -n "${x:-}" ] && [ "$x" -ge 0 ] && [ "$x" -le "$(dp 8)" ] && [ "$y" -ge 0 ] && [ $((y + h)) -le "$sh" ]; then
    ok "$c" "dragged to the left edge: $(get bubble), the x during the drag: $t"
  else fail "check $c: dragged to the left: $(all)"; fi
  # a touch under the transparent window, right of the bubble
  read -r tx ty <<< "$(row_under $((wx + ww / 3)) "$wy" $((wx + ww)) $((wy + wh)))"
  if [ -n "${ty:-}" ]; then
    f0=$(focus); touch_at "$tx" "$ty"; emu_sleep 2; f1=$(focus); snap "$c-3-under"
    if [ "$f0" != "$f1" ]; then ok "$c" "the touch at $tx,$ty reached Settings: $f0 -> $f1"
    else fail "check $c: the touch at $tx,$ty did not reach Settings: $f0"; fi
  else fail "$c: no row of Settings under the window"; fi
  expand "$c" || return 1
  emu_sleep 7
  after=$(get window); snap "$c-4-expanded"
  if [ "$after" = "$rest" ]; then ok "$c" "expanded: $after"; else fail "check $c: expanded $after, before $rest"; fi
  minimize "$c" || return 1
  read -r _ w h x y _ <<< "$(get bubble)"
  read -r _ tx ty wx wy _ <<< "$t"
  [ -n "${wy:-}" ] || { fail "$c: the x was not seen during the drag"; return 1; }
  closed=$(closed_lines)
  adb shell input swipe $((x + w / 2)) $((y + h / 2)) $((wx + tx / 2)) $((wy + ty / 2)) 3000 < /dev/null &  # emu-check: ok the drop on the x is checked by the overlays
  sleep 2.2; snap "$c-5-target"; wait $!
  emu_sleep 4
  if [ -z "$(all)" ] && [ "$(closed_lines)" -gt "$closed" ] &&
    [ -n "$(adb shell pidof "$PKG" < /dev/null | tr -d '\r')" ]; then ok "$c" "dropped on the x: closed, no overlay is left, QZ runs"
  else fail "check $c: dropped on the x: $(all)"; snap "$c-5-left"; fi
}

emu_init
node -e 'process.exit(typeof WebSocket === "function" ? 0 : 1)' || proves_nothing "node $(node --version) has no WebSocket"
DEN=$(adb shell wm density < /dev/null | tr -d '\r' | tail -n 1 | grep -o '[0-9]*$')
case "$DEN" in ''|*[!0-9]*) proves_nothing "no density: '$DEN'" ;; esac
adb shell svc power stayon true < /dev/null
logcat_start
for side in h; do
  side_on "$side" apk-head/android-debug.apk || continue
  say "== $side: start"
  install_apk apk-head/android-debug.apk
  adb shell appops set "$PKG" SYSTEM_ALERT_WINDOW allow < /dev/null > /dev/null 2>&1
  # Settings hides the windows of other apps over itself unless this is 1 (HideNonSystemOverlayMixin, run 51840024689)
  adb shell settings put secure secure_overlay_settings 1 < /dev/null
  [ "$(adb shell settings get secure secure_overlay_settings < /dev/null | tr -d "[:space:]")" = 1 ] ||
    proves_nothing "secure_overlay_settings not written"
  if [ "${EMU_API:-0}" -lt 30 ]; then
    # shellcheck disable=SC2086
    {
      old_case "${side}6" $H ui_modern=false
      old_case "${side}7" $V ui_modern=true
    }
    adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
    continue
  fi
  nav_mode gesture || proves_nothing "no gesture navigation"
  # shellcheck disable=SC2086
  {
    full_case "${side}1" $H ui_modern=false
    full_case "${side}2" $V ui_modern=true
    rotate_case "${side}3" $H ui_modern=false
    long_case "${side}4" $H ui_modern=false
  }
  nav_mode three || proves_nothing "no three button navigation"
  # shellcheck disable=SC2086
  limits_case "${side}5" $H ui_modern=false
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
done
finish
