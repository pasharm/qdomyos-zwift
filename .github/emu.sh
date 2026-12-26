#!/bin/bash
# Test only (T-1245): the step "Connect <app> to QZ" of the setup wizard (Wizard.qml) and the compatibility
# modes that the choice of the app writes. The walk to the app step - by the scenario of T-575
# (notes/emu/t575-scripts), its anchors seen in the dumps of run 44040809621.
# Sides: b - origin/master (no such step: Bike Resistance Level goes straight to Close), h - the PR head.
# Cases: ?c-rouvy, ?l-rouvy, hd-rouvy (looks: c classic, l modern light, d modern dark); hl-bike, hl-run,
# hl-row - one trainer, several apps one after another by Back; hc-big, hl-big - text at 170 %.
. .github/lib.sh
. .github/qz.sh

look_conf() {
  case $1 in
    c) echo "ui_modern=false" ;;
    l) echo "ui_modern=true ui_theme_mode=light" ;;
    d) echo "ui_modern=true ui_theme_mode=dark" ;;
  esac
}

bottom() {
  scroll_to "$2" 12 "${@:3}" || { fail "$1: '$2' not reached at the page bottom"; return 1; }
}

# want_key <case> <key> <value>: the value QZ wrote to qz.conf; asked every 3 s up to 60 s - Settings writes late
want_key() {
  local c=$1 k=$2 v=$3 got="" i
  for i in $(seq 20); do
    got=$(adb shell "run-as $PKG cat '$CONF'" < /dev/null 2>/dev/null | tr -d '\r' | grep -a "^$k=" | tail -1)
    [ "$got" = "$k=$v" ] && { say "check $c: $k=$v written (look $i): OK"; return 0; }
    emu_sleep 3
  done
  fail "check $c: $k: want $v, got '${got:-no such key}'"
}

# to_app <case> <type>: drawer - Wizard - Start - First-time setup - <type> - device - units - profile - heart
# rate - the step with the apps
to_app() {
  local c=$1 type=$2
  open_drawer '^Wizard$' || { fail "$c: the drawer not opened"; return 1; }
  tap_ui '^Wizard$' '^Start$' --land-below || { fail "$c: the wizard not opened"; return 1; }
  bottom "$c" '^Start$' || return 1
  tap_ui '^Start$' '^First-time setup(, .+)?$' || { fail "$c: no step 1"; return 1; }
  tap_ui '^First-time setup(, .+)?$' '^Bike$' || { fail "$c: no device type step"; return 1; }
  tap_ui "^$type\$" '^Refresh$' || { fail "$c: no device step"; return 1; }
  bottom "$c" '^Next$' || return 1
  tap_ui '^Next$' '^(Metric|Imperial)$' || { fail "$c: no unit step"; return 1; }
  bottom "$c" '^Next$' || return 1
  tap_ui '^Next$' '^(750|75[.,]0)$' || { fail "$c: no profile step"; return 1; }
  bottom "$c" '^Next$' || return 1
  # at 170 % Apple Watch may lie at the page bottom with real bounds: look below for the landing
  local lb=""
  case $c in *-big) lb=--land-below ;; esac
  # shellcheck disable=SC2086
  tap_ui '^Next$' '^Apple Watch(, .+)?$' $lb || { fail "$c: no heart rate step"; return 1; }
  # at 170 % the classic page of master may end above its Next (seen on iOS, T-1250): on by the watch, to the same
  # step; the survey shows whether Next is there
  if [ -n "$lb" ]; then
    survey_page "$c-heart" 6
    scroll_top
    bottom "$c" '^Apple Watch(, .+)?$' || return 1
    tap_ui '^Apple Watch(, .+)?$' '^Peloton$' || { fail "$c: no app step"; return 1; }
    return 0
  fi
  bottom "$c" '^Next$' || return 1
  tap_ui '^Next$' '^Peloton$' || { fail "$c: no app step"; return 1; }
}

# walk <case> <look> <type> [conf key=value ...]: QZ started and the wizard walked to the step with the apps
walk() {
  local c=$1 l=$2 type=$3
  shift 3
  # weight=75: the profile landing is the weight field (T-069). A fake treadmill: the home page without the wizard
  # shellcheck disable=SC2046
  start_case "$c" fakedevice_treadmill=true weight=75 age=35 $(look_conf "$l") "$@" || return 1
  to_app "$c" "$type"
}

# pick <case> <app>: the app - Bike Resistance Level (value 18, Wizard.qml zwiftComponent) - its Next on the screen
pick() {
  bottom "$1" "^$2\$" || return 1
  tap_ui "^$2\$" '^18$' || { fail "$1: no Bike Resistance Level step after $2"; return 1; }
  bottom "$1" '^Next$'
}

# guide <case> <app> <frame> <card regex> <last step regex>: the app picked, its guide checked
guide() {
  local c=$1 app=$2 f="$1-$3" card=$4 last=$5
  pick "$c" "$app" || return 1
  # the guide has Next too: its landing is the card
  tap_ui '^Next$' "$card" || { fail "$f: no guide step"; return 1; }
  still
  shot "$f-1"
  expect "$f-1" "$card" "the card with the name of QZ"
  expect "$f-1" '^1\. Take a screenshot of this page\. .+' "step 1"
  bottom "$c" "$last" || return 1
  still
  shot "$f-2"
  expect "$f-2" "$last" "the last step"
}

# again <case>: from the guide back to the apps. --below 251: the header has its own Back in the modern look
again() {
  bottom "$1" '^Back$' --below 251 || return 1
  tap_ui '^Back$' '^18$' --below 251 || { fail "$1: Back of the guide"; return 1; }
  bottom "$1" '^Back$' --below 251 || return 1
  tap_ui '^Back$' '^Zwift$' --below 251 || { fail "$1: Back of Bike Resistance Level"; return 1; }
  scroll_top
}

