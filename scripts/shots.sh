#!/usr/bin/env bash
# Screenshot contact sheet of the 3D stage (PLAN-3D 6.2).
#
# Usage: scripts/shots.sh [--case <id>] [--states a,b,c] [--device duo|iphone|both] [--layouts split,stacked]
#                         [--out build/shots] [--derived-data build/shots-dd] [--ready-timeout 90]
#                         [--no-build] [--keep]
#
# Creates its own simulators (never the shared ones; an iPhone Duo and an iPhone 16 Pro Max), builds the app
# once, then for every state and layout launches it with -AlibiForceScripted YES -AlibiScene <state>
# -AlibiSceneFreeze YES -AlibiForceLayout <layout> (and -AlibiCase <id>), waits for ALIBI_STAGE_READY on stdout
# (the first frame can take many seconds), takes a screenshot (outer display on the iPhone Duo), and writes
# <out>/index.html. With --case and no --states, the app lists the case's states itself (-AlibiListStates).
# One simulator is booted at a time and each is shut down before the next. Review against PLAN-3D 6.2.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

ALL_STATES="title,briefing,overview,room-domeRoom,room-archive,room-reception,room-giftShop,room-keyNook,room-eastStairs"
for s in vance park bell; do for m in calm evasive nervous caught; do ALL_STATES+=",suspect-$s-$m"; done; done
for e in display-case till-log key-log coat-ticket sale-memo; do ALL_STATES+=",examine-$e"; done
ALL_STATES+=",present-hit,lineup,reveal-accused,reveal-hidingPlace,reveal-lensFound,reveal-restored"

STATES=""
CASE_ID=""
DEVICE="duo"
LAYOUTS="split,stacked"
OUT="build/shots"
DERIVED="build/shots-dd"
BUILD=1
KEEP=0
READY_TIMEOUT=90
BUNDLE_ID="com.dylanvo20k.alibi"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --states) STATES="$2"; shift 2 ;;
    --case) CASE_ID="$2"; shift 2 ;;
    --device) DEVICE="$2"; shift 2 ;;
    --layouts) LAYOUTS="$2"; shift 2 ;;
    --out) OUT="$2"; shift 2 ;;
    --derived-data) DERIVED="$2"; shift 2 ;;
    --ready-timeout) READY_TIMEOUT="$2"; shift 2 ;;
    --no-build) BUILD=0; shift ;;
    --keep) KEEP=1; shift ;;
    -h|--help) sed -n '2,13p' "$0"; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

mkdir -p "$OUT"
step() { printf '\n==> %s\n' "$*"; }

# Creates (or reuses) our own simulator of a device type and runtime. Prints its UDID.
own_simulator() {
  local mine="$1" type="$2" runtime="$3" existing
  existing="$(xcrun simctl list devices | sed -n "s/^ *$mine (\([0-9A-F-]*\)).*/\1/p" | head -1)"
  if [[ -n "$existing" ]]; then echo "$existing"; return; fi
  xcrun simctl create "$mine" "com.apple.CoreSimulator.SimDeviceType.$type" "com.apple.CoreSimulator.SimRuntime.$runtime"
}

DUO="Alibi-shots-duo|iPhone-Duo|iOS-27-2-iPhone19-4|1"
PROMAX="Alibi-shots-16pm|iPhone-16-Pro-Max|iOS-27-2|"
TARGETS=()
case "$DEVICE" in
  duo) TARGETS=("$DUO") ;;
  iphone) TARGETS=("$PROMAX") ;;
  both) TARGETS=("$DUO" "$PROMAX") ;;
  *) echo "Unknown device: $DEVICE" >&2; exit 2 ;;
esac
CASE_ARGS=()
[[ -n "$CASE_ID" ]] && CASE_ARGS=(-AlibiCase "$CASE_ID")

APP=""
if [[ $BUILD -eq 1 ]]; then
  step "Build"
  command -v xcodegen >/dev/null && xcodegen generate --quiet
  xcodebuild -project Alibi.xcodeproj -scheme Alibi -configuration Debug \
    -destination "generic/platform=iOS Simulator" -derivedDataPath "$DERIVED" build -quiet
fi
APP="$(find "$DERIVED/Build/Products/Debug-iphonesimulator" -maxdepth 1 -name 'Alibi.app' | head -1)"
[[ -d "$APP" ]] || { echo "Alibi.app not found under $DERIVED" >&2; exit 1; }

