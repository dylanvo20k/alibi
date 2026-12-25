#!/usr/bin/env bash
# Alibi CI check: layering greps, project generation, build, and tests on an iPhone simulator.
#
# Usage: scripts/check.sh [--simulator NAME | --simulator-id UDID] [--derived-data PATH]
#                         [--skip-tests] [--greps-only]
# Env:   ALIBI_SIMULATOR (a simulator's name), ALIBI_SIMULATOR_ID (a simulator's UDID),
#        ALIBI_DERIVED_DATA (default build/check)
#
# With no simulator given, the script creates a private iPhone Duo simulator (the iOS 27.2 runtime for the Duo,
# or else the newest installed runtime that has the device), builds and tests on it, and deletes it on exit,
# whether the run passed or failed. It never picks a simulator by a default name, so two runs at once do not
# collide and no simulator kept for other work is ever booted. A simulator named with --simulator or
# ALIBI_SIMULATOR must be the only one of that name (pass --simulator-id otherwise); it is used and left alone.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

SIMULATOR="${ALIBI_SIMULATOR:-}"
SIMULATOR_ID="${ALIBI_SIMULATOR_ID:-}"
DERIVED_DATA="${ALIBI_DERIVED_DATA:-build/check}"
SKIP_TESTS=0
GREPS_ONLY=0
DEVICE_TYPE="com.apple.CoreSimulator.SimDeviceType.iPhone-Duo"
PREFERRED_RUNTIME="com.apple.CoreSimulator.SimRuntime.iOS-27-2-iPhone19-4"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --simulator) SIMULATOR="$2"; shift 2 ;;
    --simulator-id) SIMULATOR_ID="$2"; shift 2 ;;
    --derived-data) DERIVED_DATA="$2"; shift 2 ;;
    --skip-tests) SKIP_TESTS=1; shift ;;
    --greps-only) GREPS_ONLY=1; shift ;;
    -h|--help) sed -n '2,13p' "$0"; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

step() { printf '\n==> %s\n' "$*"; }

# ---------------------------------------------------------------------------
# 1. Layering greps (PLAN section 3 rules and workstream acceptance criteria)
# ---------------------------------------------------------------------------
FAILURES=0

