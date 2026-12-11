#!/bin/bash
# Test only (T-963). Can the x86_64 simulator .app of QZ run on the xcode-27 runner (arm64, iOS 27 runtimes),
# and if it runs - does real VoiceOver (XCUIVoiceOverService through vofocus) walk its home page.
# Usage: t963_probe.sh <app> <bundle id> <out dir> <stage> [tag]
#   stage runtimes  - list the runtimes and their architectures
#   stage launch    - tag pre: every available iOS 27 runtime that lists x86_64 (boot --arch=x86_64), and one
#                     try on the newest one without it (its answer to an x86_64 app is a result too);
#                     tag uni: only runtimes that list x86_64; tag arm (an arm64-simulator .app): every iOS 27
#                     runtime, default boot arch, until QZ keeps running. Writes <out>/ok-udid.txt, ok-name.txt, ok-arch.txt
#                     for the first device where QZ keeps running
#   stage universal - for 27.2, 27.1, 27.0 until one comes: delete the installed runtime of that version (so that
#                     the universal one does not stand next to an arm64 one with the same identifier), then
#                     xcodebuild -downloadPlatform iOS -buildVersion <v> -architectureVariant universal
#   stage voiceover - vofocus runner on the device of ok-udid.txt: a session with QZ and a walk of the home page
# Every stage prints "RESULT <stage>: ..." lines; the answer is in them.
set -u
APP=$1; BID=$2; OUT=$3; STAGE=$4
mkdir -p "$OUT"
QSD=com.robertoviola-cloud.qDomyos-Zwift

runtimes() {
  xcrun simctl runtime list -v > "$OUT/runtime-list-$1.txt" 2>&1 < /dev/null || true
  xcrun simctl runtime list -j > "$OUT/runtime-images-$1.json" 2>&1 < /dev/null || true
  xcrun simctl list runtimes -j > "$OUT/runtimes-$1.json" 2>&1 < /dev/null || true
  xcrun simctl list devices available > "$OUT/devices-$1.txt" 2>&1 < /dev/null || true
  cat "$OUT/runtime-list-$1.txt"
  # one line per iOS runtime: identifier, version, architectures (from the JSON of simctl list runtimes)
  python3 - "$OUT/runtimes-$1.json" "$1" <<'EOF'
import json, sys
try:
    rts = json.load(open(sys.argv[1]))["runtimes"]
except Exception as e:
    print("RESULT runtimes %s: cannot read the JSON: %s" % (sys.argv[2], e)); sys.exit()
for r in rts:
    if r.get("platform") != "iOS":
        continue
    print("RESULT runtimes %s:" % sys.argv[2], r.get("identifier"), r.get("version"), r.get("buildversion"),
          "archs", ",".join(r.get("supportedArchitectures") or ["?"]), "available", r.get("isAvailable"))
EOF
}

boot_wait() {  # udid, tag; 10 min at most (T-785)
  xcrun simctl bootstatus "$1" -b > "$OUT/bootstatus-$2.txt" 2>&1 < /dev/null &
  local pid=$! n=0
  while kill -0 "$pid" 2>/dev/null; do
    n=$((n + 1))
    if [ "$n" -gt 600 ]; then kill "$pid" 2>/dev/null; tail -3 "$OUT/bootstatus-$2.txt"; return 1; fi
    sleep 1
  done
  wait "$pid"
}

