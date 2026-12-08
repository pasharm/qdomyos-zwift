#!/bin/bash
# Test only (T-894). The table of Dynamic Islands for lockscreen.mm: every iPhone device type of the simulator
# with the newest iOS runtime is booted, its springboard shot with and without the device mask, and the
# island measured on the difference (.github/ios_island_measure.py). The model identifier comes from the
# profile of the device type (profile.plist, modelIdentifier), the scale from its mainScreenScale.
# Output: $OUT/table.txt and the screenshots.
set -u
OUT=${OUT:-ios-island}
mkdir -p "$OUT"
python3 -m venv /tmp/islandvenv && /tmp/islandvenv/bin/pip install -q pillow || exit 1
PY=/tmp/islandvenv/bin/python

RUNTIME=$(xcrun simctl list runtimes available -j | python3 -c '
import json, sys
rts = [r for r in json.load(sys.stdin)["runtimes"] if r["platform"] == "iOS" and r["isAvailable"]]
rts.sort(key=lambda r: [int(x) for x in r["version"].split(".")])
print(rts[-1]["identifier"])
')
echo "runtime: $RUNTIME"

xcrun simctl list devicetypes -j | python3 -c '
import json, sys
for t in json.load(sys.stdin)["devicetypes"]:
    if t["name"].startswith("iPhone") and "SE" not in t["name"]:
        print(t["identifier"] + "\t" + t["bundlePath"] + "\t" + t["name"])
' > "$OUT/devicetypes.txt"
cat "$OUT/devicetypes.txt"

: > "$OUT/table.txt"
while IFS=$'\t' read -r TYPE BUNDLE NAME; do
  PLIST="$BUNDLE/Contents/Resources/profile.plist"
  MODEL=$(plutil -extract modelIdentifier raw "$PLIST" 2>/dev/null)
  SCALE=$(plutil -extract mainScreenScale raw "$PLIST" 2>/dev/null)
  echo "=== $NAME: $MODEL @$SCALE"
  if [ -z "$MODEL" ] || [ -z "$SCALE" ]; then
    echo "// $NAME: no modelIdentifier or mainScreenScale in $PLIST" | tee -a "$OUT/table.txt"
    continue
  fi
  UDID=$(xcrun simctl create "t894 $NAME" "$TYPE" "$RUNTIME" 2>/dev/null) || {
    echo "// $NAME ($MODEL): not supported by $RUNTIME" | tee -a "$OUT/table.txt"
    continue
  }
  xcrun simctl boot "$UDID" && xcrun simctl bootstatus "$UDID" -b > /dev/null || {
    echo "// $NAME ($MODEL): did not boot" | tee -a "$OUT/table.txt"
    xcrun simctl delete "$UDID"
    continue
  }
  sleep 5
  SAFE=$(echo "$NAME" | tr ' ' '_')
  xcrun simctl io "$UDID" screenshot --mask black "$OUT/$SAFE-mask.png" > /dev/null 2>&1
  xcrun simctl io "$UDID" screenshot --mask ignored "$OUT/$SAFE-plain.png" > /dev/null 2>&1
  "$PY" .github/ios_island_measure.py "$OUT/$SAFE-mask.png" "$OUT/$SAFE-plain.png" "$MODEL" "$SCALE" "$NAME" \
    | tee -a "$OUT/table.txt"
  xcrun simctl shutdown "$UDID"
  xcrun simctl delete "$UDID"
done < "$OUT/devicetypes.txt"

echo "=== table"
cat "$OUT/table.txt"
{
  echo '```'
  cat "$OUT/table.txt"
  echo '```'
} >> "${GITHUB_STEP_SUMMARY:-/dev/null}"
