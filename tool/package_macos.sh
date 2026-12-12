#!/usr/bin/env bash
# Builds dist/handu-connection-manager-<version>-macos.dmg from a finished
# `flutter build macos --release`.
#
# Optional signing and notarisation (see docs/PACKAGING.md):
#   MACOS_SIGN_IDENTITY   "Developer ID Application: Name (TEAMID)"
#   MACOS_NOTARY_PROFILE  keychain profile made with `xcrun notarytool store-credentials`
set -euo pipefail
cd "$(dirname "$0")/.."

version=$(sed -n 's/^version: *\([^+ ]*\).*/\1/p' pubspec.yaml)
app=build/macos/Build/Products/Release/handu_connection_manager.app
[ -d "$app" ] || { echo "Run 'flutter build macos --release' first." >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf -- "${work:?}"' EXIT
cp -R "$app" "$work/Handu Connection Manager.app"
ln -s /Applications "$work/Applications"

if [ -n "${MACOS_SIGN_IDENTITY:-}" ]; then
  # Inside out: nested frameworks first, then the app with its entitlements.
  find "$work/Handu Connection Manager.app/Contents/Frameworks" -depth \( -name '*.framework' -o -name '*.dylib' \) \
    -exec codesign --force --timestamp --options runtime --sign "$MACOS_SIGN_IDENTITY" {} \;
  codesign --force --timestamp --options runtime --entitlements macos/Runner/Release.entitlements \
    --sign "$MACOS_SIGN_IDENTITY" "$work/Handu Connection Manager.app"
  codesign --verify --deep --strict "$work/Handu Connection Manager.app"
fi

mkdir -p dist
dmg=dist/handu-connection-manager-$version-macos.dmg
hdiutil create -volname "Handu Connection Manager" -srcfolder "$work" -ov -format UDZO "$dmg"
if [ -n "${MACOS_SIGN_IDENTITY:-}" ] && [ -n "${MACOS_NOTARY_PROFILE:-}" ]; then
  xcrun notarytool submit "$dmg" --keychain-profile "$MACOS_NOTARY_PROFILE" --wait
  xcrun stapler staple "$dmg"
fi
echo "$dmg"
