#!/bin/bash
# T-1322: builds only the watch app of QZ and saves its screens on two simulators.
# $1 - checkout of cagnulein/qdomyos-zwift, $2 - folder for the frames
set -o pipefail
ROOT=$PWD
OUT=$PWD/$2
mkdir -p "$OUT"
cd "$1/build-qdomyos-zwift-Qt_5_15_2_for_iOS-Debug" || exit 1

# test only: there is no paired phone and no heart rate sensor here, and simctl cannot tap,
# so the values go through the real handler that fills the labels
python3 - <<'EOF'
p = 'watchkit Extension/MainController.swift'
s = open(p).read()
mark = '        print("AWAKE")\n'
assert s.count(mark) == 1
s = s.replace(mark, mark + '''        DispatchQueue.main.asyncAfter(deadline: .now() + 25) {
            self.scroll(to: self.cmbSports, at: .bottom, animated: false)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 55) {
            WatchKitConnection.distance = 5.23
            WatchKitConnection.kcal = 187
            self.startButton.setTitle("Stop")
            self.cmbSports.setHidden(true)
            self.stepCountsLabel.setText("82 STEP CAD.")
            self.didReceiveHealthKitHeartRate(142)
            self.scroll(to: self.userNameLabel, at: .top, animated: false)
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 85) {
            self.scroll(to: self.distanceLabel, at: .bottom, animated: false)
        }
''')
open(p, 'w').write(s)
EOF
[ $? = 0 ] || exit 1

python3 "$ROOT/.github/drop_packages.py" qdomyoszwift.xcodeproj/project.pbxproj || exit 1
xcodebuild -version
xcodebuild -project qdomyoszwift.xcodeproj -target watchkit -configuration Debug -sdk watchsimulator \
  ARCHS=$(uname -m) ONLY_ACTIVE_ARCH=NO CODE_SIGNING_ALLOWED=NO SYMROOT="$PWD/wbuild" build > "$OUT/xcodebuild.log" 2>&1
code=$?
grep -E "error:|BUILD" "$OUT/xcodebuild.log" | head -20
[ $code = 0 ] || exit 1
APP=$(find wbuild -name watchkit.app -type d | head -1)
echo "app: $APP"

xcrun simctl list devices available -j > "$OUT/devices.json"
python3 - "$OUT/devices.json" > "$OUT/pick.txt" <<'EOF'
import json, sys
found = {}
for runtime, devices in sorted(json.load(open(sys.argv[1]))['devices'].items()):
    if 'watchOS' in runtime:
        for d in devices:
            found[d['name']] = (d['udid'], runtime.split('.')[-1])
names = sorted(found)
small = [n for n in names if '40mm' in n] or [n for n in names if '42mm' in n] or names
big = [n for n in names if 'Ultra' in n] or names[::-1]
for label, n in (('small', small[0]), ('ultra', big[-1])):
    print(label, found[n][0], found[n][1], n)
EOF
cat "$OUT/pick.txt"

while read -r label id runtime name; do
  echo "== $label: $name, $runtime"
  xcrun simctl boot "$id" < /dev/null
  perl -e 'alarm 600; exec @ARGV' xcrun simctl bootstatus "$id" -b < /dev/null | tail -1
  xcrun simctl install "$id" "$APP" < /dev/null || echo "!! install failed"
  xcrun simctl launch "$id" org.cagnulein.qdomyoszwift.watchkitapp < /dev/null || echo "!! launch failed"
  start=$SECONDS
  while [ $((SECONDS - start)) -lt 120 ]; do
    xcrun simctl io "$id" screenshot "$OUT/$label-$(printf %03d $((SECONDS - start))).png" < /dev/null > /dev/null 2>&1
    sleep 5
  done
  xcrun simctl shutdown "$id" < /dev/null
done < "$OUT/pick.txt"
ls "$OUT" | wc -l
