#!/usr/bin/env bash
# Screenshot contact sheet of the 3D stage (PLAN-3D 6.2).
#
# Usage: scripts/shots.sh [--states a,b,c] [--device duo|iphone|both] [--layouts split,stacked]
#                         [--out build/shots] [--derived-data build/shots-dd] [--ready-timeout 90]
#                         [--no-build] [--keep]
#
# Creates its own simulators (never the shared ones), builds the app once, then for every state and layout
# launches it with -AlibiForceScripted YES -AlibiScene <state> -AlibiSceneFreeze YES -AlibiForceLayout <layout>,
# waits for ALIBI_STAGE_READY on stdout (the first frame can take many seconds), takes a screenshot (outer
# display on the iPhone Duo), and writes <out>/index.html. Review the images against the rubric in PLAN-3D 6.2.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

ALL_STATES="title,briefing,overview,room-domeRoom,room-archive,room-reception,room-giftShop,room-keyNook,room-eastStairs"
for s in vance park bell; do for m in calm evasive nervous caught; do ALL_STATES+=",suspect-$s-$m"; done; done
for e in display-case till-log key-log coat-ticket sale-memo; do ALL_STATES+=",examine-$e"; done
ALL_STATES+=",present-hit,lineup,reveal-accused,reveal-archive,reveal-lensFound,reveal-restored"

STATES="$ALL_STATES"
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
    --device) DEVICE="$2"; shift 2 ;;
    --layouts) LAYOUTS="$2"; shift 2 ;;
    --out) OUT="$2"; shift 2 ;;
    --derived-data) DERIVED="$2"; shift 2 ;;
    --ready-timeout) READY_TIMEOUT="$2"; shift 2 ;;
    --no-build) BUILD=0; shift ;;
    --keep) KEEP=1; shift ;;
    -h|--help) sed -n '2,11p' "$0"; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

mkdir -p "$OUT"
step() { printf '\n==> %s\n' "$*"; }

# Device type and runtime of the first simulator with this exact name.
device_spec() {
  xcrun simctl list devices -j | /usr/bin/python3 -c '
import json, sys
name = sys.argv[1]
for runtime, devices in json.load(sys.stdin)["devices"].items():
    for d in devices:
        if d["name"] == name and d.get("isAvailable", True):
            print(d["deviceTypeIdentifier"], runtime); sys.exit(0)
sys.exit(1)' "$1"
}

# Creates (or reuses) our own simulator from a shared one's type and runtime. Prints its UDID.
own_simulator() {
  local shared="$1" mine="$2" existing spec
  existing="$(xcrun simctl list devices | sed -n "s/^ *$mine (\([0-9A-F-]*\)).*/\1/p" | head -1)"
  if [[ -n "$existing" ]]; then echo "$existing"; return; fi
  spec="$(device_spec "$shared")" || { echo "No simulator named '$shared'" >&2; exit 1; }
  # shellcheck disable=SC2086
  xcrun simctl create "$mine" $spec
}

TARGETS=()
case "$DEVICE" in
  duo) TARGETS=("iPhone Duo|Alibi-shots-duo|1") ;;
  iphone) TARGETS=("iPhone 17|Alibi-shots-17|") ;;
  both) TARGETS=("iPhone Duo|Alibi-shots-duo|1" "iPhone 17|Alibi-shots-17|") ;;
  *) echo "Unknown device: $DEVICE" >&2; exit 2 ;;
esac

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
  IFS='|' read -r shared mine display <<<"$target"
  step "Simulator $mine (from $shared)"
  udid="$(own_simulator "$shared" "$mine")"
  CREATED+=("$udid")
  xcrun simctl boot "$udid" 2>/dev/null || true
  xcrun simctl bootstatus "$udid" -b >/dev/null
  xcrun simctl install "$udid" "$APP"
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
        -AlibiForceScripted YES -AlibiScene "$state" -AlibiSceneFreeze YES -AlibiForceLayout "$layout" \
        >"$log" 2>&1 &
      launcher=$!
      ready=0
      for _ in $(seq 1 $((READY_TIMEOUT * 2))); do
        if grep -q ALIBI_STAGE_READY "$log" 2>/dev/null; then ready=1; break; fi
        sleep 0.5
      done
      sleep 0.5
      xcrun simctl io "$udid" screenshot "${display_flag[@]}" "$OUT/$name.png" >/dev/null 2>&1 || true
      kill "$launcher" 2>/dev/null || true
      xcrun simctl terminate "$udid" "$BUNDLE_ID" >/dev/null 2>&1 || true
      status="ready"; [[ $ready -eq 1 ]] || status="NOT READY after ${READY_TIMEOUT}s"
      printf '  %-40s %s\n' "$name" "$status"
      ROWS+="<figure><img src=\"$name.png\" loading=\"lazy\"><figcaption>$name ($status)</figcaption></figure>"$'\n'
    done
  done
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
