#!/bin/bash
# Test only (T-622): the time wheels of the workout editor in the modern look (time-wheel.js) - before (base:
# master) and after (head: feat/modern-editor-time-wheel). A tap on Duration (hh:mm:ss) or Pace (mm:ss) opens
# the wheels in the dialog of the editor; OK writes the picked text into the field, Cancel and Back close.
# The classic look keeps the text field: a tap brings the keyboard. Base: told only - the frames are the
# "before" of the PR picture.
# Cases <side><what><look>: w - Duration, the wheels turned by a swipe, OK; look l light, d dark, c classic.
# Head only: hpl - Pace, Cancel and OK keep 6:19, Back closes the wheels and not the editor; hzl - text 170 %
# (font_scale 1.7, the textZoom of the WebView): the wheels and the buttons inside the screen; hal - the
# accessibility action of a screen reader (ACTION_SCROLL_FORWARD on the slider "min") turns the minutes;
# htl (API 33+) - the real TalkBack on the wheel, told (what it says).
# Not here (the phone): iOS (the simulator of the iOS job).
# The sides do not look at each other: each on its own emulator (the editor cases took 2-4 min in the T-595 run
# 44731988328; 10 cases of both sides in one job would come near the limit of 48 min)
# emu-split: sides

. .github/lib.sh
. .github/qz.sh

# The field in the dump: the EditText of its value (base, classic), or on the head in the modern look the
# button over it, named "<label>, <value>" (the field itself is aria-hidden there)
DUR='^(Duration, )?'
PACE='^(Pace \(min/km\), )?'

# conf_of <look>: the keys of the look - c classic, l modern light, d modern dark
conf_of() {
  case $1 in
    c) echo "ui_modern=false" ;;
    l) echo "ui_modern=true ui_theme_mode=light" ;;
    d) echo "ui_modern=true ui_theme_mode=dark" ;;
  esac
}

# wheels_of <shot>: the wheels in the frame dump, a line each "class|text|desc|x1 y1 x2 y2" - nodes of a
# SeekBar class or named hours/min/sec (how Chrome 83 gives role=slider to the tree is read from here)
wheels_of() {
  "$EMU_PY" - "dumps/$1.xml" << 'EOF'
import sys
import xml.etree.ElementTree as ET
try:
    root = ET.parse(sys.argv[1]).getroot()
except Exception:
    sys.exit(0)
for n in root.iter('node'):
    cls = n.get('class') or ''
    text = (n.get('text') or '').strip()
    desc = (n.get('content-desc') or '').strip()
    # aria-valuetext reads "min: 5" (the wheel of the settings): the colon off the word
    words = [w.rstrip(':') for w in (text + ' ' + desc).split()]
    if 'SeekBar' in cls or any(w in ('hours', 'min', 'sec') for w in words):
        b = (n.get('bounds') or '').replace('][', ' ').strip('[]').replace(',', ' ')
        print('%s|%s|%s|%s' % (cls, text, desc, b))
EOF
}

# open_field <case> <regex>: a tap on the field (its EditText) - the wheels or the keyboard after it
open_field() {
  local c=$1
  if ! find_ui "$2" --first; then
    fail "$c: the field '$2' not on the screen ($EMU_WHY)"
    shot "$c-0-no-field" now
    return 1
  fi
  set -- $EMU_AT
  say "tap the field at $1 $2"
  adb shell input tap "$1" "$2" < /dev/null > /dev/null 2>&1
  emu_sleep 2
  still
}

# tap_at <regex>: a tap on a control of the dump now
tap_at() {
  find_ui "$1" --first || { fail "'$1' not on the screen ($EMU_WHY)"; return 1; }
  set -- $EMU_AT
  adb shell input tap "$1" "$2" < /dev/null > /dev/null 2>&1
  emu_sleep 2
  still
}

