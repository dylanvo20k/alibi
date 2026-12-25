#!/usr/bin/env bash
# Screenshot contact sheet of the 3D stage (PLAN-3D 6.2), or of any screen a launch argument can reach.
#
# Usage: scripts/shots.sh [--case <id>] [--states a,b,c] [--device duo|iphone|small|both|all] [--layouts split,stacked]
#                         [--launch-args "<args>" --name <label>] [--settle 0.5]
#                         [--out build/shots] [--derived-data build/shots-dd] [--ready-timeout 90]
#                         [--no-build] [--keep]
#
# Devices: duo (iPhone Duo, outer display), iphone (iPhone 16 Pro Max), small (iPhone 17e); both is duo and
# iphone, all is the three. A comma-separated list (duo,small) also works.
#
# Creates its own simulators, named after this run (Alibi-shots-<date>-<time>-<pid>-<device>), so two runs at
# once never share one and no existing simulator is ever booted. They are deleted when the script exits, also
# when it fails or is interrupted; --keep leaves them and prints their UDIDs. The app is built once.
#
# Stage states (the default): for every state and layout the app is launched with -AlibiForceScripted YES
# -AlibiScene <state> -AlibiSceneFreeze YES -AlibiForceLayout <layout> (and -AlibiCase <id>). With --case and no
# --states, the app lists the case's states itself (-AlibiListStates). Files: <out>/<state>-<layout>-<device>.png.
#
# Any other screen: --launch-args "<args>" --name <label> launches the app once per device with
# -AlibiForceScripted YES -AlibiSceneFreeze YES -AlibiSaves memory followed by <args> (split on spaces; a later
# argument wins, so "-AlibiSaves file" overrides), for example --launch-args "-AlibiFront cases" --name
# case-select. Files: <out>/<label>-<device>.png, or <label>-<layout>-<device>.png when --layouts is given.
#
# Either way the script waits for ALIBI_STAGE_READY on stdout (the first frame can take many seconds) and then
# --settle seconds, takes the screenshot, and writes <out>/index.html. One simulator is booted at a time and
# each is shut down before the next. Review against PLAN-3D 6.2.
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
LAYOUTS=""
LAUNCH_ARGS=""
LABEL=""
SETTLE=""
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
    --launch-args) LAUNCH_ARGS="$2"; shift 2 ;;
    --name) LABEL="$2"; shift 2 ;;
    --settle) SETTLE="$2"; shift 2 ;;
    --out) OUT="$2"; shift 2 ;;
    --derived-data) DERIVED="$2"; shift 2 ;;
    --ready-timeout) READY_TIMEOUT="$2"; shift 2 ;;
    --no-build) BUILD=0; shift ;;
    --keep) KEEP=1; shift ;;
    -h|--help) sed -n '2,27p' "$0"; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

CUSTOM=0
if [[ -n "$LAUNCH_ARGS" || -n "$LABEL" ]]; then
  CUSTOM=1
  [[ -n "$LAUNCH_ARGS" && -n "$LABEL" ]] || { echo "--launch-args and --name go together" >&2; exit 2; }
  [[ "$LABEL" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "--name is used in file names: letters, digits, '.', '_' and '-' only" >&2; exit 2; }
  [[ -z "$STATES" && -z "$CASE_ID" ]] || { echo "--launch-args replaces --case and --states (put -AlibiCase <id> in the arguments)" >&2; exit 2; }
  # A front-of-house screen fades in after the stage is ready.
  [[ -n "$SETTLE" ]] || SETTLE=2
else
  [[ -n "$LAYOUTS" ]] || LAYOUTS="split,stacked"
  [[ -n "$SETTLE" ]] || SETTLE=0.5
fi

# device -> "tag|device type|runtime|display"
target_spec() {
  case "$1" in
    duo) echo "duo|iPhone-Duo|iOS-27-2-iPhone19-4|1" ;;
    iphone) echo "16pm|iPhone-16-Pro-Max|iOS-27-2|" ;;
    small) echo "17e|iPhone-17e|iOS-27-2|" ;;
    *) echo "Unknown device: $1 (duo, iphone, small, both, all)" >&2; return 2 ;;
  esac
}
case "$DEVICE" in
  both) DEVICE="duo,iphone" ;;
  all) DEVICE="duo,iphone,small" ;;