CREATED=()
ROWS=""
for target in "${TARGETS[@]}"; do
  IFS='|' read -r mine type runtime display <<<"$target"
  step "Simulator $mine ($type)"
  udid="$(own_simulator "$mine" "$type" "$runtime")"
  CREATED+=("$udid")
  xcrun simctl boot "$udid" 2>/dev/null || true
  xcrun simctl bootstatus "$udid" -b >/dev/null
  xcrun simctl install "$udid" "$APP"

  if [[ -z "$STATES" && -n "$CASE_ID" ]]; then
    # Ask the app for the case's states.
    list_log="$OUT/states-$CASE_ID.log"
    xcrun simctl launch --console-pty "$udid" "$BUNDLE_ID" -AlibiForceScripted YES ${CASE_ARGS[@]+"${CASE_ARGS[@]}"} \
      -AlibiListStates YES >"$list_log" 2>&1 &
    lister=$!
    for _ in $(seq 1 $((READY_TIMEOUT * 2))); do grep -q "ALIBI_STATES" "$list_log" 2>/dev/null && break; sleep 0.5; done
    kill "$lister" 2>/dev/null || true
    xcrun simctl terminate "$udid" "$BUNDLE_ID" >/dev/null 2>&1 || true
    STATES="$(sed -n "s/.*ALIBI_STATES $CASE_ID //p" "$list_log" | head -1 | tr -d '\r')"
    [[ -n "$STATES" ]] || { echo "The app did not list states for $CASE_ID (is the case playable?)" >&2; STATES="$ALL_STATES"; }
  fi
  [[ -n "$STATES" ]] || STATES="$ALL_STATES"
  display_flag=()
  [[ -n "$display" ]] && display_flag=(--display="$display")
  tag="${mine#Alibi-shots-}"

  IFS=',' read -r -a state_list <<<"$STATES"
  IFS=',' read -r -a layout_list <<<"$LAYOUTS"
  for layout in "${layout_list[@]}"; do
    for state in "${state_list[@]}"; do
      name="$state-$layout-$tag"
      log="$OUT/$name.log"
      xcrun simctl terminate "$udid" "$BUNDLE_ID" >/dev/null 2>&1 || true
      xcrun simctl launch --console-pty "$udid" "$BUNDLE_ID" \
        -AlibiForceScripted YES ${CASE_ARGS[@]+"${CASE_ARGS[@]}"} -AlibiScene "$state" -AlibiSceneFreeze YES -AlibiForceLayout "$layout" \
        >"$log" 2>&1 &
      launcher=$!
      ready=0
      for _ in $(seq 1 $((READY_TIMEOUT * 2))); do
        if grep -q ALIBI_STAGE_READY "$log" 2>/dev/null; then ready=1; break; fi
        sleep 0.5
      done
      sleep 0.5
      xcrun simctl io "$udid" screenshot ${display_flag[@]+"${display_flag[@]}"} "$OUT/$name.png" >/dev/null 2>&1 || true
      kill "$launcher" 2>/dev/null || true
      xcrun simctl terminate "$udid" "$BUNDLE_ID" >/dev/null 2>&1 || true
      status="ready"; [[ $ready -eq 1 ]] || status="NOT READY after ${READY_TIMEOUT}s"
      printf '  %-40s %s\n' "$name" "$status"
      ROWS+="<figure><img src=\"$name.png\" loading=\"lazy\"><figcaption>$name ($status)</figcaption></figure>"$'\n'
    done
  done
  # One simulator booted at a time.
  xcrun simctl shutdown "$udid" >/dev/null 2>&1 || true
done

cat >"$OUT/index.html" <<HTML
<!doctype html><meta charset="utf-8"><title>Alibi stage shots</title>
<style>body{background:#111;color:#ddd;font:13px system-ui;margin:16px}
main{display:grid;grid-template-columns:repeat(auto-fill,minmax(220px,1fr));gap:12px}
img{width:100%;border-radius:6px;background:#000}figure{margin:0}</style>
<h1>Stage shots</h1><main>
$ROWS</main>
HTML
step "Wrote $OUT/index.html"

if [[ $KEEP -eq 0 ]]; then
  for udid in "${CREATED[@]}"; do
    xcrun simctl shutdown "$udid" >/dev/null 2>&1 || true
    xcrun simctl delete "$udid" >/dev/null 2>&1 || true
  done
fi
