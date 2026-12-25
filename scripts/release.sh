#!/usr/bin/env bash
# Alibi release: version, archive (Release) and export an App Store Connect .ipa.
#
# Usage: scripts/release.sh [--version X.Y.Z] [--dry-run] [--skip-check] [--allow-dirty] [--no-tag]
#
#   --version X.Y.Z  Marketing version (default: MARKETING_VERSION in Config/Shared.xcconfig).
#   --dry-run        Unsigned archive (CODE_SIGNING_ALLOWED=NO), no export, no tag. Works without a team,
#                    so it proves the Release configuration compiles. Allows a dirty tree.
#   --skip-check     Do not run scripts/check.sh first. The check creates a private iPhone Duo simulator and
#                    deletes it afterwards; set ALIBI_SIMULATOR_ID (or ALIBI_SIMULATOR) to use one of yours.
#   --allow-dirty    Archive with uncommitted changes (never for a real upload).
#   --no-tag         Do not create the git tag v<version>-b<build> after a successful export.
#
# The build number is `git rev-list --count HEAD`, so it only ever rises. A real run needs
# DEVELOPMENT_TEAM in Config/Local.xcconfig (a paid Apple Developer Program team; see docs/RELEASE.md).
# Output: build/release/Alibi.xcarchive and build/release/export/Alibi.ipa.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT"

VERSION=""
DRY_RUN=0
SKIP_CHECK=0
ALLOW_DIRTY=0
TAG=1

while [[ $# -gt 0 ]]; do
  case "$1" in
    --version) VERSION="$2"; shift 2 ;;
    --dry-run) DRY_RUN=1; shift ;;
    --skip-check) SKIP_CHECK=1; shift ;;
    --allow-dirty) ALLOW_DIRTY=1; shift ;;
    --no-tag) TAG=0; shift ;;
    -h|--help) sed -n '2,16p' "$0"; exit 0 ;;
    *) echo "Unknown option: $1" >&2; exit 2 ;;
  esac
done

step() { printf '\n==> %s\n' "$*"; }
die() { echo "error: $*" >&2; exit 1; }
pretty() { if command -v xcbeautify >/dev/null; then xcbeautify; else cat; fi; }

# xcconfig_value FILE KEY: the last plain assignment of KEY in FILE (comments and includes ignored).
xcconfig_value() {
  [[ -f "$1" ]] || return 0
  sed -nE "s/^[[:space:]]*$2[[:space:]]*=[[:space:]]*([^/]*).*/\\1/p" "$1" | tail -1 | sed -E 's/[[:space:]]+$//'
}

# ---------------------------------------------------------------------------
# Version and build number
# ---------------------------------------------------------------------------
[[ -z "$VERSION" ]] && VERSION="$(xcconfig_value Config/Shared.xcconfig MARKETING_VERSION)"
[[ "$VERSION" =~ ^[0-9]+\.[0-9]+(\.[0-9]+)?$ ]] || die "marketing version '$VERSION' is not X.Y or X.Y.Z"
BUILD="$(git rev-list --count HEAD)"
TAG_NAME="v${VERSION}-b${BUILD}"

step "Alibi $VERSION ($BUILD)$([[ $DRY_RUN -eq 1 ]] && echo ', dry run: unsigned, no export')"

if [[ $DRY_RUN -eq 0 && $ALLOW_DIRTY -eq 0 && -n "$(git status --porcelain)" ]]; then
  die "the working tree has uncommitted changes (commit them, or pass --allow-dirty for a local test)"
fi

# The build number must rise above every build already tagged for upload.
LAST_BUILD="$(git tag --list 'v*-b*' | sed -nE 's/.*-b([0-9]+)$/\1/p' | sort -n | tail -1)"
if [[ $DRY_RUN -eq 0 && -n "$LAST_BUILD" && "$BUILD" -le "$LAST_BUILD" ]]; then
  die "build $BUILD is not above the last tagged build $LAST_BUILD (make a commit first)"
fi

TEAM="$(xcconfig_value Config/Local.xcconfig DEVELOPMENT_TEAM)"
if [[ $DRY_RUN -eq 0 && -z "$TEAM" ]]; then
  die "no DEVELOPMENT_TEAM in Config/Local.xcconfig (copy Config/Local.xcconfig.example; see docs/RELEASE.md)"
fi

# ---------------------------------------------------------------------------
# Checks, project
# ---------------------------------------------------------------------------
command -v xcodegen >/dev/null || die "xcodegen not found (brew install xcodegen)"

if [[ $SKIP_CHECK -eq 0 ]]; then
  step "scripts/check.sh"
  scripts/check.sh
