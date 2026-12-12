#!/usr/bin/env bash
# Copies a finished `flutter build apk --release` to
# dist/handu-connection-manager-<version>-android.apk and checks its signature.
#
#   REQUIRE_RELEASE_KEY=1  fail if the app has only the debug key
set -euo pipefail
cd "$(dirname "$0")/.."

version=$(sed -n 's/^version: *\([^+ ]*\).*/\1/p' pubspec.yaml)
apk=build/app/outputs/flutter-apk/app-release.apk
[ -f "$apk" ] || { echo "Run 'flutter build apk --release' first." >&2; exit 1; }

sdk=${ANDROID_HOME:-$HOME/Android/Sdk}
apksigner=$(find "$sdk/build-tools" -maxdepth 2 -name apksigner | sort -V | tail -n 1)
[ -n "$apksigner" ] || { echo "apksigner was not found in $sdk/build-tools" >&2; exit 1; }
certificate=$("$apksigner" verify --print-certs "$apk")
echo "$certificate"
if grep -q 'CN=Android Debug' <<< "$certificate"; then
  echo "This build has the debug key: good for testing, but it cannot update a released app." >&2
  [ -z "${REQUIRE_RELEASE_KEY:-}" ] || exit 1
fi

mkdir -p dist
cp "$apk" "dist/handu-connection-manager-$version-android.apk"
echo "dist/handu-connection-manager-$version-android.apk"
