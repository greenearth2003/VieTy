#!/bin/bash
# Packs the bundle built by build-app.sh, with its install scripts, into dist/VieTy-<version>-macos-<cpu>.zip.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
source scripts/viety-common.sh
[[ -d "$STAGED" ]] || fail "run scripts/build-app.sh first"
version="$(plutil -extract CFBundleShortVersionString raw "$STAGED/Contents/Info.plist")"
[[ "$version" == "$(cat VERSION)" ]] || fail "the build is $version but VERSION says $(cat VERSION)"

name="VieTy-$version"
zip="$name-macos-$(lipo -archs "$STAGED/Contents/MacOS/VieTy" | tr ' ' '-').zip"
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
mkdir -p "$work/$name/dist" "$work/$name/scripts"
ditto "$STAGED" "$work/$name/dist/$(basename "$STAGED")"
cp scripts/install.sh scripts/uninstall.sh scripts/viety-common.sh "$work/$name/scripts/"
cp README.md "$work/$name/"
ditto -c -k --norsrc --keepParent "$work/$name" "dist/$zip"
(cd dist && shasum -a 256 "$zip" > "$zip.sha256")
echo "packed dist/$zip"
