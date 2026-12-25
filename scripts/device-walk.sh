#!/usr/bin/env bash
# Plays case walkthroughs on an iPhone or a simulator and keeps the console of each (decision D24).
#
# Usage: scripts/device-walk.sh (--device UDID | --simulator UDID) [--cases a,b,...] [--live | --scripted]
#                               [--out build/device-walk] [--no-build] [--timeout MINUTES]
#                               [--derived-data build/device-walk-dd] [--team TEAMID] [--allow-provisioning]
#
#   --device UDID        A connected iPhone, as `xcrun devicectl list devices` names it (identifier, UDID or name).
#   --simulator UDID     A simulator. It is booted if it is not, and shut down again afterwards in that case.
#   --cases a,b,...      Case IDs. Default: every bundled case with a diorama, as the app itself lists them.
#   --live               Live suspects (the default). If the model is not ready the app waits for it and then
#                        fails the case; it never falls back to the scripted suspects.
#   --scripted           Scripted suspects (-AlibiForceScripted YES).
#   --out DIR            Where <case>.log and summary.txt go (default build/device-walk).
#   --no-build           Use the app already built under --derived-data.
#   --timeout MINUTES    Per case, from launch to the end of the walkthrough (default 15).
#   --team TEAMID        Device builds: the signing team, or set ALIBI_TEAM. Without either the build uses
#                        Config/Local.xcconfig, which must exist. The team is passed to xcodebuild only; this
#                        script never writes it to a file and never creates or changes Config/Local.xcconfig.
#   --allow-provisioning Device builds: pass -allowProvisioningUpdates to xcodebuild. Off by default, so a run
#                        changes nothing on the developer account.
#
# What it does: builds Debug into its own derived data, installs the app (devicectl on a device, simctl on a
# simulator), and for each case launches it with -AlibiWalk <case> -AlibiSaves memory and the console attached.
# In-memory saves keep the player's progress, saves and Cold Case log untouched (the cold cases of such a run
# go to a temporary directory). Each console is written to <out>/<case>.log until the app prints
# `ALIBI_WALK done` or `ALIBI_WALK FAILED`, or the timeout passes; then the app is terminated. No screenshots
# are taken. At the end it prints a table (case, mode, outcome, stars, replies, fallbacks, median and slowest
# reply in seconds), writes it to <out>/summary.txt, and exits non-zero if any case failed: no verdict, the
# wrong culprit, a result other than the one the walkthrough file expects, or scripted suspects in a live run.
#
# A device run installs a Debug build over the app on the phone (the app's own data is kept). Put the Release
# build back afterwards. The phone must be unlocked, trusted and in Developer Mode.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

DEVICE=""
SIMULATOR=""
CASES=""
MODE="live"
OUT="build/device-walk"
DERIVED="build/device-walk-dd"
BUILD=1
TIMEOUT_MINUTES=15
TEAM="${ALIBI_TEAM:-}"
ALLOW_PROVISIONING=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --device) DEVICE="$2"; shift 2 ;;
    --simulator) SIMULATOR="$2"; shift 2 ;;
    --cases) CASES="$2"; shift 2 ;;
    --live) MODE="live"; shift ;;
    --scripted) MODE="scripted"; shift ;;
    --out) OUT="$2"; shift 2 ;;
    --no-build) BUILD=0; shift ;;
    --timeout) TIMEOUT_MINUTES="$2"; shift 2 ;;
    --derived-data) DERIVED="$2"; shift 2 ;;
    --team) TEAM="$2"; shift 2 ;;
    --allow-provisioning) ALLOW_PROVISIONING=1; shift ;;
    -h|--help) sed -n '2,32p' "$0"; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

step() { printf '\n==> %s\n' "$*"; }
die() { echo "error: $*" >&2; exit 1; }

if [[ -n "$DEVICE" && -n "$SIMULATOR" ]] || [[ -z "$DEVICE" && -z "$SIMULATOR" ]]; then
  echo "Pass exactly one of --device UDID and --simulator UDID" >&2; exit 2
