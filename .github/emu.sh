#!/bin/bash
# Test only (T-114): the settings only the classic look draws with are not shown in the modern look.
#   head (h): fix/modern-classic-theme-rows; base (b): origin/master 6884bdd53 (test/t114-base)
# The five keys are set in qz.conf to values of their own, so all of them are listed in "Changed".
# Cases <side><look><what>, look c - classic, m - modern:
#   <s><l>p - General UI Options, UI Themes: the rows of the section
#   <s><l>g - "Changed": the cards of the five settings
#   <s><l>s - the settings search for "shadow" (API 35 only, see settings_search)
#   hmt     - the look switched on the open page: modern -> classic -> modern, the rows come and go;
#             the values of the five keys are still the same in qz.conf
. .github/lib.sh
. .github/qz.sh

DEV="bluetooth_lastdevice_name=T114-NONE ui_modern_new_install_checked=true"
KEYS="theme_background_color=#102030 theme_tile_background_color=#203040 theme_tile_shadow_enabled=false theme_tile_shadow_color=#304050 theme_status_bar_background_color=#405060"
ROWS='^(Background Color|Tiles Background Color|Tiles Shadow|Tiles Shadow Color|Statusbar Background Color)(:.*)?$'
ICONS='^Tiles Icons(: .*)?$'
LINE2='^2nd line tile text size:?.*'

# shown <side> <look>: 0 - the five settings must be there
shown() { [ "$1" = b ] || [ "$2" = c ]; }

# five <shot> <where>: each of the five on the frame
five() {
  expect "$1" '^Background Color(:.*)?$' "$2: Background Color"
  expect "$1" '^Tiles Background Color(:.*)?$' "$2: Tiles Background Color"
  expect "$1" '^Tiles Shadow(: .*)?$' "$2: Tiles Shadow"
  expect "$1" '^Tiles Shadow Color(:.*)?$' "$2: Tiles Shadow Color"
  expect "$1" '^Statusbar Background Color(:.*)?$' "$2: Statusbar Background Color"
}

# both_ends <case>: the first and the last row of UI Themes on one screen, by short slow drags: --exact of
# scroll_to goes 2/3 of the screen and may carry the first row away
both_ends() {
  local i
  for i in $(seq 1 14); do
    dump || { emu_sleep 1; continue; }
    if find_ui "$LINE2" --first; then
      find_ui "$ICONS" && { settle; return 0; }
      shot "$1-0-ends" now
      fail "$1: the last row is on the screen, 'Tiles Icons' is not ($EMU_WHY)"
      return 1
    fi
    EMU_SWIPE_CHECK=0 swipe_xy 300 1600 300 1400 800
  done
  shot "$1-0-no-end" now
  fail "$1: the last row of UI Themes not reached ($EMU_WHY)"
  return 1
}

# themes_open <case>: the UI Themes section open and whole on the screen
themes_open() {
  local c=$1
  settings_open || { shot "$c-0-no-settings" now; return 1; }
  scroll_to '^General UI Options(, [^,]+)?$' 30 --exact || return 1
  tap_ui '^General UI Options(, [^,]+)?$' '^UI Themes(, [^,]+)?$|^App Language.*|^Modern interface.*' --land-below --first || return 1
  scroll_to '^UI Themes(, [^,]+)?$' 50 --exact || return 1
  tap_ui '^UI Themes(, [^,]+)?$' "$ICONS" --land-below --first || return 1
  both_ends "$c"
}

# page <side> <look> <ui_modern>
page() {
  local s=$1 l=$2 c="$1$2p"
  # shellcheck disable=SC2086
  start_case "$c" ui_modern="$3" $KEYS $DEV || return 1
  themes_open "$c" || return 1
  shot "$c-1-rows"
  # both ends of the section on one frame: a row missing between them is hidden, not off the screen
  expect "$c-1-rows" "$ICONS" "the first row of the section"
  expect "$c-1-rows" "$LINE2" "the last row of the section"
  if shown "$s" "$l"; then five "$c-1-rows" "the section"
  else expect_not "$c-1-rows" "$ROWS" "none of the five in the section"; fi
}

# changed <side> <look> <ui_modern>
changed() {
  local s=$1 l=$2 c="$1$2g" i want seen
  # shellcheck disable=SC2086
  start_case "$c" ui_modern="$3" $KEYS $DEV || return 1
  settings_search_bar "$c" || return 1
  tap_ui "$SEARCH_BAR_RX" '^Changed settings \([0-9]+\)$' 20 || { shot "$c-0-no-changed" now; fail "$c: 'Changed settings (N)' not shown"; return 1; }
  settle
  shot "$c-1-changed"
  say "$c: $(uifind ui.xml '^Changed settings \([0-9]+\)$' --name 2>/dev/null)"
  if shown "$s" "$l"; then
    scroll_to '^Background Color(:.*)?$' 15 --exact || { shot "$c-0-no-card" now; return 1; }
    for i in $(seq 1 10); do
      dump && find_ui '^Statusbar Background Color(:.*)?$' --min 120 && break
      EMU_SWIPE_CHECK=0 swipe_xy 300 1600 300 1400 800
    done
    settle
    shot "$c-2-cards"
    five "$c-2-cards" "Changed"
    return 0
  fi
  # the whole list: as many cards seen as its title counts, not only "the page stopped moving"
  want=$(uifind "dumps/$c-1-changed.xml" '^Changed settings \([0-9]+\)$' --name 2>/dev/null | tr -dc '0-9')
  : > .t114_cards
  for i in 1 2 3 4 5 6; do
    expect_not "$c-$i-changed" "$ROWS" "none of the five in Changed, screen $i"
    grep -o 'content-desc="Reset: [^"]*"' "dumps/$c-$i-changed.xml" >> .t114_cards
    seen=$(sort -u .t114_cards | grep -c .)
    if [ -n "$want" ] && [ "$seen" = "$want" ]; then
      grep -q -E 'Reset: (Background|Tiles Background|Tiles Shadow|Statusbar Background)' .t114_cards \
        && { fail "$c: a card of the five in the tree"; return 1; }
      say "check $c: all $want cards of Changed seen: OK"
      return 0
    fi
    EMU_SWIPE_CHECK=0 swipe_xy 700 1700 700 900 600
    settle
    shot "$c-$((i + 1))-changed"
  done
  fail "$c: $seen of ${want:-?} cards of Changed seen"
}

