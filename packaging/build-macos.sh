#!/usr/bin/env bash
# Produce a single signed, notarized binary for Intel and Apple silicon.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${MX_SIGN_ID:?Set MX_SIGN_ID to your Developer ID Application identity}"
: "${ASC_PROFILE:?Choose an asc profile for notarization}"
mkdir -p build/dist
tmp=$(mktemp -d "$PWD/build/macos.XXXXXX")
trap 'rm -r "$tmp"' EXIT
for arch in arm64 x86_64; do
  swiftc -O -swift-version 5 -target "$arch-apple-macos14.0" \
    src/*.swift support/OrderedJSON.swift -o "$tmp/$arch"
done
lipo -create "$tmp/arm64" "$tmp/x86_64" -output "$tmp/mx"
case $(lipo -archs "$tmp/mx") in
  "arm64 x86_64"|"x86_64 arm64") ;;
  *) echo "Missing macOS architecture" >&2; exit 1 ;;
esac
codesign --force --timestamp --options runtime --identifier io.github.robinsadeghpour.mx \
  --sign "$MX_SIGN_ID" "$tmp/mx"
codesign --verify --strict "$tmp/mx"
"$tmp/mx" --version
if LC_ALL=C strings -a "$tmp/mx" | grep -E '^/(Users/|private/var/folders/)' > /dev/null; then
  echo 'Found a local build path in the executable.' >&2
  exit 1
fi
ditto -c -k --keepParent "$tmp/mx" "$tmp/mx.zip"
asc --profile "$ASC_PROFILE" notarization submit --file "$tmp/mx.zip" --wait --timeout 1h --output table
codesign --verify --strict --check-notarization --verbose "$tmp/mx"
gzip -n -9 -c "$tmp/mx" > build/dist/mx-macos-universal.gz
