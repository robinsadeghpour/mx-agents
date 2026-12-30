#!/usr/bin/env bash
# Package the same signed executable for browser downloads and offline verification.
set -euo pipefail
cd "$(dirname "$0")/.."
: "${MX_SIGN_ID:?Set MX_SIGN_ID to your Developer ID Application identity}"
: "${ASC_PROFILE:?Choose an asc profile for notarization}"
tmp=$(mktemp -d "$PWD/build/dmg.XXXXXX")
trap 'rm -r "$tmp"' EXIT
mkdir "$tmp/contents"
gzip -dc build/dist/mx-macos-universal.gz > "$tmp/contents/mx"
chmod 755 "$tmp/contents/mx"
codesign --verify --strict "$tmp/contents/mx"
cp LICENSE "$tmp/contents/"
hdiutil create -quiet -volname mx -srcfolder "$tmp/contents" -format UDZO "$tmp/mx.dmg"
codesign --timestamp --sign "$MX_SIGN_ID" "$tmp/mx.dmg"
asc --profile "$ASC_PROFILE" notarization submit --file "$tmp/mx.dmg" --wait --timeout 1h --output table
xcrun stapler staple "$tmp/mx.dmg"
xcrun stapler validate "$tmp/mx.dmg"
spctl --assess --type open --context context:primary-signature --verbose "$tmp/mx.dmg"
mv "$tmp/mx.dmg" build/dist/mx-macos-universal.dmg