try_device() {  # runtime id, tag, boot arch (empty = default), device type id (run 48504361795: "iPhone 17"
  # is "Incompatible device" on 27.2 - the type comes from supportedDeviceTypes of the runtime)
  local rt=$1 tag=$2 arch=$3 dt=$4 udid rc
  udid=$(xcrun simctl create "QZ VO $tag" "$dt" "$rt" 2>"$OUT/create-$tag.txt" < /dev/null) || {
    echo "RESULT launch $tag: create failed: $(tail -1 "$OUT/create-$tag.txt")"; return 1; }
  echo "device $tag: $udid ($dt) on $rt (boot arch '${arch:-default}')"
  if [ -n "$arch" ]; then
    xcrun simctl boot "$udid" --arch="$arch" > "$OUT/boot-$tag.txt" 2>&1 < /dev/null
  else
    xcrun simctl boot "$udid" > "$OUT/boot-$tag.txt" 2>&1 < /dev/null
  fi
  rc=$?
  cat "$OUT/boot-$tag.txt"
  [ "$rc" = 0 ] || { echo "RESULT launch $tag: boot failed ($rc): $(tail -1 "$OUT/boot-$tag.txt")"; return 1; }
  boot_wait "$udid" "$tag" || { echo "RESULT launch $tag: not booted in 10 min"; xcrun simctl shutdown "$udid" < /dev/null; return 1; }
  if ! xcrun simctl install "$udid" "$APP" > "$OUT/install-$tag.txt" 2>&1 < /dev/null; then
    echo "RESULT launch $tag: install failed: $(tail -2 "$OUT/install-$tag.txt" | tr '\n' ' ')"
    xcrun simctl shutdown "$udid" < /dev/null; return 1
  fi
  local data prefs
  data=$(xcrun simctl get_app_container "$udid" "$BID" data < /dev/null)
  [ -n "$data" ] || { echo "RESULT launch $tag: no data container"; xcrun simctl shutdown "$udid" < /dev/null; return 1; }
  mkdir -p "$data/Library/Preferences"
  prefs="$data/Library/Preferences/$QSD.plist"
  # the fake bike and no first-run wizard or "Try the new interface?" (as tools/ios/workflow.yml); classic look
  /usr/libexec/PlistBuddy -c 'Add :bluetooth_lastdevice_name string T963-FAKE' "$prefs"
  /usr/libexec/PlistBuddy -c 'Add :applewatch_fakedevice bool true' "$prefs"
  /usr/libexec/PlistBuddy -c 'Add :ui_modern_new_install_checked bool true' "$prefs"
  /usr/libexec/PlistBuddy -c 'Add :ui_modern bool false' "$prefs"
  /usr/libexec/PlistBuddy -c 'Add :log_debug bool true' "$prefs"
  xcrun simctl launch --terminate-running-process --stdout="$PWD/$OUT/$tag.stdout.txt" \
    --stderr="$PWD/$OUT/$tag.stderr.txt" "$udid" "$BID" > "$OUT/launch-$tag.txt" 2>&1 < /dev/null
  rc=$?
  cat "$OUT/launch-$tag.txt"
  [ "$rc" = 0 ] || { echo "RESULT launch $tag: launch failed ($rc): $(tail -2 "$OUT/launch-$tag.txt" | tr '\n' ' ')"; xcrun simctl shutdown "$udid" < /dev/null; return 1; }
  sleep 90
  xcrun simctl io "$udid" screenshot "$OUT/$tag-home.png" > /dev/null 2>&1 < /dev/null || true
  # the pid from "simctl launch" ("<bid>: <pid>"), alive after 90 s - launchctl list also keeps a job that exited
  local pid
  pid=$(sed -n "s/^$BID: \([0-9][0-9]*\)$/\1/p" "$OUT/launch-$tag.txt" | head -1)
  if [ -n "$pid" ] && ps -p "$pid" > "$OUT/running-$tag.txt" 2>&1; then
    echo "RESULT launch $tag: QZ RUNNING after 90 s, pid $pid (frame $tag-home.png)"
    echo "$udid" > "$OUT/ok-udid.txt"
    echo "QZ VO $tag" > "$OUT/ok-name.txt"
    echo "${arch:-default}" > "$OUT/ok-arch.txt"
    return 0
  fi
  echo "RESULT launch $tag: QZ NOT RUNNING after 90 s (pid '${pid}'; stderr: $(tail -2 "$OUT/$tag.stderr.txt" 2>/dev/null | tr '\n' ' '))"
  ls ~/Library/Logs/DiagnosticReports/ > "$OUT/crash-list-$tag.txt" 2>&1 || true
  cp ~/Library/Logs/DiagnosticReports/*qdomyos* "$OUT/" 2>/dev/null || true
  xcrun simctl shutdown "$udid" < /dev/null
  return 1
}

case "$STAGE" in
runtimes)
  runtimes 0
  ;;
launch)
  TAG=${5:-pre}
  [ -s "$OUT/ok-udid.txt" ] && { echo "RESULT launch $TAG: skipped - QZ already runs on $(cat "$OUT/ok-name.txt")"; exit 0; }
  runtimes "$TAG"
  # available iOS 27 runtimes: "<identifier> <version> x86_64|- <device type id>"; runtimes with an iPhone 17 first
  # (run 48504361795: one of the two 27.2 runtimes, 24B91016s, supports only "iPhone Duo"), then newest first;
  # the device type is iPhone 17, else the first iPhone of the runtime
  python3 - "$OUT/runtimes-$TAG.json" > "$OUT/try-$TAG.txt" <<'EOF'
import json, sys
rows = []
for r in json.load(open(sys.argv[1]))["runtimes"]:
    if r.get("platform") != "iOS" or not r.get("isAvailable") or not str(r.get("version", "")).startswith("27"):
        continue
    archs = r.get("supportedArchitectures") or []
    phones = [d for d in r.get("supportedDeviceTypes") or [] if d.get("productFamily") == "iPhone"]
    if not phones:
        continue
    std = [d for d in phones if d.get("name") == "iPhone 17"]
    dt = (std or phones)[0]["identifier"]
    ver = [int(p) for p in r["version"].split(".") if p.isdigit()]
    rows.append((bool(std), ver, r["identifier"], r["version"], "x86_64" if "x86_64" in archs else "-", dt))
rows.sort(reverse=True)
for _, _, i, v, x, d in rows:
    print(i, v, x, d)
EOF
  cat "$OUT/try-$TAG.txt"
  [ -s "$OUT/try-$TAG.txt" ] || echo "RESULT launch $TAG: no available iOS 27 runtime with an iPhone"
  if [ "$TAG" = arm ]; then
    # the arm64-simulator build (T-963, step 3): every iOS 27 runtime, newest first, default boot arch
    while read -r RT VER X DT <&3; do
      # the tag from the runtime identifier: the two 27.2 runtimes share the version
      try_device "$RT" "$TAG-${RT##*.}" "" "$DT" && break
    done 3< "$OUT/try-$TAG.txt"
  else
    grep -q ' x86_64 ' "$OUT/try-$TAG.txt" || echo "RESULT launch $TAG: no iOS 27 runtime lists x86_64"
    # fd 3: the simctl calls inside must not eat the list
    while read -r RT VER X DT <&3; do
      if [ "$X" = x86_64 ]; then
        try_device "$RT" "$TAG-$VER-x86" x86_64 "$DT" && break
      fi
    done 3< "$OUT/try-$TAG.txt"
    if [ "$TAG" = pre ] && ! [ -s "$OUT/ok-udid.txt" ]; then
      # one try without x86_64 on the newest runtime: what the simulator says to an x86_64 app
      read -r RT VER X DT < "$OUT/try-$TAG.txt" && [ "$X" != x86_64 ] && try_device "$RT" "$TAG-$VER" "" "$DT"
    fi
  fi
  ;;
universal)
  [ -s "$OUT/ok-udid.txt" ] && { echo "RESULT universal: skipped - QZ already runs"; exit 0; }
  for V in 27.2 27.1 27.0; do
    echo "== universal $V"
    xcrun simctl runtime list -j > "$OUT/runtime-images-before-$V.json" 2>&1 < /dev/null || true
    python3 - "$OUT/runtime-images-before-$V.json" "$V" > "$OUT/delete-$V.txt" <<'EOF'
import json, sys
try:
    d = json.load(open(sys.argv[1]))
except Exception:
    sys.exit()
for k, r in d.items():
    if r.get("platformIdentifier", "").endswith("iphonesimulator") and r.get("version") == sys.argv[2]:
        print(k)
EOF
    while read -r ID <&3; do
      echo "delete the installed runtime $ID ($V) before the universal download"
      sudo xcrun simctl runtime delete "$ID" < /dev/null || echo "delete $ID failed"
    done 3< "$OUT/delete-$V.txt"
    xcrun simctl delete unavailable < /dev/null || true
    if xcodebuild -downloadPlatform iOS -buildVersion "$V" -architectureVariant universal > "$OUT/download-$V.txt" 2>&1 < /dev/null; then
      echo "RESULT universal: $V downloaded ($(grep -v '^ *$' "$OUT/download-$V.txt" | tail -1))"
      break
    fi
    echo "RESULT universal: $V failed: $(grep -v '^ *$' "$OUT/download-$V.txt" | tail -2 | tr '\n' ' ')"
  done
  runtimes universal
  ;;
voiceover)
  [ -s "$OUT/ok-udid.txt" ] || { echo "RESULT voiceover: skipped - QZ runs on no device"; exit 0; }
  UDID=$(cat "$OUT/ok-udid.txt")
  NAME=$(cat "$OUT/ok-name.txt")
  ARCH=$(cat "$OUT/ok-arch.txt")
  brew install xcodegen > "$OUT/brew-xcodegen.txt" 2>&1 < /dev/null || echo "xcodegen: $(tail -1 "$OUT/brew-xcodegen.txt")"
  # QZ asks for notifications at every launch and simctl privacy has no notifications service (run 48534936172:
  # "Operation not permitted"). AppleSimulatorUtils (github.com/wix/AppleSimulatorUtils) writes the permission
  # into the Simulator's BulletinBoard and restarts SpringBoard (launchctl stop, no wait) - so before the vofocus
  # runner starts, then wait for SpringBoard. /session relaunches QZ, an answered permission means no alert.
  # Not known to work on iOS 27: rc 253 "BulletinBoard property list not found" leaves SpringBoard alone
  { brew tap wix/brew && brew install applesimutils; } > "$OUT/applesimutils-install.txt" 2>&1 < /dev/null
  applesimutils --byId "$UDID" --bundle "$BID" --setPermissions notifications=YES > "$OUT/applesimutils.txt" 2>&1 < /dev/null
  echo "RESULT voiceover: applesimutils notifications=YES: rc $? $(tail -1 "$OUT/applesimutils.txt")"
  sleep 5
  for i in $(seq 1 12); do
    xcrun simctl spawn "$UDID" launchctl print system/com.apple.SpringBoard 2>/dev/null < /dev/null | grep -q "state = running" && { echo "SpringBoard running"; break; }
    sleep 5
  done
  sleep 10
  git clone --depth 1 https://github.com/marybm-dev/vofocus.git vofocus > /dev/null 2>&1 < /dev/null || { echo "RESULT voiceover: clone failed"; exit 0; }
  git -C vofocus rev-parse HEAD > "$OUT/vofocus-rev.txt"
  if [ "$ARCH" = x86_64 ]; then
    # the runner has to run in a simulator booted as x86_64: build it for that arch (as CuyScout #3 does)
    N=$(grep -c '^ *DESTINATION=\$(sim_destination)$' vofocus/scripts/runner.sh)
    [ "$N" = 1 ] || { echo "RESULT voiceover: runner.sh has $N lines DESTINATION=\$(sim_destination), not patched"; exit 0; }
    sed -i '' 's/^\( *\)DESTINATION=\$(sim_destination)$/\1DESTINATION="$(sim_destination),arch=x86_64"/' vofocus/scripts/runner.sh
    git -C vofocus diff > "$OUT/vofocus-arch.diff"
    cat "$OUT/vofocus-arch.diff"
  fi
  # scripts/lib.sh of vofocus picks the simulator by SIM_NAME (VOFOCUS_SIMULATOR is for the installed CLI);
  # FRESH_SIM=0: a fresh boot would drop --arch
  export VOFOCUS_BUILD_DIR="$PWD/vobuild" SIM_NAME="$NAME" VOFOCUS_SIMULATOR="$NAME" FRESH_SIM=0 VOFOCUS_BRAND=0
  mkdir -p "$VOFOCUS_BUILD_DIR"
  (cd vofocus && bash scripts/runner.sh > "$PWD/../$OUT/runner.txt" 2>&1 < /dev/null) &
  RUNNER=$!
  TOKEN=""
  for i in $(seq 1 120); do  # the runner builds first: up to 20 min
    TOKEN=$(cat "$VOFOCUS_BUILD_DIR"/runner-8740*.token 2>/dev/null | head -1)
    if [ -n "$TOKEN" ] && curl -s -m 10 -H "Authorization: Bearer $TOKEN" localhost:8740/status > "$OUT/vo-status.json" 2>&1; then
      break
    fi
    rm -f "$OUT/vo-status.json"
    kill -0 "$RUNNER" 2>/dev/null || { echo "RESULT voiceover: runner exited: $(tail -3 "$OUT/runner.txt" | tr '\n' ' ')"; cp "$VOFOCUS_BUILD_DIR"/*.log "$OUT/" 2>/dev/null; exit 0; }
    sleep 10
  done
  [ -s "$OUT/vo-status.json" ] || { echo "RESULT voiceover: runner did not answer in 20 min"; cp "$VOFOCUS_BUILD_DIR"/*.log "$OUT/" 2>/dev/null; kill "$RUNNER"; exit 0; }
  echo "status: $(cat "$OUT/vo-status.json")"
  AUTH="Authorization: Bearer $TOKEN"
  vo() {  # name, method, path, max seconds, body
    curl -s -m "$4" -H "$AUTH" -H 'Content-Type: application/json' -X "$2" "localhost:8740$3" ${5:+-d "$5"} > "$OUT/vo-$1.json" 2>&1
    echo "vo $1: $(head -c 600 "$OUT/vo-$1.json")"
  }
  # no notification alert at all, if simctl can grant it on this runtime (the walk answers the alert otherwise)
  xcrun simctl privacy "$UDID" grant notifications "$BID" > "$OUT/privacy-notifications.txt" 2>&1 < /dev/null
  echo "privacy grant notifications: rc $? $(tail -1 "$OUT/privacy-notifications.txt")"
  vo session POST /session 600 "{\"bundleId\":\"$BID\",\"voiceOver\":true}"
  # the home page of the x86_64 app comes slowly (188-1442 s on macos-15-intel, notes/ios-simulator-ci-2026-10-22.md):
  # wait for Lap - the sign of the home page with the fake bike - in the tree, 25 min at most
  HOME_OK=0
  T0=$SECONDS
  DL=$((SECONDS + 1500))
  while [ "$SECONDS" -lt "$DL" ]; do
    curl -s -m 60 -H "$AUTH" localhost:8740/tree > "$OUT/vo-tree.json" 2>&1
    if grep -q 'Lap' "$OUT/vo-tree.json"; then HOME_OK=1; echo "home page after $((SECONDS - T0)) s"; break; fi
    sleep 30
  done
  [ "$HOME_OK" = 1 ] || echo "RESULT voiceover: no Lap in the tree in 25 min (vo-tree.json) - the walk goes anyway"
  xcrun simctl io "$UDID" screenshot "$OUT/vo-home.png" > /dev/null 2>&1 < /dev/null || true
  # run 48534936172: VoiceOver did not announce the app within 20 s of /session, and every move answered 409
  # "Failed to send moveBackward command"; run 48517534668 walked ~22 s after /session. Up to 8 tries 20 s apart,
  # a new /session after the third (it turns VoiceOver off and on only where vofocus finds that safe - iOS 27.2+;
  # a bare /vo/disable + /vo/enable breaks VoiceOver on 27.0 until a Simulator restart, Runner.swift 81078739),
  # 12 min for all tries at most
  T_LOOP=$SECONDS
  for TRY in 1 2 3 4 5 6 7 8; do
    vo walk0 POST /vo/walk 300 '{"from":"start","direction":"next","max":40}'
    grep -q '"voiceOverError"' "$OUT/vo-walk0.json" || break
    echo "RESULT voiceover: try $TRY - $(grep -o '"message" : "[^"]*"' "$OUT/vo-walk0.json" | head -1)"
    [ $SECONDS -lt $((T_LOOP + 720)) ] && [ "$TRY" != 8 ] || break
    if [ "$TRY" = 3 ]; then
      # /session without "relaunch":false relaunches QZ: wait for the home page again, 5 min at most
      vo session2 POST /session 240 "{\"bundleId\":\"$BID\",\"voiceOver\":true}"
      T2=$SECONDS
      while [ $SECONDS -lt $((T2 + 300)) ]; do
        curl -s -m 30 -H "$AUTH" localhost:8740/tree > "$OUT/vo-tree2.json" 2>&1
        if grep -q 'Lap' "$OUT/vo-tree2.json"; then echo "home page again after $((SECONDS - T2)) s"; break; fi
        sleep 15
      done
    fi
    sleep 20
  done
  # run 48517534668: the system alert "Would Like to Send You Notifications" took the whole walk, and the walk
  # ended with the focus on "Allow Button" - activate it (the focused element) and walk again
  if grep -q "Would Like to Send You Notifications" "$OUT/vo-walk0.json"; then
    vo current0 GET /vo/current 30
    if grep -q '"Allow Button"' "$OUT/vo-current0.json"; then
      vo allow POST /vo/activate 60
    fi
    if ! [ -s "$OUT/vo-allow.json" ] || grep -q '"error"' "$OUT/vo-allow.json"; then
      vo allow POST /vo/activate 60 '{"element":{"label":"Allow","type":"button"}}'
    fi
    # run 48540007718: both failed (focusUnresolved, elementNotFound) - vofocus looks up elements only in the
    # session app (requireApp), and the alert belongs to SpringBoard. Make SpringBoard the session app without a
    # relaunch ("relaunch":false brings a running app to the front), press Allow there, then QZ back the same way
    if ! [ -s "$OUT/vo-allow.json" ] || grep -q '"error"' "$OUT/vo-allow.json"; then
      vo sb-session POST /session 120 '{"bundleId":"com.apple.springboard","voiceOver":true,"relaunch":false}'
      # what activate() of SpringBoard did: the alert still there, or the Home Screen with QZ in the background
      xcrun simctl io "$UDID" screenshot "$OUT/vo-sb.png" > /dev/null 2>&1 < /dev/null || true
      if grep -q '"error"' "$OUT/vo-sb-session.json" || ! [ -s "$OUT/vo-sb-session.json" ]; then
        echo "RESULT voiceover: SpringBoard session failed: $(head -c 200 "$OUT/vo-sb-session.json" | tr '\n' ' ')"
      else
        curl -s -m 60 -H "$AUTH" localhost:8740/tree > "$OUT/vo-sb-tree.json" 2>&1
        echo "springboard tree: $(grep -o 'Allow[^"]*' "$OUT/vo-sb-tree.json" | sort | uniq -c | tr '\n' ' ')"
        vo allow POST /vo/activate 60 '{"element":{"label":"Allow","type":"button"}}'
        sleep 3
      fi
      vo qz-session POST /session 120 "{\"bundleId\":\"$BID\",\"voiceOver\":true,\"relaunch\":false}"
      # without QZ in front the walk reads the Home Screen, and a word like Start there would count as QZ
      if grep -q '"error"' "$OUT/vo-qz-session.json" || ! [ -s "$OUT/vo-qz-session.json" ]; then
        echo "RESULT voiceover: QZ not resumed: $(head -c 200 "$OUT/vo-qz-session.json" | tr '\n' ' ')"
      fi
    fi
    sleep 5
    xcrun simctl io "$UDID" screenshot "$OUT/vo-after-allow.png" > /dev/null 2>&1 < /dev/null || true
    echo "RESULT voiceover: notification alert answered: $(head -c 200 "$OUT/vo-allow.json" | tr '\n' ' ')"
  fi
  vo walk POST /vo/walk 900 '{"from":"start","direction":"next","max":60}'
  vo next1 POST /vo/next 120
  vo current GET /vo/current 120
  xcrun simctl io "$UDID" screenshot "$OUT/vo-after-walk.png" > /dev/null 2>&1 < /dev/null || true
  if grep -q '"error"' "$OUT/vo-walk.json" || ! [ -s "$OUT/vo-walk.json" ]; then
    echo "RESULT voiceover: walk failed: $(head -c 300 "$OUT/vo-walk.json")"
  else
    # the speech strings of the walk, whatever the shape of the JSON
    python3 - "$OUT/vo-walk.json" <<'EOF'
import json, sys
try:
    d = json.load(open(sys.argv[1]))
except Exception as e:
    print("RESULT voiceover: walk answered, not JSON:", e); sys.exit()
said = []
def walk(x):
    if isinstance(x, dict):
        for k, v in x.items():
            if k.lower() in ("speech", "spoken", "text", "utterance") and isinstance(v, str):
                said.append(v)
            elif k == "stops" and isinstance(v, list):  # the shape of /vo/walk (run 48517534668)
                said.extend([s if isinstance(s, str) else json.dumps(s, ensure_ascii=False) for s in v])
            else:
                walk(v)
    elif isinstance(x, list):
        for v in x:
            walk(v)
walk(d)
# phrases of QZ itself: words of the classic home page (tiles, buttons, title); a system alert left on the
# screen (notifications, Bluetooth, location, "Don't Allow Button") does not count
qz = ("Speed", "Cadence", "Elev", "Elapsed", "Calories", "Odometer", "Resistance", "Peloton", "Lap",
      "PAUSE", "Pause", "STOP", "Stop", "Start", "QZ Fitness", "Device connected", "Fake device")
app = [s for s in said if any(w in s for w in qz)]
if any("Would Like to Send You Notifications" in s for s in said):
    print("RESULT voiceover: the notification alert is still in this walk")
print("RESULT voiceover: walk answered, %d phrases, %d of the app; first: %s" % (len(said), len(app), " | ".join(said[:12])))
open(sys.argv[1].replace(".json", ".txt"), "w").write("\n".join(said) + "\n")
EOF
  fi
  # T-942 item 1: "swipe right through a long section (General Options): the first items in order, then the
  # cursor jumps up". Open Settings -> General Options with VoiceOver on, focus the section title and walk on:
  # loopsBackTo says whether and where the cursor jumped back. Classic first, then the new look (ui_modern in the
  # plist, QZ relaunched). Item 3 (three-finger scroll, "Page k of N") vofocus cannot do: one-finger swipe only.
  # Labels are not known for sure here (the menu button was "◄" on the classic home page of run 48545744631):
  # each step tries a few and keeps the tree of every screen
  vo_try() {  # tag, labels... - /vo/activate the first label that resolves; 0 when one did
    local tag=$1 lab; shift
    for lab in "$@"; do
      # timeout: the seconds vofocus waits for the element (3 by default) - settings.qml loads slowly
      vo "$tag" POST /vo/activate 60 "{\"element\":{\"label\":\"$lab\",\"timeout\":30}}"
      grep -q '"error"' "$OUT/vo-$tag.json" || [ ! -s "$OUT/vo-$tag.json" ] || { echo "RESULT general: $tag - activated \"$lab\""; sleep 6; return 0; }
    done
    echo "RESULT general: $tag - none of: $*"
    return 1
  }
  walk_retry() {  # tag, body - /vo/walk, up to 3 tries 20 s apart while VoiceOver refuses moves (409)
    local t
    for t in 1 2 3; do
      vo "$1" POST /vo/walk 300 "$2"
      grep -q '"voiceOverError"' "$OUT/vo-$1.json" || return 0
      [ "$t" = 3 ] || sleep 20
    done
  }
  general() {  # look, label of the menu button (main.qml:1829 of 3dc36d0f3: "◄" classic, "Main menu" new look)
    local L=$1 MENU=$2
    curl -s -m 60 -H "$AUTH" localhost:8740/tree > "$OUT/vo-$L-home-tree.json" 2>&1
    # T-971: the home page title (main.qml toolbarTitle, Heading in this test branch; on the settings page of the
    # new look it has no name and is not in the tree, run 48670499857) - the utterance should have "Heading"
    vo "$L-hometitle" POST /vo/focus 60 '{"element":{"label":"QZ Fitness","timeout":10}}'
    echo "RESULT hometitle $L: $(tr -d '\n' < "$OUT/vo-$L-hometitle.json" | cut -c1-200)"
    # the section header: AccordionElement.qml:78 (classic) and UiSectionHeader - title + ", Collapsed"/", Expanded";
    # the bare title is a Label of the new look only (Text of Qt 5.15 is not accessible)
    if vo_try "$L-menu" "$MENU" && vo_try "$L-settings" "Settings" && vo_try "$L-general" "General Options, Collapsed" "General Options"; then
      sleep 8
      curl -s -m 60 -H "$AUTH" localhost:8740/tree > "$OUT/vo-$L-general-tree.json" 2>&1
      xcrun simctl io "$UDID" screenshot "$OUT/vo-$L-general.png" > /dev/null 2>&1 < /dev/null || true
      vo "$L-focus" POST /vo/focus 60 '{"element":{"label":"General Options, Expanded","timeout":10}}'
      if grep -q '"error"' "$OUT/vo-$L-focus.json" || ! [ -s "$OUT/vo-$L-focus.json" ]; then
        vo "$L-focus" POST /vo/focus 60 '{"element":{"label":"General Options","timeout":10}}'
      fi
      walk_retry "$L-gwalk" '{"from":"current","direction":"next","max":80}'
      xcrun simctl io "$UDID" screenshot "$OUT/vo-$L-gwalk.png" > /dev/null 2>&1 < /dev/null || true
      python3 "$(dirname "$0")/t963_walk.py" "$OUT/vo-$L-gwalk.json" "general $L"
      # T-971: the page title (main.qml toolbarTitle, Heading in this test branch) - "Heading" with Qt 5c4766ce2d
      vo "$L-title" POST /vo/focus 60 '{"element":{"label":"QZ Fitness","timeout":10}}'
      grep -o '"[^"]*Heading[^"]*"' "$OUT/vo-$L-title.json" "$OUT/vo-$L-gwalk.json" 2>/dev/null | head -3 | sed "s/^/RESULT heading $L: /"
      grep -qs 'Heading' "$OUT/vo-$L-title.json" "$OUT/vo-$L-gwalk.json" || echo "RESULT heading $L: no Heading"
      # T-974: the OK buttons of weight, height and age are disabled until the field is edited (settings.qml,
      # okAgeButton: enabled: valid && dirty) - "OK Button" without the patch, "Dimmed" in the stop with the
      # NotEnabled patch; an enabled button (the other stops with Button) has no "Dimmed"
      grep -io '"[^"]*dimmed[^"]*"' "$OUT/vo-$L-gwalk.json" | head -3 | sed "s/^/RESULT dimmed $L: /"
      grep -qi 'dimmed' "$OUT/vo-$L-gwalk.json" || echo "RESULT dimmed $L: no Dimmed in the walk"
      # T-971: the Gender list open - its item of the shown value has Accessible.selected (UiComboBox, PR 6206),
      # with Qt 5c4766ce2d in libqios VoiceOver should say "Selected" on it (the dialog-focus patch starts there).
      # The box is found by its name: "Gender: " + shown value (settings.qml sexTextField, Accessible.name on
      # the voiceover branch; "Male" alone - a base without that name). Not the label "Gender:": activating it
      # opens no list, and the walk would report "no Selected" falsely. The walk goes from the focus in the list
      if vo_try "$L-gender" "Gender: Male" "Male"; then
        sleep 6
        curl -s -m 60 -H "$AUTH" localhost:8740/tree > "$OUT/vo-$L-gender-tree.json" 2>&1
        xcrun simctl io "$UDID" screenshot "$OUT/vo-$L-gender.png" > /dev/null 2>&1 < /dev/null || true
        walk_retry "$L-gender-walk" '{"from":"current","direction":"next","max":6}'
        python3 "$(dirname "$0")/t963_walk.py" "$OUT/vo-$L-gender-walk.json" "gender $L"
        # traits come in lower case in the utterances ("OK dimmed Button") - case-insensitive
        grep -io '"[^"]*selected[^"]*"' "$OUT/vo-$L-gender-walk.json" | head -3 | sed "s/^/RESULT gender $L: /"
        grep -qi 'selected' "$OUT/vo-$L-gender-walk.json" || echo "RESULT gender $L: no Selected in the walk"
        # the walk of run 48670499857 started on the box itself, not on the item VoiceOver showed in the list:
        # focus the items directly - the utterance of "Male" (shown value) should have "Selected", "Female" not
        vo "$L-male" POST /vo/focus 60 '{"element":{"label":"Male","timeout":10}}'
        echo "RESULT gender item $L Male: $(tr -d '\n' < "$OUT/vo-$L-male.json" | cut -c1-200)"
        vo "$L-female" POST /vo/focus 60 '{"element":{"label":"Female","timeout":10}}'
        echo "RESULT gender item $L Female: $(tr -d '\n' < "$OUT/vo-$L-female.json" | cut -c1-200)"
        # run 48682898187: the tap of /vo/focus on "Male" (the item over the box) gave the box, "Gender: Male";
        # from "Female" one swipe back reaches the item "Male" without a tap
        walk_retry "$L-male-back" '{"from":"current","direction":"previous","max":2}'
        python3 "$(dirname "$0")/t963_walk.py" "$OUT/vo-$L-male-back.json" "gender back $L"
        grep -qi 'selected' "$OUT/vo-$L-male-back.json" && echo "RESULT gender back $L: Selected" || echo "RESULT gender back $L: no Selected"
      fi
    else
      curl -s -m 60 -H "$AUTH" localhost:8740/tree > "$OUT/vo-$L-stuck-tree.json" 2>&1
      xcrun simctl io "$UDID" screenshot "$OUT/vo-$L-stuck.png" > /dev/null 2>&1 < /dev/null || true
    fi
  }
  # only after a home walk with phrases of QZ (the RESULT line above, written to $OUT/probe.log by main.yml's tee)
  if grep -q "RESULT voiceover: walk answered, [0-9]* phrases, [1-9]" "$OUT/probe.log" 2>/dev/null; then
    general classic "◄"
    # the new look: QZ closed, ui_modern written, a fresh /session. QZ has run, so cfprefsd of the Simulator
    # caches the domain and does not watch the file: write through it (defaults by the path of the container
    # plist) as well as into the file, and restart cfprefsd. Whether the look changed - only by QZ itself:
    # "Main menu" in its tree (main.qml:1829); PlistBuddy Print reads the file and would say true anyway
    vo terminate POST /app/terminate 60 "{\"bundleId\":\"$BID\"}"
    PREFS="$(xcrun simctl get_app_container "$UDID" "$BID" data < /dev/null)/Library/Preferences/$QSD.plist"
    /usr/libexec/PlistBuddy -c 'Set :ui_modern true' "$PREFS" > "$OUT/plist-modern.txt" 2>&1
    xcrun simctl spawn "$UDID" defaults write "${PREFS%.plist}" ui_modern -bool true >> "$OUT/plist-modern.txt" 2>&1 < /dev/null
    xcrun simctl spawn "$UDID" killall cfprefsd >> "$OUT/plist-modern.txt" 2>&1 < /dev/null
    sleep 3
    echo "ui_modern: file $(/usr/libexec/PlistBuddy -c 'Print :ui_modern' "$PREFS" 2>&1), defaults $(xcrun simctl spawn "$UDID" defaults read "${PREFS%.plist}" ui_modern 2>&1 < /dev/null)"
    vo session-modern POST /session 300 "{\"bundleId\":\"$BID\",\"voiceOver\":true}"
    T3=$SECONDS
    while [ $SECONDS -lt $((T3 + 300)) ]; do
      curl -s -m 30 -H "$AUTH" localhost:8740/tree > "$OUT/vo-modern-tree0.json" 2>&1
      grep -q 'Lap' "$OUT/vo-modern-tree0.json" && break
      sleep 15
    done
    xcrun simctl io "$UDID" screenshot "$OUT/vo-modern-home.png" > /dev/null 2>&1 < /dev/null || true
    if grep -q '"Main menu"' "$OUT/vo-modern-tree0.json"; then
      echo "RESULT general: new look on (Main menu in the tree)"
      walk_retry modern-walk '{"from":"start","direction":"next","max":60}'
      python3 "$(dirname "$0")/t963_walk.py" "$OUT/vo-modern-walk.json" "home modern"
      general modern "Main menu"
    else
      echo "RESULT general: new look NOT on - no Main menu in the tree (vo-modern-tree0.json, plist-modern.txt)"
    fi
  fi
  curl -s -m 60 -H "$AUTH" -X POST localhost:8740/shutdown > /dev/null 2>&1 || true
  sleep 30
  kill "$RUNNER" 2>/dev/null || true
  cp "$VOFOCUS_BUILD_DIR"/*.log "$OUT/" 2>/dev/null || true
  ;;
esac
exit 0