fi
[[ "$TIMEOUT_MINUTES" =~ ^[0-9]+$ && "$TIMEOUT_MINUTES" -gt 0 ]] || { echo "--timeout takes whole minutes" >&2; exit 2; }
if [[ -n "$DEVICE" ]]; then KIND="device"; TARGET="$DEVICE"; else KIND="simulator"; TARGET="$SIMULATOR"; fi
mkdir -p "$OUT"

# ---------------------------------------------------------------------------
# The two targets: everything that differs between a device and a simulator is in these five functions.
# ---------------------------------------------------------------------------
BOOTED_HERE=0
LAUNCHER=""

target_prepare() {
  [[ "$KIND" == simulator ]] || return 0
  local state
  state="$(xcrun simctl list devices -j | python3 -c '
import json, sys
for devices in json.load(sys.stdin).get("devices", {}).values():
    for device in devices:
        if device.get("udid") == sys.argv[1]:
            print(device.get("state", ""))
' "$TARGET")"
  [[ -n "$state" ]] || die "no simulator has the UDID $TARGET"
  if [[ "$state" != Booted ]]; then
    xcrun simctl boot "$TARGET"
    BOOTED_HERE=1
  fi
  xcrun simctl bootstatus "$TARGET" -b >/dev/null
}

target_install() {
  if [[ "$KIND" == device ]]; then
    xcrun devicectl device install app --device "$TARGET" "$APP"
  else
    xcrun simctl install "$TARGET" "$APP"
  fi
}

# target_launch LOG ARGS...: starts the app with its console going to LOG, in the background (LAUNCHER).
target_launch() {
  local log="$1"; shift
  if [[ "$KIND" == device ]]; then
    # --console bridges the app's stdout and waits for the app; the first -- ends devicectl's own options.
    xcrun devicectl device process launch --device "$TARGET" --console --terminate-existing \
      -- "$BUNDLE_ID" "$@" >"$log" 2>&1 &
  else
    xcrun simctl launch --console-pty --terminate-running-process "$TARGET" "$BUNDLE_ID" "$@" >"$log" 2>&1 &
  fi
  LAUNCHER=$!
}