# forbid PATTERN DESCRIPTION PATH...   (missing paths are skipped)
forbid() {
  local pattern="$1" description="$2"; shift 2
  local paths=()
  for p in "$@"; do [[ -e "$p" ]] && paths+=("$p"); done
  [[ ${#paths[@]} -eq 0 ]] && return 0
  local hits
  hits="$(grep -RnE --include='*.swift' "$pattern" "${paths[@]}" || true)"
  if [[ -n "$hits" ]]; then
    echo "FAIL: $description"
    echo "$hits" | sed 's/^/    /'
    FAILURES=$((FAILURES + 1))
  else
    echo "ok:   $description"
  fi
}

step "Layering checks"
forbid '^[[:space:]]*import[[:space:]]+(FoundationModels|SwiftUI|UIKit)\b' \
  "Engine/ and Contracts/ import only Foundation" Alibi/Engine Alibi/Contracts

# FoundationModels may appear only in AI/Live/ and the one shared UI file.
FM_HITS="$(grep -RlE --include='*.swift' '^[[:space:]]*import[[:space:]]+FoundationModels\b' Alibi 2>/dev/null \
  | grep -vE '^Alibi/AI/Live/' \
  | grep -vxF 'Alibi/UI/Shared/RequiresIntelligenceView.swift' || true)"
if [[ -n "$FM_HITS" ]]; then
  echo "FAIL: FoundationModels imported outside AI/Live/ and UI/Shared/RequiresIntelligenceView.swift"
  echo "$FM_HITS" | sed 's/^/    /'
  FAILURES=$((FAILURES + 1))
else
  echo "ok:   FoundationModels only in AI/Live/ and RequiresIntelligenceView"
fi

forbid '^[[:space:]]*import[[:space:]]+FoundationModels\b' \
  "AI/Scripted/ does not import FoundationModels" Alibi/AI/Scripted
forbid '^[[:space:]]*import[[:space:]]+FoundationModels\b' \
  "ClaimGuard and ContextLedger do not import FoundationModels" \
  Alibi/AI/Live/ClaimGuard.swift Alibi/AI/Live/ContextLedger.swift

GEN_HITS="$(grep -RnE --include='*.swift' '@Generable' Alibi 2>/dev/null | grep -vE '^Alibi/AI/Live/' || true)"
if [[ -n "$GEN_HITS" ]]; then
  echo "FAIL: @Generable types outside AI/Live/"
  echo "$GEN_HITS" | sed 's/^/    /'
  FAILURES=$((FAILURES + 1))
else
  echo "ok:   @Generable only in AI/Live/"
fi

forbid '\bLanguageModelSession\b' "UI/ never touches LanguageModelSession" Alibi/UI

# PLAN-3D 5.1: the scene layers.
forbid '^[[:space:]]*import[[:space:]]+FoundationModels\b' "Scene/ never imports FoundationModels" Alibi/Scene

RK_HITS="$(grep -RlE --include='*.swift' '^[[:space:]]*import[[:space:]]+RealityKit\b' Alibi 2>/dev/null \
  | grep -vE '^Alibi/Scene/Stage/' || true)"
if [[ -n "$RK_HITS" ]]; then
  echo "FAIL: RealityKit imported outside Scene/Stage/"
  echo "$RK_HITS" | sed 's/^/    /'
  FAILURES=$((FAILURES + 1))
else
  echo "ok:   RealityKit only in Scene/Stage/"
fi

PURE_HITS="$(grep -RnE --include='*.swift' '^[[:space:]]*import[[:space:]]+' Alibi/Scene/Model Alibi/Scene/Kit 2>/dev/null \
  | grep -vE ':[[:space:]]*import[[:space:]]+(Foundation|simd)[[:space:]]*$' || true)"
if [[ -n "$PURE_HITS" ]]; then
  echo "FAIL: Scene/Model/ and Scene/Kit/ import only Foundation and simd"
  echo "$PURE_HITS" | sed 's/^/    /'
  FAILURES=$((FAILURES + 1))
else
  echo "ok:   Scene/Model/ and Scene/Kit/ import only Foundation and simd"
fi

GS_HITS="$(grep -RnE --include='*.swift' '\bGameStore\b' Alibi/Scene 2>/dev/null \
  | grep -vE '^[^:]+:[0-9]+:[[:space:]]*//' || true)"
if [[ -n "$GS_HITS" ]]; then
  echo "FAIL: Scene/ references GameStore (it gets a plain SceneInput)"
  echo "$GS_HITS" | sed 's/^/    /'
  FAILURES=$((FAILURES + 1))
else
  echo "ok:   Scene/ does not reference GameStore"
fi

COLOR_HITS="$(grep -RnE --include='*.swift' \
  '(#colorLiteral|Color\((red|white|hue|displayP3Red|srgbRed|gray):[[:space:]]*[-0-9.]|0x[0-9A-Fa-f]{6}\b|"#?[0-9A-Fa-f]{6}")' \
  Alibi/Scene 2>/dev/null | grep -vE '^Alibi/Scene/Kit/Palette(\+[A-Za-z]+)?\.swift:' || true)"
if [[ -n "$COLOR_HITS" ]]; then
  echo "FAIL: colour literals under Scene/ outside Kit/Palette*.swift"
  echo "$COLOR_HITS" | sed 's/^/    /'
  FAILURES=$((FAILURES + 1))
else
  echo "ok:   colour literals under Scene/ only in Kit/Palette*.swift"
fi

forbid '\b(UIScreen|UIDevice|userInterfaceIdiom|UIInterfaceOrientation|UIDeviceOrientation|interfaceOrientation)\b' \
  "UI/ uses no device, screen or orientation APIs" Alibi/UI

# PLAN-GAME 6.2 row 9: the app makes no network connection (openURL to Settings is fine).
forbid '\b(URLSession|NSURLConnection|NWConnection|NWListener|NWBrowser|NWPathMonitor|WKWebView|SFSafariViewController|CFNetwork|CFStream|URLRequest)\b|^[[:space:]]*import[[:space:]]+(Network|WebKit|SafariServices|CFNetwork)\b' \
  "app code uses no networking APIs" Alibi

# PLAN-GAME 6.2 row 8: required-reason APIs must be declared in the privacy manifest.
MANIFEST="Alibi/Resources/PrivacyInfo.xcprivacy"
if [[ ! -f "$MANIFEST" ]]; then
  echo "FAIL: $MANIFEST is missing"
  FAILURES=$((FAILURES + 1))
else
  # require_reason CATEGORY PATTERN
  require_reason() {
    local category="$1" pattern="$2" hits
    hits="$(grep -RnE --include='*.swift' "$pattern" Alibi || true)"
    if [[ -n "$hits" ]] && ! grep -q "NSPrivacyAccessedAPICategory$category" "$MANIFEST"; then
      echo "FAIL: required-reason API ($category) used but not declared in $MANIFEST"
      echo "$hits" | sed 's/^/    /'
      FAILURES=$((FAILURES + 1))
    else
      if [[ -n "$hits" ]]; then echo "ok:   required-reason API $category: used and declared"
      else echo "ok:   required-reason API $category: not used"; fi
    fi
  }
  require_reason FileTimestamp '\b(modificationDate|creationDate|contentModificationDate|fileModificationDate|creationDateKey|contentModificationDateKey|attributesOfItem|getattrlist|fstat|lstat)\b|\bstat\('
  require_reason SystemBootTime '\b(systemUptime|mach_absolute_time|mach_continuous_time|CACurrentMediaTime)\b'
  require_reason DiskSpace '\b(volumeAvailableCapacity[A-Za-z]*|volumeTotalCapacity|systemFreeSize|systemSize|statfs|statvfs)\b'
  require_reason ActiveKeyboards '\bactiveInputModes\b'
  require_reason UserDefaults '\b(UserDefaults|NSUserDefaults|@AppStorage)\b'
  if ! plutil -extract NSPrivacyTracking raw "$MANIFEST" 2>/dev/null | grep -qx false; then
    echo "FAIL: $MANIFEST must set NSPrivacyTracking to false"
    FAILURES=$((FAILURES + 1))
  else
    echo "ok:   privacy manifest: no tracking"
  fi
fi

# Case content: lints, and the bundled JSON matches content/cases/ (PLAN-GAME 5.1).
step "Case content"
if python3 scripts/build_cases.py --check; then
  echo "ok:   case files lint clean and are up to date"
else
  echo "FAIL: case content (run scripts/build_cases.py)"
  FAILURES=$((FAILURES + 1))
fi

if [[ $FAILURES -gt 0 ]]; then
  printf "\n%s layering check(s) failed.\n" "$FAILURES" >&2
  exit 1
fi
[[ $GREPS_ONLY -eq 1 ]] && exit 0

# ---------------------------------------------------------------------------
# 2. Generate, build, test
# ---------------------------------------------------------------------------
command -v xcodegen >/dev/null || { echo "xcodegen not found (brew install xcodegen)" >&2; exit 1; }

pretty() { if command -v xcbeautify >/dev/null; then xcbeautify; else cat; fi; }

# The simulator this run created for itself, deleted on any exit.
PRIVATE_SIMULATOR=""
cleanup() {
  [[ -n "$PRIVATE_SIMULATOR" ]] || return 0
  xcrun simctl shutdown "$PRIVATE_SIMULATOR" >/dev/null 2>&1 || true
  xcrun simctl delete "$PRIVATE_SIMULATOR" >/dev/null 2>&1 || true
  echo "Deleted the private simulator $PRIVATE_SIMULATOR"
  PRIVATE_SIMULATOR=""
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM HUP

# The runtime for a private simulator: the preferred one when it is installed and has the device type,
# otherwise the newest installed runtime that has it. Prints nothing when there is none.
private_runtime() {
  xcrun simctl list runtimes -j | python3 -c '
import json, sys
preferred, device = sys.argv[1], sys.argv[2]
usable = [r for r in json.load(sys.stdin).get("runtimes", [])
          if r.get("isAvailable") and any(t.get("identifier") == device for t in r.get("supportedDeviceTypes", []))]
def version(r):
    return tuple(int(part) for part in r.get("version", "0").split(".") if part.isdigit())
ids = [r["identifier"] for r in usable]
if preferred in ids:
    print(preferred)
elif usable:
    print(max(usable, key=version)["identifier"])
' "$PREFERRED_RUNTIME" "$DEVICE_TYPE"
}

# UDIDs of the available simulators with exactly this name, one per line.
simulators_named() {
  xcrun simctl list devices -j | python3 -c '
import json, sys
name = sys.argv[1]
for devices in json.load(sys.stdin).get("devices", {}).values():
    for device in devices:
        if device.get("name") == name and device.get("isAvailable", True):
            print(device["udid"])
' "$1"
}

if [[ -z "$SIMULATOR_ID" && -n "$SIMULATOR" ]]; then
  MATCHES="$(simulators_named "$SIMULATOR")"
  COUNT="$(printf '%s' "$MATCHES" | grep -c . || true)"
  if [[ "$COUNT" -eq 0 ]]; then
    echo "No simulator is named \"$SIMULATOR\" (see: xcrun simctl list devices)" >&2; exit 2
  elif [[ "$COUNT" -gt 1 ]]; then
    echo "$COUNT simulators are named \"$SIMULATOR\"; pass one of them with --simulator-id:" >&2
    echo "$MATCHES" | sed 's/^/    /' >&2
    exit 2
  fi
  SIMULATOR_ID="$MATCHES"
fi

if [[ -z "$SIMULATOR_ID" ]]; then
  step "Private simulator"
  RUNTIME="$(private_runtime)"
  [[ -n "$RUNTIME" ]] || { echo "No installed simulator runtime has the iPhone Duo (install one in Xcode > Settings > Components)" >&2; exit 1; }
  PRIVATE_NAME="Alibi-check-$(date +%Y%m%d-%H%M%S)-$$"
  PRIVATE_SIMULATOR="$(xcrun simctl create "$PRIVATE_NAME" "$DEVICE_TYPE" "$RUNTIME")"
  SIMULATOR_ID="$PRIVATE_SIMULATOR"
  echo "Created $PRIVATE_NAME ($SIMULATOR_ID) on ${RUNTIME##*.}; it is deleted when this script exits"
fi
DESTINATION="platform=iOS Simulator,id=$SIMULATOR_ID"

step "xcodegen generate"
xcodegen generate --quiet

XCODEBUILD=(xcodebuild -project Alibi.xcodeproj -scheme Alibi -destination "$DESTINATION" -derivedDataPath "$DERIVED_DATA")

step "Build ($DESTINATION)"
"${XCODEBUILD[@]}" build-for-testing 2>&1 | pretty

if [[ $SKIP_TESTS -eq 0 ]]; then
  step "Test ($DESTINATION)"
  "${XCODEBUILD[@]}" test-without-building 2>&1 | pretty
fi

step "All checks passed"
