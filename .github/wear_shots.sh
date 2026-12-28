#!/bin/bash
# T-1322: walks through the Wear OS app and saves a frame and a ui dump of every step.
# Reconnaissance: a step that fails is printed, the run goes on.
APK=$(ls "$1"/*.apk | head -1)
OUT=$2
PKG=org.cagnulen.qdomyoszwift
mkdir -p "$OUT"
exec > >(tee "$OUT/steps.log") 2>&1

shot() {
  adb exec-out screencap -p > "$OUT/$1.png"
  adb shell uiautomator dump /sdcard/ui.xml > /dev/null 2>&1 && adb exec-out cat /sdcard/ui.xml > "$OUT/$1.xml"
  adb shell rm -f /sdcard/ui.xml
  echo "== $1: $(adb shell dumpsys window | grep -m1 mCurrentFocus)"
  grep -o ' text="[^"]\+"' "$OUT/$1.xml" 2> /dev/null | tr '\n' ' '
  echo
}

# tap <text>: the centre of the first node whose text or description is <text>, any case
tap() {
  adb shell uiautomator dump /sdcard/t.xml > /dev/null 2>&1
  adb exec-out cat /sdcard/t.xml > "$OUT/tap.tmp"
  adb shell rm -f /sdcard/t.xml
  local xy
  xy=$(python3 - "$OUT/tap.tmp" "$@" <<'EOF'
import sys
import xml.etree.ElementTree as ET
want = [w.lower() for w in sys.argv[2:]]
try:
    nodes = list(ET.parse(sys.argv[1]).iter('node'))
except ET.ParseError:
    nodes = []
for n in nodes:
    if n.get('text', '').lower() in want or n.get('content-desc', '').lower() in want:
        a, b = n.get('bounds')[1:-1].split('][')
        x1, y1 = map(int, a.split(','))
        x2, y2 = map(int, b.split(','))
        if x2 > x1 and y2 > y1:
            print((x1 + x2) // 2, (y1 + y2) // 2)
            break
EOF
)
  rm -f "$OUT/tap.tmp"
  if [ -z "$xy" ]; then echo "!! no '$*' on the screen"; return 1; fi
  echo "tap '$*' at $xy"
  adb shell input tap $xy
}

# starts the app and waits until it, or a permission question, is on top
launch() {
  adb shell am start -W -n $PKG/.MainActivity | grep -E "Status|TotalTime"
  local i
  for i in $(seq 1 40); do
    adb shell dumpsys window | grep mCurrentFocus | grep -qE "$PKG|permissioncontroller" && { echo "on top after $i"; return 0; }
    sleep 1
  done
  echo "!! the app did not come to the top"
}

service() { echo "service: $(adb shell dumpsys activity services $PKG | grep -c 'ServiceRecord.*HeartRateService') running"; }

adb logcat -c
echo "size $(adb shell wm size), density $(adb shell wm density), Android $(adb shell getprop ro.build.version.release)"
adb shell dumpsys battery unplug
adb shell input keyevent KEYCODE_WAKEUP
for i in $(seq 1 60); do
  adb shell dumpsys window | grep mCurrentFocus | grep -q TrayInit || break
  sleep 2
done
adb shell input keyevent KEYCODE_HOME
sleep 3
adb shell settings put system screen_off_timeout 600000

echo "=== first run, nothing granted"
adb install -r "$APK"
launch
sleep 6
for i in 1 2 3 4 5 6; do
  shot "a$i-first-run"
  tap "Allow" "While using the app" "Allow all the time" "OK" || break
  sleep 4
done
shot "a9-after-permissions"
service

echo "=== everything granted"
adb uninstall $PKG
adb install -g -r "$APK"
for p in BODY_SENSORS BODY_SENSORS_BACKGROUND BLUETOOTH_CONNECT ACTIVITY_RECOGNITION POST_NOTIFICATIONS; do
  adb shell pm grant $PKG android.permission.$p 2>&1 | head -1
done
launch
sleep 2
shot b1-start
sleep 8
shot b2-no-reading
adb emu sensor set heart-rate 142
sleep 6
shot b3-heart-142
adb emu sensor set heart-rate 0
sleep 5
shot b4-heart-lost
adb emu sensor set heart-rate 142
sleep 3

echo "=== STOP and START"
tap STOP
sleep 3
shot c1-stopped
service
adb shell input keyevent KEYCODE_HOME
sleep 3
shot c2-watch-face-stopped
launch
sleep 4
shot c3-reopened-after-stop
service
tap START && sleep 4
shot c4-started
service

echo "=== watch face and recents while the service runs"
adb shell input keyevent KEYCODE_HOME
sleep 4
shot d1-watch-face-running
adb shell cmd statusbar expand-notifications
sleep 3
shot d2-notifications
adb shell input keyevent KEYCODE_HOME
sleep 2

echo "=== the service is gone while the screen stays open"
launch
sleep 4
adb shell am stopservice $PKG/.HeartRateService
adb root > /dev/null 2>&1; sleep 4; adb wait-for-device
adb shell am stopservice $PKG/.HeartRateService
sleep 4
shot e1-service-gone
service

echo "=== large text"
adb shell am force-stop $PKG
adb shell settings put system font_scale 1.3
launch
sleep 6
adb emu sensor set heart-rate 142
sleep 4
shot f1-font-130
adb shell settings put system font_scale 1.0

echo "=== ambient"
adb shell am force-stop $PKG
adb shell settings put global ambient_enabled 1
adb shell settings put secure doze_always_on 1
launch
sleep 6
adb shell input keyevent KEYCODE_SLEEP
sleep 6
shot g1-ambient
adb shell dumpsys power | grep -E "mWakefulness=|Display Power"
adb shell input keyevent KEYCODE_WAKEUP
sleep 3
shot g2-awake-again

adb logcat -d -v time > "$OUT/logcat.txt"
grep -E "FATAL|AndroidRuntime: |ANR in" "$OUT/logcat.txt" | head -20
grep -E "HeartRateService|MainActivity|PrepareFragment|Can request only one" "$OUT/logcat.txt" | grep -v onSensorChanged | grep -v "Sensor type" | head -80 > "$OUT/app-log.txt"
exit 0