# no_guide <case> <app>: no step for this pair, Next lands on Close of the last page (the last pick of a case)
no_guide() {
  pick "$1" "$2" || return 1
  tap_ui '^Next$' '^Close$' --land-below || { fail "$1: Next did not land on the last page"; return 1; }
  say "check $1: no guide for $2: OK"
}

# the_end <case>: Next of the guide - the last page
the_end() {
  bottom "$1" '^Next$' || return 1
  tap_ui '^Next$' '^Close$' --land-below || { fail "$1: Next of the guide"; return 1; }
  say "check $1: the guide leads to the last page: OK"
}

AVANTI='^In Rouvy, look for ELITE AVANTI 01234 W$'
TWICE='^5\. Select ELITE AVANTI twice: .+'
KICKR='^In Zwift, look for Wahoo KICKR 0000$'
KICKR_AS='^3\. In Zwift, select Wahoo KICKR as .+'
TPV='^In TrainingPeaks Virtual, look for The name of this device$'
TPV_AS='^2\. In TrainingPeaks Virtual, .+'

# rouvy <side> <look>: the main case; on master no guide, MyWhoosh Compatibility on
rouvy() {
  local c="$1$2-rouvy" pre=""
  # the head has to turn it off, master to turn it on: each starts from the other value
  [ "$1" = h ] && pre=wahoo_rgt_dircon=true
  # shellcheck disable=SC2086
  walk "$c" "$2" Bike $pre || return 1
  if [ "$1" = b ]; then
    no_guide "$c" Rouvy && want_key "$c" wahoo_rgt_dircon true
    return
  fi
  guide "$c" Rouvy rouvy "$AVANTI" "$TWICE" || return 1
  want_key "$c" rouvy_compatibility true
  want_key "$c" wahoo_rgt_dircon false
  the_end "$c"
}

# bike: one app after another in one wizard - the modes of the last choice stay, not of the first
bike() {
  local c=hl-bike
  walk $c l Bike rouvy_compatibility=true wahoo_rgt_dircon=true || return 1
  guide $c Zwift zwift "$KICKR" "$KICKR_AS" || return 1
  want_key $c rouvy_compatibility false
  want_key $c wahoo_rgt_dircon false
  again $c || return 1
  guide $c MyWhoosh mywhoosh '^In MyWhoosh, look for Wahoo KICKR 0000$' '^5\. MyWhoosh on Android shows .+' || return 1
  want_key $c wahoo_rgt_dircon true
  again $c || return 1
  guide $c 'TrainingPeaks Virtual' tpv "$TPV" "$TPV_AS" || return 1
  again $c || return 1
  no_guide $c Fulgaz
}

run() {
  local c=hl-run
  walk $c l Treadmill dircon_id=7 wahoo_rgt_dircon=true || return 1
  guide $c Zwift zwift '^In Zwift, look for Wahoo TREAD 0007$' '^3\. In Zwift, select Wahoo TREAD as .+' || return 1
  want_key $c wahoo_rgt_dircon false
  again $c || return 1
  guide $c Kinomap kinomap '^In Kinomap, look for The name of this device$' '^4\. Select this device\.$' || return 1
  want_key $c wahoo_rgt_dircon true
  again $c || return 1
  no_guide $c Rouvy
}

row() {
  local c=hl-row
  walk $c l Rower virtual_device_rower_pm5=true || return 1
  guide $c Zwift zwift "$KICKR" "$KICKR_AS" || return 1
  want_key $c virtual_device_rower false
  want_key $c virtual_device_rower_pm5 true
  again $c || return 1
  guide $c EXR exr '^In EXR, look for The name of this device$' '^3\. In EXR, select this device as the rower\.$' || return 1
  want_key $c virtual_device_rower true
  want_key $c virtual_device_rower_pm5 false
  the_end $c
}

# large_card <case>: the text is really large. The card of the guide is 269 px high at 100 % (560 dpi, both looks,
# API 30 and 35, run 51963108161, where 1.7 in place of 170 left the text as it was and every label check passed)
large_card() {
  local y h
  y=$(grep -o 'content-desc="In Rouvy, look for [^>]*' "dumps/$1-rouvy-1.xml" | grep -o 'bounds="[^"]*"' \
    | tr -c '0-9\n' ' ' | head -1)
  # shellcheck disable=SC2086
  set -- "$1" $y
  h=$(( ${5:-0} - ${3:-0} ))
  if [ "$h" -gt 320 ]; then say "check $1: the card is $h px high, 269 at 100 %: OK"
  else fail "check $1: the card is $h px high: the text is not at 170 %"; fi
}

# big <look>: text at 170 %, the longest name of an app. ui_text_scale is in per cent
big() {
  local c="h$1-big"
  walk "$c" "$1" Bike ui_text_scale_system=false ui_text_scale=170 || return 1
  survey_page "$c-apps" 12
  scroll_top
  guide "$c" Rouvy rouvy "$AVANTI" "$TWICE" || return 1
  large_card "$c"
  again "$c" || return 1
  guide "$c" 'TrainingPeaks Virtual' tpv "$TPV" "$TPV_AS"
}

emu_init
logcat_start
for side in b h; do
  if [ "$side" = b ]; then apk=apk-base/android-debug.apk; else apk=apk-head/android-debug.apk; fi
  side_on "$side" "$apk" || continue
  say "== $side: start"
  install_apk "$apk"
  rouvy "$side" c
  rouvy "$side" l
  [ "$side" = h ] || continue
  rouvy h d
  bike
  run
  row
  big c
  big l
done

qml_quiet 'Wizard'
finish