# wheels_open <side> <shot> <look>: head modern - the dialog with OK and no keyboard; else told (base) or the
# keyboard and no OK (head classic). 0 - the wheels are open
wheels_open() {
  local side=$1 s=$2 look=$3 ok=no kb=no
  shot "$s"
  find_ui '^OK$' --first && ok=yes
  ime_shown && kb=yes
  wheels_of "$s" >> "$STEPLOG"
  if [ "$side" = b ]; then
    say "before $s: OK $ok, keyboard $kb"
    hide_keyboard
    return 1
  fi
  if [ "$look" = c ]; then
    if [ "$ok" = no ]; then
      say "check $s: classic - no wheels (keyboard $kb): OK"
    else
      fail "check $s: classic - the wheels opened"
    fi
    hide_keyboard
    return 1
  fi
  if [ "$ok" = yes ] && [ "$kb" = no ]; then
    say "check $s: the wheels open, no keyboard: OK"
    return 0
  fi
  fail "check $s: wheels (OK) $ok, keyboard $kb - the wheels and no keyboard expected"
  hide_keyboard
  return 1
}

# wheel_of <shot> <label>: the line of wheels_of for the wheel <label> ("min" in "min" or "min: 5")
wheel_of() {
  wheels_of "$1" | awk -F'|' -v l="$2" '{ s = " " $2 " " $3 " "; gsub(/:/, " ", s); if (index(s, " " l " ")) { print; exit } }'
}

# value_of <shot> <label>: the value of the wheel <label> in the dump (its text or description: "min: 5",
# "05"), two digits as in the field; empty - not readable
value_of() {
  wheel_of "$1" "$2" | awk -F'|' '{ s = $2 " " $3; if (match(s, /[0-9]+/)) { printf "%02d\n", substr(s, RSTART, RLENGTH) + 0; exit } }'
}

# want_field <shot> <regex> <what>: the field shows the value
want_field() {
  if find_ui "$2" --first; then
    say "check $1: $3: OK"
  else
    fail "check $1: $3 - '$2' not on the screen ($EMU_WHY)"
  fi
}

# editor <case> <look> [keys]: the editor with a new treadmill interval (Duration 00:05:00, speed 9.5, Pace 6:19)
editor() {
  local c=$1 look=$2
  shift 2
  start_case "$c" $(conf_of "$look") fakedevice_treadmill=true android_documents_folder=true "$@" || return 1
  open_drawer '^Workout Editor$' && tap_ui '^Workout Editor$' '^Add Interval$' 40 || return 1
  emu_sleep 3
  tap_ui '^New$' "${DUR}00:05:00\$" 20 || return 1
  emu_sleep 2
  still
  shot "$c-1-editor"
}

# duration <side> <look>: the wheels of Duration turned by a swipe on the minutes, OK - the field and the line
# of the workout show it
duration() {
  local side=$1 look=$2 c="$1w$2" w m x1 y1 x2 y2 x h
  editor "$c" "$look" || return 1
  open_field "$c" "${DUR}00:05:00\$" || return 1
  wheels_open "$side" "$c-2-open" "$look" || { back_to "$HOME_RX" 20; return 0; }
  w=$(wheel_of "$c-2-open" min)
  if [ -z "$w" ]; then
    fail "$c: the minutes wheel not in the dump"
    back_to "$HOME_RX" 20
    return 1
  fi
  read -r x1 y1 x2 y2 <<< "${w##*|}"
  x=$(((x1 + x2) / 2)); h=$((y2 - y1))
  # two rows and a half up (a row is a fifth of the wheel): the minutes go on by 2 or 3
  swipe_xy "$x" $((y1 + h * 4 / 5)) "$x" $((y1 + h * 3 / 10)) 600
  emu_sleep 2
  still
  shot "$c-3-turned"
  m=$(value_of "$c-3-turned" min)
  say "$c: minutes after the swipe '${m:-not readable}'"
  tap_at '^OK$' || return 1
  shot "$c-4-ok"
  if find_ui '^OK$' --first; then
    fail "check $c-4-ok: the wheels still open after OK"
  fi
  if [ -n "$m" ]; then
    [ "$m" = 05 ] && fail "check $c-3-turned: the swipe did not turn the minutes (05)"
    want_field "$c-4-ok" "${DUR}00:$m:00\$" "Duration 00:$m:00 in the field"
    # the whole line: "Treadmill • Duration 7:00 • 1 intervals" (uifind matches the label whole); it is below
    # the bottom of the screen after OK on API 35 (bounds [0,0][0,0], run 48171044319) - taken from the dump there
    if find_ui ".* Duration ${m#0}:00 .*" --first || uifind ui.xml --offscreen ".* Duration ${m#0}:00 .*" > /dev/null; then
      say "check $c-4-ok: the line of the workout says ${m#0}:00: OK"
    else
      fail "check $c-4-ok: the line of the workout does not say ${m#0}:00"
    fi
  elif find_ui "${DUR}00:05:00\$" --first; then
    fail "check $c-4-ok: the field still 00:05:00 (the minutes not readable in the dump)"
  else
    want_field "$c-4-ok" "${DUR}00:[0-9][0-9]:00\$" 'the field took a new hh:mm:ss'
  fi
  back_to "$HOME_RX" 20
}

