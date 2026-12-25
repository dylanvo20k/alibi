#!/usr/bin/env bash
# App Store screenshots on the matching simulators, with simctl and launch arguments only (no UI test target).
#
# Usage: scripts/appstore-shots.sh [--sets iphone-6.9,iphone-6.3,duo-outer,duo-inner] [--frames a,b]
#                                  [--landscape] [--out build/appstore-shots] [--no-build] [--keep]
#                                  [--derived-data build/appstore-shots-dd] [--simulator-id UDID]
#                                  [--ready-timeout 120]
#
# Sets (sizes from Apple's screenshot specifications, checked December 2026; see docs/RELEASE.md):
#   iphone-6.9  iPhone 16 Pro Max   1320 x 2868   "Dynamic Island (large)"; covers the large iPhone requirement
#   iphone-6.3  iPhone 17 Pro       1206 x 2622   "Dynamic Island (medium)"; required for every iPhone app
#   duo-outer   iPhone Duo outer    1398 x 2034   required from April 2027 for apps built with the iOS 27.1 SDK
#   duo-inner   iPhone Duo inner    2007 x 2853   needs the simulator unfolded by hand first (see docs/RELEASE.md)
#
# Each device gets its own simulator, created here under a name unique to this run (Alibi-appstore-<date>-<time>-
# <pid>-<device>) and deleted when the script exits, also when it fails or is interrupted, so two runs at once
# never collide and no existing simulator is booted. --keep leaves them and prints their UDIDs; --simulator-id
# takes one of those back (only a simulator this script created) for its device, for the duo-inner set after
# unfolding the Duo by hand, and deletes it at the end unless --keep is given again. The app is a Debug
# build launched with -AlibiForceScripted YES (scripted replies, so the text is real game text), -AlibiSceneFreeze
# YES (no particles or camera drift) and -AlibiAutoplay <step> (plays the reference solution to that point).
# The status bar is set to 9:41 with full bars. Every image is checked with sips; a wrong size fails the run.
# Output: <out>/en-US/<set>/NN-<frame>.png (PNG, alpha removed), ready for App Store Connect.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

SETS="iphone-6.9,iphone-6.3,duo-outer,duo-inner"
# Frame name | autoplay step. Steps come from Alibi/UI/Shell/ShellAutoplay.swift.
ALL_FRAMES="title|home,overview|overview,examine|examine,question|question,break|breakVance,notebook|notebook,lineup|lineup,verdict|verdict"
FRAMES=""
LANDSCAPE=0
OUT="build/appstore-shots"
DERIVED="build/appstore-shots-dd"
BUILD=1
KEEP=0
REUSE_ID=""
READY_TIMEOUT=120
BUNDLE_ID="com.dylanvo20k.alibi"
RUNTIME_PHONE="com.apple.CoreSimulator.SimRuntime.iOS-27-2"
# A capture smaller than this is a blank (black) screen.
BLANK_BYTES=250000
RUNTIME_DUO="com.apple.CoreSimulator.SimRuntime.iOS-27-2-iPhone19-4"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --sets) SETS="$2"; shift 2 ;;
    --frames) FRAMES="$2"; shift 2 ;;
    --landscape) LANDSCAPE=1; shift ;;
    --out) OUT="$2"; shift 2 ;;
    --no-build) BUILD=0; shift ;;
    --keep) KEEP=1; shift ;;
    --derived-data) DERIVED="$2"; shift 2 ;;
    --simulator-id) REUSE_ID="$2"; shift 2 ;;
    --ready-timeout) READY_TIMEOUT="$2"; shift 2 ;;
    -h|--help) sed -n '2,23p' "$0"; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

step() { printf '\n==> %s\n' "$*"; }

# set -> "device type|runtime|display|portrait size"
set_spec() {
  case "$1" in
    iphone-6.9) echo "com.apple.CoreSimulator.SimDeviceType.iPhone-16-Pro-Max|$RUNTIME_PHONE||1320x2868" ;;
    iphone-6.3) echo "com.apple.CoreSimulator.SimDeviceType.iPhone-17-Pro|$RUNTIME_PHONE||1206x2622" ;;
    duo-outer) echo "com.apple.CoreSimulator.SimDeviceType.iPhone-Duo|$RUNTIME_DUO|1|1398x2034" ;;
    duo-inner) echo "com.apple.CoreSimulator.SimDeviceType.iPhone-Duo|$RUNTIME_DUO|3|2007x2853" ;;
    *) echo "Unknown set: $1" >&2; exit 2 ;;
  esac
}

# Keep only the frames asked for.
SELECTED=()
IFS=',' read -r -a all_frames <<<"$ALL_FRAMES"
for f in "${all_frames[@]}"; do
  name="${f%%|*}"
  if [[ -z "$FRAMES" || ",$FRAMES," == *",$name,"* ]]; then SELECTED+=("$f"); fi