# Stops the app and the console attached to it.
target_terminate() {
  if [[ "$KIND" == device ]]; then
    # devicectl forwards a catchable signal to the app it launched with --console.
    if [[ -n "$LAUNCHER" ]] && kill -0 "$LAUNCHER" 2>/dev/null; then
      kill -TERM "$LAUNCHER" 2>/dev/null || true
      for _ in 1 2 3 4 5 6 7 8 9 10; do kill -0 "$LAUNCHER" 2>/dev/null || break; sleep 0.5; done
    fi
    # Whatever is left of the app goes by process ID.
    local list pid
    list="$(mktemp -t alibi-walk-processes)"
    if xcrun devicectl device info processes --device "$TARGET" --json-output "$list" >/dev/null 2>&1; then
      for pid in $(python3 -c '
import json, sys
try:
    processes = json.load(open(sys.argv[1])).get("result", {}).get("runningProcesses", [])
except Exception:
    processes = []
for process in processes:
    if "/Alibi.app/Alibi" in str(process.get("executable", "")):
        print(process.get("processIdentifier", ""))
' "$list"); do
        xcrun devicectl device process terminate --device "$TARGET" --pid "$pid" --kill >/dev/null 2>&1 || true
      done
    fi
    rm -f "$list"
  else
    xcrun simctl terminate "$TARGET" "$BUNDLE_ID" >/dev/null 2>&1 || true
  fi
  [[ -n "$LAUNCHER" ]] && kill "$LAUNCHER" 2>/dev/null || true
  [[ -n "$LAUNCHER" ]] && wait "$LAUNCHER" 2>/dev/null || true
  LAUNCHER=""
}

target_finish() {
  if [[ "$KIND" == simulator && $BOOTED_HERE -eq 1 ]]; then
    xcrun simctl shutdown "$TARGET" >/dev/null 2>&1 || true
    BOOTED_HERE=0
  fi
}

cleanup() {
  if [[ -n "$LAUNCHER" ]]; then target_terminate; fi
  target_finish
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

# ---------------------------------------------------------------------------
# Build
# ---------------------------------------------------------------------------
if [[ "$KIND" == device ]]; then
  PRODUCTS="$DERIVED/Build/Products/Debug-iphoneos"
else
  PRODUCTS="$DERIVED/Build/Products/Debug-iphonesimulator"
fi

if [[ $BUILD -eq 1 ]]; then
  command -v xcodegen >/dev/null || die "xcodegen not found (brew install xcodegen)"
  xcodegen generate --quiet
  BUILD_ARGS=(-project Alibi.xcodeproj -scheme Alibi -configuration Debug -derivedDataPath "$DERIVED")
  if [[ "$KIND" == device ]]; then
    BUILD_ARGS+=(-destination "generic/platform=iOS")
    if [[ -n "$TEAM" ]]; then
      # On the command line only: nothing about the team is written anywhere.
      BUILD_ARGS+=("DEVELOPMENT_TEAM=$TEAM")
    elif ! grep -qE '^[[:space:]]*DEVELOPMENT_TEAM[[:space:]]*=[[:space:]]*[A-Za-z0-9]+' Config/Local.xcconfig 2>/dev/null; then
      die "no signing team: pass --team, set ALIBI_TEAM, or set DEVELOPMENT_TEAM in Config/Local.xcconfig (see docs/RELEASE.md)"
    fi
    [[ $ALLOW_PROVISIONING -eq 1 ]] && BUILD_ARGS+=(-allowProvisioningUpdates)
    step "Build (Debug, device)"
  else
    BUILD_ARGS+=(-destination "generic/platform=iOS Simulator")
    step "Build (Debug, simulator)"
  fi
  xcodebuild "${BUILD_ARGS[@]}" build -quiet
fi
APP="$PRODUCTS/Alibi.app"
[[ -d "$APP" ]] || die "Alibi.app not found under $PRODUCTS (run without --no-build)"
# Config/Local.xcconfig may give the app another bundle identifier: ask the build.
BUNDLE_ID="$(plutil -extract CFBundleIdentifier raw "$APP/Info.plist")"
[[ -n "$BUNDLE_ID" ]] || die "the built app has no bundle identifier"

# ---------------------------------------------------------------------------
# Install
# ---------------------------------------------------------------------------
step "Install on the $KIND"
target_prepare
target_install

# wait_for LOG SECONDS: 0 once the walkthrough ended (done or FAILED), 1 if the app went away first, 2 on timeout.
wait_for() {
  local log="$1" limit="$2" waited=0
  while [[ $waited -lt $limit ]]; do
    if grep -qE 'ALIBI_WALK (done|FAILED)' "$log" 2>/dev/null; then return 0; fi
    if ! kill -0 "$LAUNCHER" 2>/dev/null; then
      # The console closed: one last look, then the app is gone.
      grep -qE 'ALIBI_WALK (done|FAILED)' "$log" 2>/dev/null && return 0
      return 1
    fi
    sleep 1
    waited=$((waited + 1))
  done
  return 2
}

# ---------------------------------------------------------------------------
# Cases
# ---------------------------------------------------------------------------
if [[ -z "$CASES" ]]; then
  step "Ask the app for its cases"
  list_log="$OUT/cases.log"
  target_launch "$list_log" -AlibiWalk list -AlibiSaves memory -AlibiForceScripted YES
  wait_for "$list_log" 120 || true
  target_terminate
  CASES="$(tr -d '\r' <"$list_log" | sed -n 's/.*ALIBI_WALK cases //p' | head -1)"
  [[ -n "$CASES" ]] || { tail -5 "$list_log" >&2 || true; die "the app did not list its cases (see $list_log)"; }
  echo "$CASES"
fi
IFS=',' read -r -a case_list <<<"$CASES"

MODE_ARGS=(-AlibiWalkLive YES)
[[ "$MODE" == scripted ]] && MODE_ARGS=(-AlibiForceScripted YES)

for case_id in "${case_list[@]}"; do
  [[ "$case_id" =~ ^[a-z0-9-]+$ ]] || die "'$case_id' is not a case ID"
  step "$case_id ($MODE)"
  log="$OUT/$case_id.log"
  target_launch "$log" -AlibiWalk "$case_id" -AlibiSaves memory "${MODE_ARGS[@]}"
  ended=0
  wait_for "$log" $((TIMEOUT_MINUTES * 60)) || ended=$?
  target_terminate
  case "$ended" in
    1) echo "DEVICE_WALK the app stopped before the walkthrough ended" >>"$log" ;;
    2) echo "DEVICE_WALK timed out after $TIMEOUT_MINUTES minutes" >>"$log" ;;
  esac
  tr -d '\r' <"$log" | grep -E '^(ALIBI_MODE|ALIBI_WALK (verdict|expected|FAILED|done)|DEVICE_WALK)' | sed 's/^/  /' || true