# pace <case>: Pace 6:19 - Cancel and OK keep it (6:19 -> 6:19, speed 9.5); Back closes the wheels, the editor stays
pace() {
  local c=$1
  editor "$c" l || return 1
  open_field "$c" "${PACE}6:19\$" || return 1
  wheels_open h "$c-2-open" l || { back_to "$HOME_RX" 20; return 0; }
  local mm ss
  mm=$(value_of "$c-2-open" min); ss=$(value_of "$c-2-open" sec)
  if [ "$mm:$ss" = 06:19 ]; then
    say "check $c-2-open: the wheels at 06:19: OK"
  elif [ -n "$mm" ] && [ -n "$ss" ]; then
    fail "check $c-2-open: the wheels at $mm:$ss, 06:19 expected"
  else
    near wheels "$c-2-open: the values not read from the dump ('$mm' '$ss')"
  fi
  tap_at '^Cancel$' || return 1
  shot "$c-3-cancel"
  find_ui '^OK$' --first && fail "check $c-3-cancel: the wheels still open after Cancel"
  want_field "$c-3-cancel" "${PACE}6:19\$" 'Cancel keeps 6:19'
  open_field "$c" "${PACE}6:19\$" || return 1
  tap_at '^OK$' || return 1
  shot "$c-4-ok"
  want_field "$c-4-ok" "${PACE}6:19\$" 'OK unturned keeps 6:19'
  want_field "$c-4-ok" '^9\.5$' 'the speed stays 9.5'
  open_field "$c" "${PACE}6:19\$" || return 1
  find_ui '^OK$' --first || { fail "$c: the wheels not open for Back"; return 1; }
  adb shell input keyevent 4 < /dev/null > /dev/null 2>&1
  emu_sleep 2
  still
  shot "$c-5-back"
  if find_ui '^OK$' --first; then
    fail "check $c-5-back: Back did not close the wheels"
  elif find_ui '^Add Interval$' --first; then
    say "check $c-5-back: Back closed the wheels, the editor stays: OK"
  else
    fail "check $c-5-back: after Back the editor is gone"
  fi
  back_to "$HOME_RX" 20
}

# zoom <case>: text 170 % - every wheel and OK, Cancel inside the screen
zoom() {
  local c=$1 W H bad=0 line b
  case_on "$c" zoom || { say "== $c: skipped (zoom; cases: $EMU_CASES)"; return 1; }
  adb shell settings put system font_scale 1.7 < /dev/null > /dev/null 2>&1
  say "$c: font_scale $(adb shell settings get system font_scale < /dev/null | tr -d '\r')"
  if editor "$c" l && open_field "$c" "${DUR}00:05:00\$" && wheels_open h "$c-2-open" l; then
    read -r W H <<< "$(frame_wh)"
    while IFS= read -r line; do
      read -r b <<< "${line##*|}"
      set -- $b
      if [ "$1" -lt 0 ] || [ "$3" -gt "$W" ] || [ "$1" = "$3" ] || [ "$2" -lt 0 ] || [ "$4" -gt "$H" ] || [ "$2" = "$4" ]; then
        bad=1
        say "$c: out of the screen ($W x $H): $line"
      fi
    done <<< "$(wheels_of "$c-2-open")"
    [ -z "$(wheels_of "$c-2-open")" ] && { bad=1; say "$c: no wheels in the dump"; }
    for b in '^OK$' '^Cancel$'; do
      find_ui "$b" --first || { bad=1; say "$c: $b not on the screen ($EMU_WHY)"; }
    done
    if [ $bad = 0 ]; then
      say "check $c-2-open: 170 % - the wheels, OK and Cancel inside the screen: OK"
    else
      fail "check $c-2-open: 170 % - a part of the wheels out of the screen"
    fi
    back_to "$HOME_RX" 20
  fi
  adb shell settings put system font_scale 1.0 < /dev/null > /dev/null 2>&1
}

