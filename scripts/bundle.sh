#!/usr/bin/env bash
# Builds dist/Gamut.app, dist/Gamut-<version>.zip and dist/Gamut-<version>.dmg.
#
#   scripts/bundle.sh 0.1.0
#
# Signed with SIGN_IDENTITY, else the "Gamut Release" certificate if the keychain has it, else ad hoc.
# A stable identity keeps macOS permissions (microphone, Accessibility) across rebuilds; ad hoc loses them.
set -euo pipefail
cd "$(dirname "$0")/.."

version=${1:?usage: scripts/bundle.sh <version>}
build=$(git rev-list --count HEAD)
identity=${SIGN_IDENTITY:-}
if [ -z "$identity" ]; then
    security find-identity -v -p codesigning | grep -q "Gamut Release" && identity="Gamut Release" || identity=-
fi

swift build -c release --arch arm64 --arch x86_64
binary=$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)/Gamut

app=dist/Gamut.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/Gamut"
cp Resources/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
sed -e "s/__VERSION__/$version/" -e "s/__BUILD__/$build/" Resources/Info.plist \
    > "$app/Contents/Info.plist"

codesign --force --options runtime --timestamp=none \
    --entitlements Resources/Gamut.entitlements --sign "$identity" "$app"
codesign --verify --strict "$app"

zip="dist/Gamut-$version.zip"
rm -f "$zip"
ditto -c -k --keepParent "$app" "$zip"

# Drag-to-install disk image: the app next to a shortcut to /Applications.
dmg="dist/Gamut-$version.dmg"
staging=$(mktemp -d)
trap 'rm -rf "$staging"' EXIT
cp -R "$app" "$staging/"
ln -s /Applications "$staging/Applications"
rm -f "$dmg"
hdiutil create -volname Gamut -srcfolder "$staging" -fs HFS+ -format UDZO -ov "$dmg" >/dev/null

echo "$app"
echo "$zip"
echo "$dmg"
