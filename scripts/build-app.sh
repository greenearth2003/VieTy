#!/bin/bash
# Builds and signs the VieTy bundle in dist/. Installs nothing and starts nothing.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
source scripts/viety-common.sh
scripts/check-sources.sh

scripts/swiftw build -c release --product VieTy
scripts/swiftw build -c release --product VieTySettings
BIN="$ROOT/.build/app/release"; [[ -z "${SWIFTW_SCRATCH:-}" ]] || BIN="$SWIFTW_SCRATCH/release"

SETTINGS="$STAGED/Contents/Helpers/VieTySettings.app"
rm -rf "$STAGED"
mkdir -p "$STAGED/Contents/"{MacOS,Resources} "$SETTINGS/Contents/"{MacOS,Resources}
cp "$BIN/VieTy" "$STAGED/Contents/MacOS/"
cp Resources/Info.plist "$STAGED/Contents/Info.plist"
cp Resources/VieTyMenuVT.pdf Resources/VieTy.icns Resources/ESDB-notice.txt "$STAGED/Contents/Resources/"
cp "$BIN/VieTySettings" "$SETTINGS/Contents/MacOS/"
cp Resources/VieTySettings-Info.plist "$SETTINGS/Contents/Info.plist"
cp Resources/VieTy.icns "$SETTINGS/Contents/Resources/"

VERSION="$(cat VERSION)"
BUILD="$(date +%y%m%d.%H%M)"   # grows with every build, so that two copies can be told apart
for plist in "$STAGED/Contents/Info.plist" "$SETTINGS/Contents/Info.plist"; do
  plutil -replace CFBundleShortVersionString -string "$VERSION" "$plist"
  plutil -replace CFBundleVersion -string "$BUILD" "$plist"
  plutil -lint -s "$plist"
done

# The inner bundle first, because the outer signature covers it.
codesign -f -s - -o runtime "$SETTINGS"
codesign -f -s - -o runtime "$STAGED"
codesign --verify --deep --strict "$STAGED"
for bundle in "$SETTINGS" "$STAGED"; do
  [[ -z "$(codesign -d --entitlements - --xml "$bundle" 2>/dev/null)" ]] || fail "$bundle has entitlements"
done
echo "built $STAGED, version $VERSION ($BUILD)"