# a11y <case>: two ACTION_SCROLL_FORWARD on the minutes wheel (what TalkBack sends on its adjust gesture) - the
# minutes 05 -> 07, OK writes 00:07:00. By the point of the wheel (fwd@): the driver finds names by content
# description, and Chrome puts the name of a WebView node into its text (dumps of notes/emu, review of the scenario).
# Whether Chrome turns a scroll action on an ARIA slider into the arrow keys is what the case finds out:
# drv/<case>-fwd.txt says if the action was taken
a11y() {
  local c=$1 m w x1 y1 x2 y2
  editor "$c" l || return 1
  a11y_build || { fail "$c: no A11yDriver"; return 1; }
  open_field "$c" "${DUR}00:05:00\$" || return 1
  wheels_open h "$c-2-open" l || { back_to "$HOME_RX" 20; return 0; }
  w=$(wheel_of "$c-2-open" min)
  if [ -z "$w" ]; then
    fail "$c: the minutes wheel not in the dump"
    back_to "$HOME_RX" 20
    return 1
  fi
  read -r x1 y1 x2 y2 <<< "${w##*|}"
  drv "$c-fwd" list "fwd@$(((x1 + x2) / 2)),$(((y1 + y2) / 2))" 'sleep:800' "fwd@$(((x1 + x2) / 2)),$(((y1 + y2) / 2))" 'sleep:800'
  still
  shot "$c-3-fwd"
  m=$(value_of "$c-3-fwd" min)
  say "$c: minutes after two scroll-forward actions '${m:-not readable}'"
  # the step is Chrome's (a twentieth of the range for a slider, by memory - not checked): more than 05 is the check
  if [ -z "$m" ] || [ "$((10#$m))" -le 5 ]; then
    fail "check $c-3-fwd: two scroll-forward actions did not turn the minutes ('${m:-not readable}')"
  else
    say "check $c-3-fwd: two scroll-forward actions turned the minutes to $m: OK"
  fi
  tap_at '^OK$' || return 1
  shot "$c-4-ok"
  [ -n "$m" ] && want_field "$c-4-ok" "${DUR}00:$m:00\$" "the field took 00:$m:00 of the wheel"
  back_to "$HOME_RX" 20
}