done
[[ ${#SELECTED[@]} -gt 0 ]] || { echo "No frames selected" >&2; exit 2; }

NAME_PREFIX="Alibi-appstore-"
RUN_ID="$(date +%Y%m%d-%H%M%S)-$$"

# A simulator kept by an earlier run: "name|device type" of UDID, or nothing when there is no such simulator.
simulator_info() {
  xcrun simctl list devices -j | python3 -c '
import json, sys
for devices in json.load(sys.stdin).get("devices", {}).values():
    for device in devices:
        if device.get("udid") == sys.argv[1]:
            print(device.get("name", "") + "|" + device.get("deviceTypeIdentifier", ""))
' "$1"
}

REUSE_TYPE=""
if [[ -n "$REUSE_ID" ]]; then
  IFS='|' read -r reuse_name REUSE_TYPE <<<"$(simulator_info "$REUSE_ID")"
  [[ -n "$REUSE_TYPE" ]] || { echo "No simulator has the UDID $REUSE_ID" >&2; exit 2; }
  # Only a simulator this script made: it is erased of nothing, but it is deleted at the end.
  [[ "$reuse_name" == "$NAME_PREFIX"* ]] || { echo "$REUSE_ID ($reuse_name) was not created by this script (its name does not start with $NAME_PREFIX)" >&2; exit 2; }
fi

if [[ $BUILD -eq 1 ]]; then
  step "Build (Debug, simulator)"
  command -v xcodegen >/dev/null && xcodegen generate --quiet
  xcodebuild -project Alibi.xcodeproj -scheme Alibi -configuration Debug \
    -destination "generic/platform=iOS Simulator" -derivedDataPath "$DERIVED" build -quiet
fi
APP="$DERIVED/Build/Products/Debug-iphonesimulator/Alibi.app"
[[ -d "$APP" ]] || { echo "Alibi.app not found under $DERIVED (run without --no-build)" >&2; exit 1; }

CREATED=()
LAUNCHER=""
cleanup() {
  [[ -n "$LAUNCHER" ]] && kill "$LAUNCHER" 2>/dev/null || true
  for udid in ${CREATED[@]+"${CREATED[@]}"}; do
    [[ -z "$udid" ]] && continue
    if [[ $KEEP -eq 1 ]]; then
      echo "Kept simulator $udid (take it back with --simulator-id $udid)"
      continue
    fi
    xcrun simctl shutdown "$udid" >/dev/null 2>&1 || true
    xcrun simctl delete "$udid" >/dev/null 2>&1 || true
  done
  CREATED=()
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

# One simulator per device type, shared by the Duo's two sets.
declare -a SIM_KEYS=() SIM_IDS=()
simulator_for() {
  local type="$1" runtime="$2" i udid
  for i in ${SIM_KEYS[@]+"${!SIM_KEYS[@]}"}; do
    [[ "${SIM_KEYS[$i]}" == "$type" ]] && { echo "${SIM_IDS[$i]}"; return; }
  done
  # One booted simulator at a time: shut down the previous device before booting the next.
  for i in ${SIM_IDS[@]+"${!SIM_IDS[@]}"}; do xcrun simctl shutdown "${SIM_IDS[$i]}" >/dev/null 2>&1 || true; done
  if [[ "$type" == "$REUSE_TYPE" ]]; then
    # The simulator handed back with --simulator-id (kept by an earlier --keep run).
    udid="$REUSE_ID"
  else
    udid="$(xcrun simctl create "$NAME_PREFIX$RUN_ID-${type##*.}" "$type" "$runtime")"
  fi
  SIM_KEYS+=("$type"); SIM_IDS+=("$udid"); CREATED+=("$udid")
  xcrun simctl boot "$udid" >/dev/null 2>&1 || true
  xcrun simctl bootstatus "$udid" -b >/dev/null
  xcrun simctl ui "$udid" appearance dark >/dev/null 2>&1 || true
  xcrun simctl status_bar "$udid" override --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 \
    --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100 >/dev/null 2>&1 || true
  xcrun simctl install "$udid" "$APP"
  echo "$udid"
}

FAILED=0
IFS=',' read -r -a set_list <<<"$SETS"
for set in "${set_list[@]}"; do
  IFS='|' read -r type runtime display size <<<"$(set_spec "$set")"
  step "$set ($size) on ${type##*.}"
  # Create in this shell (not a subshell) so cleanup knows about it.
  simulator_for "$type" "$runtime" >/dev/null
  udid=""
  for i in "${!SIM_KEYS[@]}"; do [[ "${SIM_KEYS[$i]}" == "$type" ]] && udid="${SIM_IDS[$i]}"; done
  # The Duo's inner display (display 3) cannot be unfolded from the command line; while the simulator is
  # folded it captures black. Check once and explain, instead of timing out on every frame.
  if [[ "$set" == duo-inner ]]; then
    probe="$OUT/.inner-probe.png"
    mkdir -p "$OUT"
    xcrun simctl io "$udid" screenshot --display=3 --type=png "$probe" >/dev/null 2>&1 || true
    if [[ ! -f "$probe" || $(stat -f %z "$probe") -lt $BLANK_BYTES ]]; then
      echo "  FAIL  duo-inner: the inner display is blank because the simulator is folded."
      echo "        Run with --keep, open Simulator.app, unfold the iPhone Duo ($udid) in its window, then rerun"
      echo "        scripts/appstore-shots.sh --no-build --sets duo-inner --simulator-id $udid"
      FAILED=$((FAILED + 1))
      rm -f "$probe"
      continue
    fi
    rm -f "$probe"
  fi
  orientations=(portrait)
  [[ $LANDSCAPE -eq 1 ]] && orientations+=(landscape)
  for orientation in "${orientations[@]}"; do
    dir="$OUT/en-US/$set"
    [[ "$orientation" == landscape ]] && dir="$OUT/en-US/$set-landscape"
    mkdir -p "$dir"
    n=0
    for frame in "${SELECTED[@]}"; do
      n=$((n + 1))
      name="${frame%%|*}"; autoplay="${frame##*|}"
      file="$dir/$(printf '%02d' "$n")-$name.png"
      log="$dir/$(printf '%02d' "$n")-$name.log"
      ready=0
      for attempt in 1 2; do
        xcrun simctl terminate "$udid" "$BUNDLE_ID" >/dev/null 2>&1 || true
        xcrun simctl launch --console-pty "$udid" "$BUNDLE_ID" \
          -AlibiForceScripted YES -AlibiSceneFreeze YES -AlibiAutoplay "$autoplay" \
          -AlibiOrientation "$orientation" >"$log" 2>&1 &
        LAUNCHER=$!
        for _ in $(seq 1 $((READY_TIMEOUT * 2))); do
          if grep -q ALIBI_STAGE_READY "$log" 2>/dev/null; then ready=1; break; fi
          sleep 0.5
        done
        if [[ $ready -eq 1 ]]; then
          # Autoplay pauses 0.7 s between steps; give it time to reach the frame and settle.
          sleep 6
          flag=(); [[ -n "$display" ]] && flag=(--display="$display")
          xcrun simctl io "$udid" screenshot ${flag[@]+"${flag[@]}"} --type=png "$file" >/dev/null 2>&1 || true
        fi
        kill "$LAUNCHER" 2>/dev/null || true
        LAUNCHER=""
        [[ $ready -eq 1 ]] && break
        echo "  retry $(basename "$file"): the stage was not ready after ${READY_TIMEOUT}s"
      done
      if [[ $ready -eq 0 ]]; then
        printf '  FAIL  %-32s the stage never became ready\n' "$(basename "$file")"
        FAILED=$((FAILED + 1))
        rm -f "$file"
        continue
      fi
      if [[ -f "$file" ]]; then
        # App Store Connect rejects images with an alpha channel, and simctl writes one. Flatten through a
        # maximum-quality JPEG (no alpha) back to PNG.
        sips -s format jpeg -s formatOptions 100 "$file" --out "$file.jpg" >/dev/null 2>&1 \
          && sips -s format png "$file.jpg" --out "$file" >/dev/null 2>&1 && rm -f "$file.jpg"
        if [[ $(stat -f %z "$file") -lt $BLANK_BYTES ]]; then
          printf '  FAIL  %-32s blank screen\n' "$(basename "$file")"
          FAILED=$((FAILED + 1))
        fi
        if sips -g hasAlpha "$file" | grep -q 'hasAlpha: yes'; then
          printf '  FAIL  %-32s has an alpha channel\n' "$(basename "$file")"
          FAILED=$((FAILED + 1))
        fi
        got="$(sips -g pixelWidth -g pixelHeight "$file" | awk '/pixelWidth/{w=$2}/pixelHeight/{h=$2}END{print w"x"h}')"
        want="$size"
        [[ "$orientation" == landscape ]] && want="${size#*x}x${size%x*}"
        if [[ "$got" == "$want" ]]; then
          printf '  ok    %-32s %s\n' "$(basename "$file")" "$got"
        else
          printf '  FAIL  %-32s %s (expected %s)\n' "$(basename "$file")" "$got" "$want"
          FAILED=$((FAILED + 1))
        fi
      else
        printf '  FAIL  %-32s no screenshot\n' "$(basename "$file")"
        FAILED=$((FAILED + 1))
      fi
    done
  done
done

step "Screenshots in $OUT/en-US"
if [[ $FAILED -gt 0 ]]; then
  echo "$FAILED screenshot(s) missing or the wrong size." >&2
  exit 1
fi