esac
TARGETS=()
IFS=',' read -r -a device_list <<<"$DEVICE"
for device in "${device_list[@]}"; do
  spec="$(target_spec "$device")" || exit 2
  TARGETS+=("$spec")
done
[[ ${#TARGETS[@]} -gt 0 ]] || { echo "No device chosen" >&2; exit 2; }

CASE_ARGS=()
[[ -n "$CASE_ID" ]] && CASE_ARGS=(-AlibiCase "$CASE_ID")
EXTRA_ARGS=()
[[ $CUSTOM -eq 1 ]] && read -r -a EXTRA_ARGS <<<"$LAUNCH_ARGS"

mkdir -p "$OUT"
step() { printf '\n==> %s\n' "$*"; }

# The simulators this run created, deleted on any exit unless --keep.
RUN_ID="$(date +%Y%m%d-%H%M%S)-$$"
CREATED=()
LAUNCHER=""
cleanup() {
  [[ -n "$LAUNCHER" ]] && kill "$LAUNCHER" 2>/dev/null || true
  for udid in ${CREATED[@]+"${CREATED[@]}"}; do
    xcrun simctl shutdown "$udid" >/dev/null 2>&1 || true
    if [[ $KEEP -eq 1 ]]; then
      echo "Kept simulator $udid"
    else
      xcrun simctl delete "$udid" >/dev/null 2>&1 || true
    fi
  done
  CREATED=()
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

if [[ $BUILD -eq 1 ]]; then
  step "Build"
  command -v xcodegen >/dev/null && xcodegen generate --quiet
  xcodebuild -project Alibi.xcodeproj -scheme Alibi -configuration Debug \
    -destination "generic/platform=iOS Simulator" -derivedDataPath "$DERIVED" build -quiet
fi
APP="$(find "$DERIVED/Build/Products/Debug-iphonesimulator" -maxdepth 1 -name 'Alibi.app' 2>/dev/null | head -1)"
[[ -d "$APP" ]] || { echo "Alibi.app not found under $DERIVED (run without --no-build)" >&2; exit 1; }

ROWS=""
SHOTS=0
NOT_READY=0

# shoot UDID NAME DISPLAY ARGS...: launches with ARGS, waits for the stage, writes <out>/NAME.png and NAME.log.
shoot() {
  local udid="$1" name="$2" display="$3"; shift 3
  local log="$OUT/$name.log" ready=0 status display_flag=()
  [[ -n "$display" ]] && display_flag=(--display="$display")
  xcrun simctl terminate "$udid" "$BUNDLE_ID" >/dev/null 2>&1 || true
  xcrun simctl launch --console-pty "$udid" "$BUNDLE_ID" "$@" >"$log" 2>&1 &
  LAUNCHER=$!
  for _ in $(seq 1 $((READY_TIMEOUT * 2))); do
    if grep -q ALIBI_STAGE_READY "$log" 2>/dev/null; then ready=1; break; fi
    sleep 0.5
  done
  sleep "$SETTLE"
  xcrun simctl io "$udid" screenshot ${display_flag[@]+"${display_flag[@]}"} "$OUT/$name.png" >/dev/null 2>&1 || true
  kill "$LAUNCHER" 2>/dev/null || true
  LAUNCHER=""
  xcrun simctl terminate "$udid" "$BUNDLE_ID" >/dev/null 2>&1 || true
  status="ready"
  if [[ $ready -ne 1 ]]; then status="NOT READY after ${READY_TIMEOUT}s"; NOT_READY=$((NOT_READY + 1)); fi
  [[ -f "$OUT/$name.png" ]] && SHOTS=$((SHOTS + 1)) || status="$status, NO IMAGE"
  printf '  %-40s %s\n' "$name" "$status"
  ROWS+="<figure><img src=\"$name.png\" loading=\"lazy\"><figcaption>$name ($status)</figcaption></figure>"$'\n'
}

for target in "${TARGETS[@]}"; do
  IFS='|' read -r tag type runtime display <<<"$target"
  mine="Alibi-shots-$RUN_ID-$tag"
  step "Simulator $mine ($type)"
  udid="$(xcrun simctl create "$mine" "com.apple.CoreSimulator.SimDeviceType.$type" "com.apple.CoreSimulator.SimRuntime.$runtime")"
  CREATED+=("$udid")
  xcrun simctl boot "$udid"
  xcrun simctl bootstatus "$udid" -b >/dev/null
  xcrun simctl install "$udid" "$APP"

  if [[ $CUSTOM -eq 1 ]]; then
    defaults=(-AlibiForceScripted YES -AlibiSceneFreeze YES -AlibiSaves memory)
    if [[ -n "$LAYOUTS" ]]; then
      IFS=',' read -r -a layout_list <<<"$LAYOUTS"
      for layout in "${layout_list[@]}"; do
        shoot "$udid" "$LABEL-$layout-$tag" "$display" "${defaults[@]}" -AlibiForceLayout "$layout" ${EXTRA_ARGS[@]+"${EXTRA_ARGS[@]}"}
      done
    else
      shoot "$udid" "$LABEL-$tag" "$display" "${defaults[@]}" ${EXTRA_ARGS[@]+"${EXTRA_ARGS[@]}"}
    fi
  else
    if [[ -z "$STATES" && -n "$CASE_ID" ]]; then
      # Ask the app for the case's states.
      list_log="$OUT/states-$CASE_ID.log"
      xcrun simctl launch --console-pty "$udid" "$BUNDLE_ID" -AlibiForceScripted YES ${CASE_ARGS[@]+"${CASE_ARGS[@]}"} \
        -AlibiListStates YES >"$list_log" 2>&1 &
      LAUNCHER=$!
      for _ in $(seq 1 $((READY_TIMEOUT * 2))); do grep -q "ALIBI_STATES" "$list_log" 2>/dev/null && break; sleep 0.5; done
      kill "$LAUNCHER" 2>/dev/null || true
      LAUNCHER=""
      xcrun simctl terminate "$udid" "$BUNDLE_ID" >/dev/null 2>&1 || true
      STATES="$(sed -n "s/.*ALIBI_STATES $CASE_ID //p" "$list_log" | head -1 | tr -d '\r')"
      [[ -n "$STATES" ]] || { echo "The app did not list states for $CASE_ID (is the case playable?)" >&2; STATES="$ALL_STATES"; }
    fi
    [[ -n "$STATES" ]] || STATES="$ALL_STATES"
    IFS=',' read -r -a state_list <<<"$STATES"
    IFS=',' read -r -a layout_list <<<"$LAYOUTS"
    for layout in "${layout_list[@]}"; do
      for state in "${state_list[@]}"; do
        shoot "$udid" "$state-$layout-$tag" "$display" -AlibiForceScripted YES ${CASE_ARGS[@]+"${CASE_ARGS[@]}"} \
          -AlibiScene "$state" -AlibiSceneFreeze YES -AlibiForceLayout "$layout"
      done
    done
  fi
  # One simulator booted at a time.
  xcrun simctl shutdown "$udid" >/dev/null 2>&1 || true
done

# The contact sheet lists every image in the folder, so shots from several runs sit on one page.
if [[ -f "$OUT/index.html" ]]; then
  OLD_ROWS="$(sed -n '/^<figure>/p' "$OUT/index.html" | while IFS= read -r row; do
    file="$(printf '%s' "$row" | sed -n 's/.*<img src="\([^"]*\)".*/\1/p')"
    [[ -f "$OUT/$file" ]] && ! printf '%s' "$ROWS" | grep -qF "src=\"$file\"" && printf '%s\n' "$row"
    true
  done)"
  [[ -n "$OLD_ROWS" ]] && ROWS="$OLD_ROWS"$'\n'"$ROWS"
fi
cat >"$OUT/index.html" <<HTML
<!doctype html><meta charset="utf-8"><title>Alibi stage shots</title>
<style>body{background:#111;color:#ddd;font:13px system-ui;margin:16px}
main{display:grid;grid-template-columns:repeat(auto-fill,minmax(220px,1fr));gap:12px}
img{width:100%;border-radius:6px;background:#000}figure{margin:0}</style>
<h1>Stage shots</h1><main>
$ROWS</main>
HTML
step "Wrote $OUT/index.html ($SHOTS new image(s))"
if [[ $NOT_READY -gt 0 ]]; then
  echo "$NOT_READY shot(s) were taken before the stage reported ready; check them." >&2
fi