# talkback <case>: the real TalkBack - its double tap on the button of Duration opens the wheels (a double tap on a
# text field only focuses it, no click: the reason of the button); then what it says on the minutes and what its
# swipes up and down do there (told)
talkback() {
  local c=$1 nx ny bx by w mx my x1 y1 x2 y2 i up
  case_on "$c" talkback || { say "== $c: skipped (talkback; cases: $EMU_CASES)"; return 1; }
  [ "${EMU_API:-0}" -ge 34 ] || { say "== $c: skipped (TalkBack gestures of the driver from API 34)"; return 1; }
  a11y_build || { fail "$c: no A11yDriver"; return 1; }
  # Without TalkBack: the places of New, of the Duration button and of the minutes wheel (the driver finds names
  # by content description, Chrome gives the name of a WebView node as text - so by the point, touchat)
  editor "$c" l || return 1
  find_ui '^New$' --first || { fail "$c: New not on the screen ($EMU_WHY)"; return 1; }
  read -r nx ny _ <<< "$EMU_AT"
  find_ui "${DUR}00:05:00\$" --first || { fail "$c: the Duration field not on the screen ($EMU_WHY)"; return 1; }
  read -r bx by _ <<< "$EMU_AT"
  open_field "$c" "${DUR}00:05:00\$" || return 1
  wheels_open h "$c-2-open" l || { back_to "$HOME_RX" 20; return 0; }
  w=$(wheel_of "$c-2-open" min)
  [ -n "$w" ] || { fail "$c: the minutes wheel not in the dump"; return 1; }
  read -r x1 y1 x2 y2 <<< "${w##*|}"
  mx=$(((x1 + x2) / 2)); my=$(((y1 + y2) / 2))
  # TalkBack before QZ, as a user has it; with TalkBack on no dump and no frame of lib.sh until tb_off - a dump
  # switches TalkBack off (T-565 scenario, tb_start; the first run of this case: a blank frame, no node focused)
  adb shell am force-stop "$PKG" < /dev/null > /dev/null 2>&1
  emu_sleep 2
  tb_on
  adb shell am start -n "$PKG/$PKG.CustomQtActivity" < /dev/null > /dev/null 2>&1
  up=no
  for i in 1 2 3 4 5 6; do
    drv "$c-wait$i" --keep 'sleep:4000' 'find:Main menu'
    grep -a -q "^find:Main menu: '" "drv/$c-wait$i.txt" && { up=yes; break; }
  done
  if [ $up = yes ]; then
    drv "$c-tb-nav" --keep 'touch:Main menu' 'dtap:Main menu' 'sleep:2500' 'touch:Workout Editor' 'dtap:Workout Editor' \
      'sleep:8000' "touchat:$nx,$ny" 'sleep:1500' 'dtap' 'sleep:3000'
    # what TalkBack says on the Duration button ("said:"), its double tap, then the tree: the wheels are open when
    # three SeekBar nodes are in it
    drv "$c-tb-open" --keep "touchat:$bx,$by" 'sleep:2000' 'focused' 'dtap' 'sleep:3000' 'list'
    if [ "$(grep -a -c 'class=android.widget.SeekBar' "drv/$c-tb-open.txt")" -ge 3 ]; then
      say "check $c-tb-open: the double tap of TalkBack on Duration opened the wheels: OK"
      # the minutes wheel: what TalkBack says on it, and two swipes up - its adjust gesture (told: read after tb_off)
      drv "$c-tb" --keep "touchat:$mx,$my" 'sleep:2000' 'focused' 'swipe:up' 'sleep:1500' 'swipe:up' 'sleep:2000' 'focused'
    else
      fail "check $c-tb-open: the double tap of TalkBack on Duration did not open the wheels (no SeekBar in the tree)"
    fi
  else
    fail "$c: QZ did not reach the TalkBack tree ('Main menu' not found)"
  fi
  mkdir -p tbshots
  adb pull /data/local/tmp/tbshots "tbshots/$c" < /dev/null >> "$STEPLOG" 2>&1
  tb_off
  emu_sleep 3
  still
  shot "$c-3-tb"
  wheels_of "$c-3-tb" >> "$STEPLOG"
  say "$c: minutes after the swipes of TalkBack '$(value_of "$c-3-tb" min)' (told; 05 - not turned)"
  back_to "$HOME_RX" 20
}

emu_init
# adb root (tb_on of htl) restarts adbd and cuts the logcat: once, before the log (as the T-565 scenario)
if [ "${EMU_API:-0}" -ge 34 ]; then
  adb root >> "$STEPLOG" 2>&1
  timeout 120 adb wait-for-device < /dev/null >> "$STEPLOG" 2>&1 || near adb "wait-for-device: no device in 120 s"
  emu_sleep 3
fi
logcat_start

for side in b h; do
  if [ "$side" = b ]; then apk=apk-base/android-debug.apk; else apk=apk-head/android-debug.apk; fi
  side_on $side "$apk" || continue
  say "== $side: start"
  install_apk "$apk"
  for look in l d c; do
    duration $side $look
  done
  if [ "$side" = h ]; then
    pace hpl
    a11y hal
    zoom hzl
    talkback htl
  fi
done

finish
