#!/bin/bash
# Packs the bundle built by build-app.sh, with its install scripts, into dist/VieTy-arm64.zip.
# The names carry no version, so that install.sh can use GitHub's link to the latest release.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; cd "$ROOT"
source scripts/viety-common.sh
[[ -d "$STAGED" ]] || fail "run scripts/build-app.sh first"
version="$(plutil -extract CFBundleShortVersionString raw "$STAGED/Contents/Info.plist")"
[[ "$version" == "$(cat VERSION)" ]] || fail "the build is $version but VERSION says $(cat VERSION)"

[[ "$(lipo -archs "$STAGED/Contents/MacOS/VieTy")" == arm64 ]] || fail "the build is not for Apple silicon"
name=VieTy
zip=VieTy-arm64.zip
work="$(mktemp -d)"; trap 'rm -rf "$work"' EXIT
mkdir -p "$work/$name/dist" "$work/$name/scripts"
ditto "$STAGED" "$work/$name/dist/$(basename "$STAGED")"
cp scripts/install.sh scripts/uninstall.sh scripts/viety-common.sh "$work/$name/scripts/"
ditto -c -k --norsrc --keepParent "$work/$name" "dist/$zip"
(cd dist && shasum -a 256 "$zip" > SHA256SUMS)
echo "packed dist/$zip, version $version"
