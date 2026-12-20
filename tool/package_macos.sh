#!/usr/bin/env bash
# Builds dist/handu-link-<version>-macos.dmg from a finished
# `flutter build macos --release`.
#
# Optional signing and notarisation (see docs/PACKAGING.md):
#   MACOS_SIGN_IDENTITY   "Developer ID Application: Name (TEAMID)"
#   MACOS_NOTARY_PROFILE  keychain profile made with `xcrun notarytool store-credentials`
set -euo pipefail
cd "$(dirname "$0")/.."

version=$(sed -n 's/^version: *\([^+ ]*\).*/\1/p' pubspec.yaml)
app=build/macos/Build/Products/Release/handu_link.app
[ -d "$app" ] || { echo "Run 'flutter build macos --release' first." >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf -- "${work:?}"' EXIT
cp -R "$app" "$work/handuLINK.app"
ln -s /Applications "$work/Applications"
# The licence and notices: inside the app (Contents/Resources) and next to it
# in the disk image. Adding files to the app breaks the signature its build
# gave it, so the app is always signed again below.
notices=(LICENSE NOTICE THIRD_PARTY_NOTICES.txt)
cp "${notices[@]}" "$work/handuLINK.app/Contents/Resources/"
cp "${notices[@]}" "$work/"

if [ -z "${MACOS_SIGN_IDENTITY:-}" ]; then
  # Unsigned release: an ad-hoc signature, as `flutter build macos` makes.
  codesign --force --sign - --entitlements macos/Runner/Release.entitlements "$work/handuLINK.app"
  codesign --verify --deep --strict "$work/handuLINK.app"
else
  # Inside out: nested frameworks first, then the app with its entitlements.
  find "$work/handuLINK.app/Contents/Frameworks" -depth \( -name '*.framework' -o -name '*.dylib' \) \
    -exec codesign --force --timestamp --options runtime --sign "$MACOS_SIGN_IDENTITY" {} \;
  codesign --force --timestamp --options runtime --entitlements macos/Runner/Release.entitlements \
    --sign "$MACOS_SIGN_IDENTITY" "$work/handuLINK.app"
  codesign --verify --deep --strict "$work/handuLINK.app"
fi

mkdir -p dist
dmg=dist/handu-link-$version-macos.dmg
hdiutil create -volname "handuLINK" -srcfolder "$work" -ov -format UDZO "$dmg"
if [ -n "${MACOS_SIGN_IDENTITY:-}" ] && [ -n "${MACOS_NOTARY_PROFILE:-}" ]; then
  xcrun notarytool submit "$dmg" --keychain-profile "$MACOS_NOTARY_PROFILE" --wait
  xcrun stapler staple "$dmg"
fi
echo "$dmg"