# search <side> <look> <ui_modern>
search() {
  local s=$1 l=$2 c="$1$2s" rc
  # shellcheck disable=SC2086
  start_case "$c" ui_modern="$3" $KEYS $DEV || return 1
  settings_search "$c" "tiles shadow"
  rc=$?
  [ "$rc" = 1 ] && return 1
  if shown "$s" "$l"; then
    [ "$rc" = 0 ] || { fail "check $c: 'tiles shadow' finds nothing"; return 1; }
    expect "$c-1-results" '^Tiles Shadow.*' "the search finds Tiles Shadow"
  elif [ "$rc" = 2 ]; then
    say "check $c: the search finds nothing for 'tiles shadow': OK"
  else
    expect_not "$c-1-results" '^Tiles Shadow.*' "the search does not find Tiles Shadow"
  fi
}

# conf_kept <case>: the five values in qz.conf as they were set
conf_kept() {
  local kv got
  got=$(adb shell "run-as $PKG cat '$CONF'" < /dev/null 2>/dev/null | tr -d '\r')
  for kv in $KEYS; do
    if printf '%s\n' "$got" | grep -a -F -x -q -e "$kv" -e "${kv%%=*}=\"${kv#*=}\""; then say "check $1: kept $kv: OK"
    else fail "check $1: want $kv, qz.conf has '$(printf '%s\n' "$got" | grep -a "^${kv%%=*}=")'"; fi
  done
}

# look_to <case> <true|false>: the switch "Modern interface" of the open page tapped once by its indicator
# (IndicatorOnlySwitch does not turn by the middle of the row); it must have been the other way before
look_to() {
  local rx='^Modern interface$' was now
  scroll_top || { fail "$1: the top of the page not reached"; return 1; }
  scroll_to "$rx" 15 --exact --min 100 || return 1
  settle
  dump && find_ui "$rx" --checkable --right 90 || { fail "$1: no switch '$rx' ($EMU_WHY)"; return 1; }
  # shellcheck disable=SC2086
  set -- "$1" "$2" $EMU_AT
  was=$6
  adb shell input tap "$3" "$4" < /dev/null > /dev/null 2>&1
  emu_sleep 3
  settle
  # the rows get other heights in the other look
  bring_in "$rx" 15 --checkable || { fail "$1: the switch is off the screen after the tap"; return 1; }
  dump || { fail "$1: no dump after the switch"; return 1; }
  now=$(checked_of ui.xml "$rx")
  [ "$was" != "$2" ] && [ "$now" = "$2" ] || { shot "$1-look-$2" now; fail "$1: the look $was -> $now, want $2"; return 1; }
  say "check $1: the look $was -> $now: OK"
}

# toggle: hmt
toggle() {
  local c=hmt
  # shellcheck disable=SC2086
  start_case "$c" ui_modern=true $KEYS $DEV || return 1
  themes_open "$c" || return 1
  shot "$c-1-modern"
  expect "$c-1-modern" "$ICONS" "modern: the first row"
  expect "$c-1-modern" "$LINE2" "modern: the last row"
  expect_not "$c-1-modern" "$ROWS" "modern: none of the five"
  look_to "$c" false || return 1
  scroll_to "$ICONS" 50 --exact || { shot "$c-0-classic" now; return 1; }
  both_ends "$c" || return 1
  shot "$c-2-classic"
  five "$c-2-classic" "classic on the same page"
  # ui_modern=false in the file: the app has written it, so the values below are its own
  if adb shell "run-as $PKG cat '$CONF'" < /dev/null 2>/dev/null | tr -d '\r' | grep -a -x -q 'ui_modern=false'; then
    say "check $c: qz.conf written by the app: OK"
  else fail "check $c: ui_modern=false not in qz.conf"; fi
  conf_kept "$c-classic"
  look_to "$c" true || return 1
  scroll_to "$ICONS" 50 --exact || { shot "$c-0-modern" now; return 1; }
  both_ends "$c" || return 1
  shot "$c-3-modern"
  expect "$c-3-modern" "$ICONS" "modern again: the first row"
  expect "$c-3-modern" "$LINE2" "modern again: the last row"
  expect_not "$c-3-modern" "$ROWS" "modern again: none of the five"
  conf_kept "$c"
}

emu_init
logcat_start

for side in h b; do
  if [ "$side" = b ]; then apk=apk-base/android-debug.apk; else apk=apk-head/android-debug.apk; fi
  side_on "$side" "$apk" || continue
  say "== $side: start"
  install_apk "$apk"
  for look in m c; do
    if [ "$look" = m ]; then modern=true; else modern=false; fi
    page "$side" "$look" "$modern"
    changed "$side" "$look" "$modern"
    search "$side" "$look" "$modern"
  done
  [ "$side" = h ] && toggle
done
qml_quiet 'settings|UiSettingFrames|IndicatorOnlySwitch' 'settings'
finish
