#!/usr/bin/env bash
# Copies a finished `flutter build apk --release` to
# dist/handu-link-<version>-android.apk and checks its signature.
#
#   REQUIRE_RELEASE_KEY=1  fail unless the app is signed with the release key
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
# The certificate of every released APK so far: Android refuses an update
# signed with any other, so a release must not ship one.
release_cert=${RELEASE_CERT_SHA256:-f39d4aed7ae6f8eb1bad7b1ad28c853db3fadb1fc153f0904080c498d853ffac}
if [ -n "${REQUIRE_RELEASE_KEY:-}" ] && ! grep -q "certificate SHA-256 digest: $release_cert$" <<< "$certificate"; then
  echo "This build is not signed with the release key ($release_cert): installed copies would refuse it." >&2
  exit 1
fi

mkdir -p dist
cp "$apk" "dist/handu-link-$version-android.apk"
echo "dist/handu-link-$version-android.apk"