done

# ---------------------------------------------------------------------------
# Summary
# ---------------------------------------------------------------------------
step "Summary"
python3 - "$OUT" "$KIND" "$MODE" "${case_list[@]}" <<'PY' | tee "$OUT/summary.txt"
import re, statistics, sys

out, kind, wanted = sys.argv[1], sys.argv[2], sys.argv[3]
rows, failed = [], 0
for case in sys.argv[4:]:
    try:
        lines = open(f"{out}/{case}.log", errors="replace").read().replace("\r", "").split("\n")
    except OSError:
        lines = []
    mode, outcome, stars, expected, problem, done = "?", "", "", None, "", False
    seconds, fallbacks = [], 0
    for line in lines:
        if line.startswith("ALIBI_MODE "):
            mode = line[len("ALIBI_MODE "):].strip()
        elif line.startswith("ALIBI_REPLY "):
            found = re.search(r" seconds=([0-9.]+) source=(\S+) refunded=(\S+)", line)
            if found:
                seconds.append(float(found.group(1)))
                if found.group(2) not in ("model", "scripted"):
                    fallbacks += 1
        elif line.startswith("ALIBI_WALK verdict "):
            found = re.match(r"ALIBI_WALK verdict (\S+) stars (-?\d+)", line)
            if found:
                outcome, stars = found.group(1), found.group(2)
        elif line.startswith("ALIBI_WALK expected "):
            found = re.match(r"ALIBI_WALK expected (\S+) stars (-?\d+)", line)
            if found:
                expected = (found.group(1), found.group(2))
        elif line.startswith("ALIBI_WALK FAILED"):
            problem = line[len("ALIBI_WALK FAILED"):].strip() or "the walkthrough failed"
        elif line.startswith("ALIBI_WALK done"):
            done = True
        elif line.startswith("DEVICE_WALK "):
            problem = problem or line[len("DEVICE_WALK "):].strip()
    if not problem and not done:
        problem = "no end of the walkthrough in the console"
    if not problem and not outcome:
        problem = "no verdict"
    if not problem and outcome == "wrongCulprit":
        problem = "wrong culprit"
    if not problem and expected and expected != (outcome, stars):
        problem = f"{outcome} with {stars} stars, the walkthrough expects {expected[0]} with {expected[1]}"
    if not problem and wanted == "live" and mode != "live":
        problem = f"played {mode}, not live"
    if problem:
        failed += 1
    rows.append((case, mode, problem and f"FAILED: {problem}" or outcome, stars or "-", str(len(seconds)), str(fallbacks),
                 f"{statistics.median(seconds):.2f}" if seconds else "-", f"{max(seconds):.2f}" if seconds else "-"))

head = ("case", "mode", "outcome", "stars", "replies", "fallbacks", "median s", "slowest s")
widths = [max(len(row[i]) for row in rows + [head]) for i in range(len(head))]
print(f"Alibi walkthroughs on a {kind}, {wanted} suspects asked for")
for row in [head] + rows:
    print("  ".join(cell.ljust(widths[i]) for i, cell in enumerate(row)).rstrip())
print(f"{len(rows) - failed} of {len(rows)} walkthroughs ended as they should.")
sys.exit(1 if failed else 0)
PY