else
  step "xcodegen generate"
  xcodegen generate --quiet
fi

# ---------------------------------------------------------------------------
# Archive
# ---------------------------------------------------------------------------
OUT="build/release"
ARCHIVE="$OUT/Alibi.xcarchive"
rm -rf "$ARCHIVE" "$OUT/export"
mkdir -p "$OUT"

ARCHIVE_ARGS=(
  -project Alibi.xcodeproj -scheme Alibi -configuration Release
  -destination "generic/platform=iOS"
  -derivedDataPath "$OUT/DerivedData"
  -archivePath "$ARCHIVE"
  MARKETING_VERSION="$VERSION"
  CURRENT_PROJECT_VERSION="$BUILD"
)
if [[ $DRY_RUN -eq 1 ]]; then
  ARCHIVE_ARGS+=(CODE_SIGNING_ALLOWED=NO CODE_SIGNING_REQUIRED=NO CODE_SIGN_IDENTITY="")
else
  ARCHIVE_ARGS+=(-allowProvisioningUpdates)
fi

step "xcodebuild archive (Release)"
set -o pipefail
xcodebuild archive "${ARCHIVE_ARGS[@]}" 2>&1 | pretty

APP="$ARCHIVE/Products/Applications/Alibi.app"
[[ -d "$APP" ]] || die "the archive has no Alibi.app"

# ---------------------------------------------------------------------------
# Verify what went into the archive
# ---------------------------------------------------------------------------
step "Verify the archive"
PLIST="$APP/Info.plist"
check_plist() {
  local key="$1" want="$2" got
  got="$(plutil -extract "$key" raw "$PLIST" 2>/dev/null || echo '<missing>')"
  [[ "$got" == "$want" ]] || die "Info.plist $key is '$got', expected '$want'"
  echo "ok:   $key = $got"
}
check_plist CFBundleShortVersionString "$VERSION"
check_plist CFBundleVersion "$BUILD"
check_plist ITSAppUsesNonExemptEncryption false
check_plist LSApplicationCategoryType public.app-category.puzzle-games
[[ -f "$APP/PrivacyInfo.xcprivacy" ]] || die "PrivacyInfo.xcprivacy is not in the app bundle"
echo "ok:   PrivacyInfo.xcprivacy bundled"
[[ -f "$APP/Assets.car" ]] || die "Assets.car (app icon) is not in the app bundle"
echo "ok:   asset catalog compiled"
# Debug-only launch arguments must not survive into Release: their implementation is compiled out.
for symbol in ShellAutoplay; do
  if nm "$APP/Alibi" 2>/dev/null | grep -q "$symbol"; then die "debug-only $symbol is linked into Release"; fi
done
echo "ok:   debug-only autoplay is not in the Release binary"
# The debug defaults keys (read through UserDefaults from -Alibi* launch arguments) are compiled out.
LEAKS="$(strings -a "$APP/Alibi" | grep -E '^-?Alibi(Scene|SceneFreeze|StageStub|ForceLayout|TapMode|StageIBL|StageIBLExponent|Autoplay|Orientation)$' || true)"
[[ -z "$LEAKS" ]] || die "debug launch arguments are still read in Release: $LEAKS"
echo "ok:   no debug launch-argument keys in the Release binary"

if [[ $DRY_RUN -eq 1 ]]; then
  step "Dry run complete: $ARCHIVE (unsigned, Alibi $VERSION build $BUILD)"
  exit 0
fi

# ---------------------------------------------------------------------------
# Export
# ---------------------------------------------------------------------------
step "Export for App Store Connect"
EXPORT_PLIST="$OUT/ExportOptions.plist"
cp Config/ExportOptions.plist "$EXPORT_PLIST"
/usr/libexec/PlistBuddy -c "Add :teamID string $TEAM" "$EXPORT_PLIST"
xcodebuild -exportArchive -archivePath "$ARCHIVE" -exportPath "$OUT/export" \
  -exportOptionsPlist "$EXPORT_PLIST" -allowProvisioningUpdates 2>&1 | pretty

IPA="$(ls "$OUT"/export/*.ipa 2>/dev/null | head -1)"
[[ -n "$IPA" ]] || die "export produced no .ipa"

if [[ $TAG -eq 1 ]]; then
  git tag "$TAG_NAME"
  echo "Tagged $TAG_NAME (push it with: git push origin $TAG_NAME)"
fi

step "Ready to upload: $IPA"
cat <<EOF
Upload with one of:
  - Xcode > Window > Organizer > Archives: open $ARCHIVE, then Distribute App > App Store Connect.
  - Transporter.app: drag in $IPA.
EOF
