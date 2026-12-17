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
#   stage voiceover - vofocus runner on the device of ok-udid.txt: a session with QZ and a walk of the home page;
#                     T-975: then the + button of the resistance tile, classic and new look (name_change)
# Every stage prints "RESULT <stage>: ..." lines; the answer is in them.
set -u
APP=$1; BID=$2; OUT=$3; STAGE=$4
mkdir -p "$OUT"
QSD=com.robertoviola-cloud.qDomyos-Zwift
# T-973: the system language of the simulator (empty - as booted, English). VoiceOver says the traits and the
# values of iOS ("off", "Switch button") in it; QZ itself stays English (app_language en in its plist), so the
# labels the probe looks for stay as they are. The value Qt 5.15.2 gives a checkable element, "checked" or
# "unchecked", is a literal (quiaccessibilityelement.mm v5.15.2:120, "FIXME: translation")
# T-975: English by default - the probe compares the English name of the button with what VoiceOver says
SIM_LANG=${T973_SIM_LANG-}
SIM_LOCALE=${T973_SIM_LOCALE-}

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
  if [ -n "$SIM_LANG" ]; then
    # the global domain of the booted device, then a reboot (the language is read at boot), with the same arch
    xcrun simctl spawn "$udid" defaults write -g AppleLanguages -array "$SIM_LANG" > "$OUT/lang-$tag.txt" 2>&1 < /dev/null
    xcrun simctl spawn "$udid" defaults write -g AppleLocale -string "$SIM_LOCALE" >> "$OUT/lang-$tag.txt" 2>&1 < /dev/null
    xcrun simctl shutdown "$udid" >> "$OUT/lang-$tag.txt" 2>&1 < /dev/null
    if [ -n "$arch" ]; then
      xcrun simctl boot "$udid" --arch="$arch" >> "$OUT/lang-$tag.txt" 2>&1 < /dev/null
    else
      xcrun simctl boot "$udid" >> "$OUT/lang-$tag.txt" 2>&1 < /dev/null
    fi
    boot_wait "$udid" "$tag-lang" || { echo "RESULT launch $tag: not booted again in 10 min after the language"; xcrun simctl shutdown "$udid" < /dev/null; return 1; }
    local langs
    langs=$(xcrun simctl spawn "$udid" defaults read -g AppleLanguages 2>&1 < /dev/null | tr -d ' \n')
    echo "RESULT lang $tag: AppleLanguages $langs, AppleLocale $(xcrun simctl spawn "$udid" defaults read -g AppleLocale 2>&1 < /dev/null)"
    # the first language is what VoiceOver speaks; not it - the comparison on/off in that language means nothing
    # defaults prints "(ru)" or "(\"ru-RU\", en)": the first item without the brackets and quotes
    case "$(echo "$langs" | tr -d '()"' | cut -d, -f1)" in
      "$SIM_LANG"*) ;;
      *) echo "RESULT lang $tag: NOT $SIM_LANG - the system language did not change" ;;
    esac
  fi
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
  # QZ in English whatever the system language (homeform::loadAppTranslation: "en" loads no translation)
  /usr/libexec/PlistBuddy -c 'Add :app_language string en' "$prefs"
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
  # Homebrew of 14.12 refuses formulae of a tap it does not trust ("untrusted tap wix/brew") - trust it first;
  # an older brew without "trust" only prints an error here
  { brew tap wix/brew && { brew trust wix/brew || true; } && brew install applesimutils; } > "$OUT/applesimutils-install.txt" 2>&1 < /dev/null
  applesimutils --byId "$UDID" --bundle "$BID" --setPermissions notifications=YES > "$OUT/applesimutils.txt" 2>&1 < /dev/null
  echo "RESULT voiceover: applesimutils notifications=YES: rc $? $(tail -1 "$OUT/applesimutils.txt")"
  sleep 5
  for i in $(seq 1 12); do
    xcrun simctl spawn "$UDID" launchctl print system/com.apple.SpringBoard 2>/dev/null < /dev/null | grep -q "state = running" && { echo "SpringBoard running"; break; }
    sleep 5
  done
  sleep 10
  # three tries, the error kept in vofocus-clone.txt (run 49304949886: "clone failed" with no reason, the repo was reachable)
  for i in 1 2 3; do
    rm -rf vofocus
    git clone --depth 1 https://github.com/marybm-dev/vofocus.git vofocus >> "$OUT/vofocus-clone.txt" 2>&1 < /dev/null && break
    echo "try $i failed" >> "$OUT/vofocus-clone.txt"
    sleep 20
  done
  [ -d vofocus/.git ] || { echo "RESULT voiceover: clone failed: $(tail -2 "$OUT/vofocus-clone.txt" | tr '\n' ' ')"; exit 0; }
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
  # the alert names the app ("qdomyoszwift" in quotes) in any system language; QZ's own page does not
  if grep -q "qdomyoszwift" "$OUT/vo-walk0.json"; then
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
        echo "springboard tree: $(grep -o '"label" : "[^"]*"' "$OUT/vo-sb-tree.json" | sort | uniq -c | tr '\n' ' ')"
        vo allow POST /vo/activate 60 '{"element":{"label":"Allow","type":"button"}}'
        # the Russian system (SIM_LANG ru): the button is "Разрешить"
        if grep -q '"error"' "$OUT/vo-allow.json" || ! [ -s "$OUT/vo-allow.json" ]; then
          vo allow POST /vo/activate 60 '{"element":{"label":"Разрешить","type":"button"}}'
        fi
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
if any("qdomyoszwift" in s for s in said):
    print("RESULT voiceover: the notification alert is still in this walk")
print("RESULT voiceover: walk answered, %d phrases, %d of the app; first: %s" % (len(said), len(app), " | ".join(said[:12])))
open(sys.argv[1].replace(".json", ".txt"), "w").write("\n".join(said) + "\n")
EOF
  fi
  walk_retry() {  # tag, body - /vo/walk, up to 3 tries 20 s apart while VoiceOver refuses moves (409)
    local t
    for t in 1 2 3; do
      vo "$1" POST /vo/walk 300 "$2"
      grep -q '"voiceOverError"' "$OUT/vo-$1.json" || return 0
      [ "$t" = 3 ] || sleep 20
    done
  }
  # T-949: "the page does not follow the VoiceOver cursor in a long section" (T-942 item 1). Settings -> General
  # Options, the focus on the section title, then four walks of 20 moves: after each the element VoiceOver is on is
  # looked up in /tree - by the last stop of the walk and by /vo/current - on screen or not (t949_tree.py), and a
  # frame is taken. Qt gives /tree the real frames of elements outside the window (run 48756857126: y 961..2554 in
  # a window of 874), so without the fix the cursor shows "below the screen"; with it the page follows. Whether the
  # fix ran at all: "QZ VoiceOver focus: into view" lines in the log of QZ (none without the fix, by build).
  # /vo/activate answers noSpeech when the tap went through and VoiceOver said nothing (notes/ios-vofocus-ci-6127):
  # a success here; whether the next screen came - by /tree (wait_tree)
  vo_try() {  # tag, labels... - /vo/activate the first label that resolves; 0 when one did
    local tag=$1 lab; shift
    for lab in "$@"; do
      # timeout: the seconds vofocus waits for the element (3 by default) - settings.qml loads slowly
      vo "$tag" POST /vo/activate 60 "{\"element\":{\"label\":\"$lab\",\"timeout\":30}}"
      if [ -s "$OUT/vo-$tag.json" ] && { ! grep -q '"error"' "$OUT/vo-$tag.json" || grep -q 'noSpeech' "$OUT/vo-$tag.json"; }; then
        echo "RESULT general: $tag - activated \"$lab\""
        sleep 6
        return 0
      fi
    done
    echo "RESULT general: $tag - none of: $*"
    return 1
  }
  tree_plus() {  # tree json, prefix - "label|width|height" of the first element whose label starts with it
    python3 - "$1" "$2" << 'EOF'
import json, sys
try:
    d = json.load(open(sys.argv[1]))
except Exception:
    sys.exit(0)
def walk(x):
    if isinstance(x, dict):
        lab = x.get("label")
        if isinstance(lab, str) and lab.startswith(sys.argv[2]):
            f = x.get("frame") or [0, 0, 0, 0]
            print("%s|%s|%s" % (lab, f[2], f[3]))
            sys.exit(0)
        for v in x.values():
            walk(v)
    elif isinstance(x, list):
        for v in x:
            walk(v)
walk(d)
EOF
  }
  wait_tree() {  # tag, label prefix, seconds - 0 when an element with the label came into /tree (vo-<tag>.json)
    local T=$SECONDS
    while [ $SECONDS -lt $((T + $3)) ]; do
      curl -s -m 30 -H "$AUTH" localhost:8740/tree > "$OUT/vo-$1.json" 2>&1
      [ -n "$(tree_plus "$OUT/vo-$1.json" "$2")" ] && return 0
      sleep 5
    done
    echo "RESULT general: $1 - no \"$2\" in $3 s"
    xcrun simctl io "$UDID" screenshot "$OUT/vo-$1.png" > /dev/null 2>&1 < /dev/null || true
    return 1
  }
  vo_ready() {  # tag - after a relaunch: a walk with phrases of QZ, else /vo/next until VoiceOver says something
    local i                                       # (T-993 lesson 6: VoiceOver takes up to ~70 s)
    walk_retry "$1" '{"from":"start","direction":"next","max":10}'
    grep -qE 'Speed|Resistance|Lap|Start|Pause|Main menu' "$OUT/vo-$1.json" && return 0
    for i in 1 2 3 4 5 6 7 8; do
      vo "$1-next$i" POST /vo/next 60
      grep -q '"utterance"' "$OUT/vo-$1-next$i.json" && { echo "RESULT general: $1 - VoiceOver ready after $i moves"; return 0; }
      sleep 10
    done
    echo "RESULT general: $1 - VoiceOver not ready (no utterance in 8 moves)"
    return 1
  }
  qz_log() {  # look - the logs of QZ so far, and how many moves scrolled the page (T-949 fix only)
    find "$(xcrun simctl get_app_container "$UDID" "$BID" data < /dev/null)" -maxdepth 3 -name 'debug-*.log' -exec cp {} "$OUT/" ';' 2>/dev/null || true
    # by file: one log per launch of QZ, so the lines of each look are apart
    echo "RESULT t949 $1: into view lines by log: $(grep -c 'QZ VoiceOver focus: into view' "$OUT"/debug-*.log 2>/dev/null | sed 's|.*/||' | tr '\n' ' ')"
    # T-950: the list moved VoiceOver to the item of the value itself (onOpened) - expected in the Speed order
    # list (long), not in Gender (short, the dialog-focus patch did it). Tiles and Gender run in different launches
    echo "RESULT t950 $1: list focus lines by log: $(grep -c 'QZ VoiceOver list: to' "$OUT"/debug-*.log 2>/dev/null | sed 's|.*/||' | tr '\n' ' ')"
    # TEMP-LOG T-950: the elements of the view and the cursor when the list opened (ios_accessibility_helper.mm)
    grep -h 'QZ T950' "$OUT"/debug-*.log 2>/dev/null | sed 's|^.*QZ T950|RESULT t950 diag:|' | cut -c1-800 | awk '!seen[$0]++' | head -400
  }
  t949_open() {  # look, wait label, section label... - Main menu -> Settings -> the section, then <wait label> in /tree
    local L=$1 W=$2; shift 2
    vo_try "$L-menu" "Main menu" "◄" || return 1
    vo_try "$L-settings" "Settings" || return 1
    wait_tree "$L-settings-tree" "General Options" 120 || return 1
    vo_try "$L-section" "$@" || return 1
    wait_tree "$L-section-tree" "$W" 60
  }
  t949_walk() {  # look
    local L=$1 k
    # the classic section headers say their state since bc15563b4 ("General Options, Collapsed"/", Expanded")
    if ! t949_open "$L" "Gender: " "General Options" "General Options, Collapsed"; then
      echo "RESULT t949 $L: General Options not opened - no case"
      return 1
    fi
    sleep 4
    vo "$L-focus" POST /vo/focus 60 '{"element":{"label":"General Options","timeout":10}}'
    if grep -q '"error"' "$OUT/vo-$L-focus.json"; then
      vo "$L-focus" POST /vo/focus 60 '{"element":{"label":"General Options, Expanded","timeout":10}}'
    fi
    echo "RESULT t949 $L focus: $(head -c 200 "$OUT/vo-$L-focus.json" | tr '\n' ' ')"
    for k in 1 2 3 4; do
      walk_retry "$L-gwalk$k" '{"from":"current","direction":"next","max":20}'
      python3 "$(dirname "$0")/t963_walk.py" "$OUT/vo-$L-gwalk$k.json" "t949 $L walk $k"
      vo "$L-cur$k" GET /vo/current 30
      curl -s -m 60 -H "$AUTH" localhost:8740/tree > "$OUT/vo-$L-gtree$k.json" 2>&1
      xcrun simctl io "$UDID" screenshot "$OUT/vo-$L-g$k.png" > /dev/null 2>&1 < /dev/null || true
      python3 "$(dirname "$0")/t949_tree.py" focus "$OUT/vo-$L-gtree$k.json" "$OUT/vo-$L-cur$k.json" "$OUT/vo-$L-gwalk$k.txt" "t949 $L after walk $k"
    done
    return 0
  }
  # T-950: a list bound to a saved value (savedText) opens at that value. The values are written into the plist
  # before the session of the new look: tile_speed_order 60 (a list of 100 items, "0".."99", homeform
  # tile_order) and sex Female (the second of two). Opened, the list should show item "60" on screen and
  # VoiceOver should be in the list there, not on "0"; Gender - the frame shows the accent on Female
  t950_tiles() {  # look
    local L=$1
    if ! t949_open "$L-tiles" "Speed, order index:" "Tiles Options"; then
      echo "RESULT t950 $L: Tiles Options not opened - no case"
      return 1
    fi
    python3 "$(dirname "$0")/t949_tree.py" find "$OUT/vo-$L-tiles-section-tree.json" "Speed, order index: 60" "t950 $L box"
    vo_try "$L-speedbox" "Speed, order index: 60" || { echo "RESULT t950 $L: the Speed order box not found - no case"; return 1; }
    # the list is open when its items are in the tree. ListView makes only the items near the view: "6" is item 6
    # of a list opened at the top and 60-69 of one opened at 60; no label of the tiles page starts with a digit
    wait_tree "$L-list-tree" "6" 30 || { echo "RESULT t950 $L: the Speed order list did not open - no case"; return 1; }
    xcrun simctl io "$UDID" screenshot "$OUT/vo-$L-list.png" > /dev/null 2>&1 < /dev/null || true
    python3 "$(dirname "$0")/t949_tree.py" find "$OUT/vo-$L-list-tree.json" "60" "t950 $L item 60"
    python3 "$(dirname "$0")/t949_tree.py" find "$OUT/vo-$L-list-tree.json" "0" "t950 $L item 0"
    # the list moves VoiceOver when it has opened, after its 150 ms enter transition
    sleep 2
    vo "$L-listcur" GET /vo/current 30
    echo "RESULT t950 $L VoiceOver in the list: $(tr -d '\n' < "$OUT/vo-$L-listcur.json" | cut -c1-160)"
    walk_retry "$L-listwalk" '{"from":"current","direction":"next","max":3}'
    python3 "$(dirname "$0")/t963_walk.py" "$OUT/vo-$L-listwalk.json" "t950 $L list walk"
    return 0
  }
  t950_gender() {  # look - on a fresh settings page: "Gender: Female" is on screen (y ~710) before any walk
    local L=$1
    if ! t949_open "$L-g" "Gender: " "General Options" "General Options, Collapsed"; then
      echo "RESULT t950 $L gender: General Options not opened - no case"
      return 1
    fi
    python3 "$(dirname "$0")/t949_tree.py" find "$OUT/vo-$L-g-section-tree.json" "Gender: Female" "t950 $L gender box"
    if vo_try "$L-gender" "Gender: Female" && wait_tree "$L-gender-tree" "Male" 20; then
      sleep 2
      xcrun simctl io "$UDID" screenshot "$OUT/vo-$L-gender.png" > /dev/null 2>&1 < /dev/null || true
      vo "$L-gendercur" GET /vo/current 30
      echo "RESULT t950 $L gender: list open, VoiceOver on $(tr -d '\n' < "$OUT/vo-$L-gendercur.json" | cut -c1-160) (frame vo-$L-gender.png)"
    else
      echo "RESULT t950 $L gender: the list of \"Gender: Female\" not opened - no case"
    fi
  }
  relaunch() {  # tag - QZ closed and started again with VoiceOver; 0 when the home page (the + button) came
    vo "$1-terminate" POST /app/terminate 60 "{\"bundleId\":\"$BID\"}"
    sleep 3
    vo "$1-session" POST /session 300 "{\"bundleId\":\"$BID\",\"voiceOver\":true}"
    # the + button of the resistance tile, not "Lap": Lap is on "Looking for your equipment..." too (run 49505078566)
    wait_tree "$1-tree0" "Increase Resistance" 300 || { echo "RESULT $1: QZ not back - no + button in 300 s"; return 1; }
    vo_ready "$1-ready"
  }
  # T-1062: "the scheduled workout from Garmin is below something; I can't press load or discard" (Rui, iOS,
  # PR 4645). The app of this branch plays a downloaded Garmin workout when the key t1062_fake_garmin is set
  # (TEMP-T1062 in homeform.cpp): 15 s after start the "Downloading..." toast, 2 s later the "saved" toast and the
  # "Garmin Workout Planned" question - while VoiceOver is on, as for the user. Then: is the question in /tree,
  # where VoiceOver is, a walk from there, and does "No" (then "Yes" in a second launch) answer it - the flag
  # (TEMP-T1062 lines of the QZ log) and the question gone from /tree
  set_key() {  # plist key, type, value - with QZ closed: into the file and through cfprefsd (see below)
    local P
    P="$(xcrun simctl get_app_container "$UDID" "$BID" data < /dev/null)/Library/Preferences/$QSD.plist"
    {
      /usr/libexec/PlistBuddy -c "Delete :$1" "$P"
      /usr/libexec/PlistBuddy -c "Add :$1 $2 $3" "$P"
      xcrun simctl spawn "$UDID" defaults write "${P%.plist}" "$1" "-$2" "$3" < /dev/null
      xcrun simctl spawn "$UDID" killall cfprefsd < /dev/null
    } >> "$OUT/plist-t1062.txt" 2>&1
    sleep 3
  }
  t1062_case() {  # look, answer (No|Yes)
    local L=$1 A=$2 T="t1062-$1-$2" k
    vo "$T-terminate0" POST /app/terminate 60 "{\"bundleId\":\"$BID\"}"
    set_key t1062_fake_garmin bool true
    vo "$T-session" POST /session 300 "{\"bundleId\":\"$BID\",\"voiceOver\":true}"
    # the question comes 17 s after start; the + button may be hidden under the modern card, so wait for either
    for k in $(seq 1 30); do
      curl -s -m 60 -H "$AUTH" localhost:8740/tree > "$OUT/vo-$T-tree.json" 2>&1
      [ -n "$(tree_plus "$OUT/vo-$T-tree.json" "Garmin Workout Planned")" ] && break
      sleep 5
    done
    sleep 5
    curl -s -m 60 -H "$AUTH" localhost:8740/tree > "$OUT/vo-$T-tree.json" 2>&1
    xcrun simctl io "$UDID" screenshot "$OUT/vo-$T.png" > /dev/null 2>&1 < /dev/null || true
    for k in "Garmin Workout Planned" "Workout found" "Yes" "No" "Increase Resistance" "Main menu"; do
      echo "RESULT t1062 $L $A tree \"$k\": $(tree_plus "$OUT/vo-$T-tree.json" "$k")"
    done
    vo "$T-cur0" GET /vo/current 30
    echo "RESULT t1062 $L $A VoiceOver at the question: $(head -c 300 "$OUT/vo-$T-cur0.json" | tr '\n' ' ')"
    walk_retry "$T-walk" '{"from":"current","direction":"next","max":15}'
    python3 "$(dirname "$0")/t963_walk.py" "$OUT/vo-$T-walk.json" "t1062 $L $A walk from the cursor"
    walk_retry "$T-walk0" '{"from":"start","direction":"next","max":15}'
    python3 "$(dirname "$0")/t963_walk.py" "$OUT/vo-$T-walk0.json" "t1062 $L $A walk from the start"
    if vo_try "$T-answer" "$A"; then
      sleep 5
      curl -s -m 60 -H "$AUTH" localhost:8740/tree > "$OUT/vo-$T-tree2.json" 2>&1
      xcrun simctl io "$UDID" screenshot "$OUT/vo-$T-after.png" > /dev/null 2>&1 < /dev/null || true
      echo "RESULT t1062 $L $A after \"$A\": question in /tree: \"$(tree_plus "$OUT/vo-$T-tree2.json" "Garmin Workout Planned")\""
    fi
    vo "$T-terminate" POST /app/terminate 60 "{\"bundleId\":\"$BID\"}"
    set_key t1062_fake_garmin bool false
    # one debug log per launch of QZ: the newest one is this case's
    local D LOG
    D="$(xcrun simctl get_app_container "$UDID" "$BID" data < /dev/null)"
    LOG=$(find "$D" -maxdepth 3 -name 'debug-*.log' -print0 2>/dev/null | xargs -0 ls -t 2>/dev/null | head -1)
    [ -n "$LOG" ] && cp "$LOG" "$OUT/$T-debug.log"
    echo "RESULT t1062 $L $A flag by log: $(grep -h 'TEMP-T1062' "$OUT/$T-debug.log" 2>/dev/null | sed 's/^.*TEMP-T1062/T1062/' | tr '\n' '|' | cut -c1-600)"
  }
  # only after a home walk with phrases of QZ (the RESULT line above, written to $OUT/probe.log by main.yml's tee)
  if grep -q "RESULT voiceover: walk answered, [0-9]* phrases, [1-9]" "$OUT/probe.log" 2>/dev/null; then
    t1062_case classic No
    t1062_case classic Yes
    # the new look and the saved values of T-950: QZ closed, then written. QZ has run, so cfprefsd of the
    # Simulator caches the domain and does not watch the file: write through it (defaults by the path of the
    # container plist) as well as into the file, and restart cfprefsd. Whether the look changed - only by QZ
    # itself: the size of the + button in its tree (48x48 classic, 64x80 the new look)
    vo terminate POST /app/terminate 60 "{\"bundleId\":\"$BID\"}"
    PREFS="$(xcrun simctl get_app_container "$UDID" "$BID" data < /dev/null)/Library/Preferences/$QSD.plist"
    {
      /usr/libexec/PlistBuddy -c 'Set :ui_modern true' "$PREFS"
      xcrun simctl spawn "$UDID" defaults write "${PREFS%.plist}" ui_modern -bool true < /dev/null
      xcrun simctl spawn "$UDID" defaults write "${PREFS%.plist}" sex -string Female < /dev/null
      xcrun simctl spawn "$UDID" defaults write "${PREFS%.plist}" tile_speed_order -int 60 < /dev/null
      xcrun simctl spawn "$UDID" killall cfprefsd < /dev/null
    } > "$OUT/plist-modern.txt" 2>&1
    sleep 3
    echo "plist: ui_modern $(xcrun simctl spawn "$UDID" defaults read "${PREFS%.plist}" ui_modern 2>&1 < /dev/null), sex $(xcrun simctl spawn "$UDID" defaults read "${PREFS%.plist}" sex 2>&1 < /dev/null), tile_speed_order $(xcrun simctl spawn "$UDID" defaults read "${PREFS%.plist}" tile_speed_order 2>&1 < /dev/null)"
    if relaunch modern1; then
      info=$(tree_plus "$OUT/vo-modern1-tree0.json" "Increase Resistance")
      if [ "$(echo "$info" | cut -d'|' -f2-)" = "64|80" ]; then
        echo "RESULT general: new look on (+ button 64x80)"
        # each case from a fresh start (t1062_case relaunches QZ itself)
        t1062_case modern No
        t1062_case modern Yes
      else
        echo "RESULT general: new look NOT on - + button \"$info\" (vo-modern1-tree0.json, plist-modern.txt)"
      fi
    fi
  fi
  # the debug log of QZ (log_debug): what the app did around the taps
  find "$(xcrun simctl get_app_container "$UDID" "$BID" data < /dev/null)" -maxdepth 3 -name 'debug-*.log' -exec cp {} "$OUT/" ';' 2>/dev/null || true
  curl -s -m 60 -H "$AUTH" -X POST localhost:8740/shutdown > /dev/null 2>&1 || true
  sleep 30
  kill "$RUNNER" 2>/dev/null || true
  cp "$VOFOCUS_BUILD_DIR"/*.log "$OUT/" 2>/dev/null || true
  ;;
esac
exit 0
