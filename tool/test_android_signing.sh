#!/usr/bin/env bash
# Checks that tool/setup_android_signing.sh never gives GitHub a signing key
# other than the released one, and that tool/package_android.sh never passes
# a release APK signed with another key. Runs both scripts in a scratch copy,
# with stand-ins for gh and apksigner; needs keytool (any JDK).
#
#   tool/test_android_signing.sh [directory with the two scripts]
set -euo pipefail
scripts=$(cd "${1:-$(dirname "$0")}" && pwd)
t=$(mktemp -d)
trap 'rm -rf -- "${t:?}"' EXIT
failures=0
expect() { # description, expected exit code, actual exit code, checks...
  local ok=true check
  [ "$2" = "$3" ] || ok=false
  for check in "${@:4}"; do "$check" || ok=false; done
  if $ok; then echo "ok   $1"; else echo "FAIL $1 (exit $3)"; sed 's/^/     | /' "$t/out"; failures=$((failures + 1)); fi
}
nothing_uploaded() { [ ! -e "$t/uploaded" ]; }
no_key_created() { [ ! -e "$t/keys/release.p12" ]; }
both_uploaded() { [ "$(sort "$t/uploaded" | tr '\n' ' ')" = 'ANDROID_KEYSTORE_BASE64 ANDROID_KEYSTORE_PASSWORD ' ]; }
packaged() { [ -e "$t/repo/dist/handu-link-1.2.3-android.apk" ]; }
not_packaged() { ! packaged; }

# gh: `secret list` prints $GH_SECRETS (or fails with GH_LIST_FAILS=1);
# `secret set` records the secret's name in $t/uploaded.
mkdir -p "$t/bin" "$t/home"
cat > "$t/bin/gh" <<'GH'
#!/usr/bin/env bash
case "$1 $2" in
  'auth status') ;;
  'secret list') [ -z "${GH_LIST_FAILS:-}" ] || exit 1; printf '%b' "${GH_SECRETS:-}" ;;
  'secret set') cat > /dev/null; echo "$3" >> "$UPLOADED" ;;
  *) exit 2 ;;
esac
GH
chmod +x "$t/bin/gh"
export PATH="$t/bin:$PATH" HOME="$t/home" UPLOADED="$t/uploaded"

fresh() { # an empty signing folder and a scratch checkout with the scripts
  rm -rf "$t/repo" "$t/keys" "$t/uploaded"
  mkdir -p "$t/repo/tool" "$t/repo/android" "$t/keys"
  cp "$scripts/setup_android_signing.sh" "$scripts/package_android.sh" "$t/repo/tool/"
}
make_key() { # a key that is not the released one
  od -An -N24 -tx1 /dev/urandom | tr -d ' \n' > "$t/keys/password.txt"
  keytool -genkeypair -storetype PKCS12 -keystore "$t/keys/release.p12" -alias handu-connection-manager \
    -keyalg RSA -keysize 2048 -validity 1 -dname 'CN=Test' -storepass:file "$t/keys/password.txt" 2> /dev/null
}
fingerprint() { # the certificate's SHA-256, as apksigner prints it
  keytool -exportcert -keystore "$t/keys/release.p12" -alias handu-connection-manager \
    -storepass:file "$t/keys/password.txt" 2> /dev/null | sha256sum | cut -d' ' -f1
}
setup() { ANDROID_SIGNING_DIR="$t/keys" "$t/repo/tool/setup_android_signing.sh" "$@" > "$t/out" 2>&1; }
secret='ANDROID_KEYSTORE_BASE64\t2026-12-20T00:00:00Z\nANDROID_KEYSTORE_PASSWORD\t2026-12-20T00:00:00Z\n'

fresh
rc=0; GH_SECRETS=$secret setup < /dev/null || rc=$?
expect 'a lost key folder is not replaced by a new key while GitHub has one' 1 $rc nothing_uploaded no_key_created

fresh
rc=0; GH_LIST_FAILS=1 setup < /dev/null || rc=$?
expect 'nothing is created or uploaded when GitHub cannot be asked' 1 $rc nothing_uploaded no_key_created

fresh; make_key
rc=0; GH_SECRETS=$secret setup < /dev/null || rc=$?
expect 'a key other than the released one is not uploaded' 1 $rc nothing_uploaded

fresh; make_key
rc=0; echo no | GH_SECRETS=$secret setup --new-key || rc=$?
expect '--new-key changes nothing unless confirmed' 1 $rc nothing_uploaded

fresh; make_key
rc=0; GH_SECRETS=$secret RELEASE_CERT_SHA256=$(fingerprint) setup < /dev/null || rc=$?
expect 'the released key is uploaded' 0 $rc both_uploaded

# package_android.sh, with an apksigner that reports $CERT.
fresh
mkdir -p "$t/repo/build/app/outputs/flutter-apk" "$t/sdk/build-tools/36.0.0"
echo 'version: 1.2.3+4' > "$t/repo/pubspec.yaml"
echo apk > "$t/repo/build/app/outputs/flutter-apk/app-release.apk"
cat > "$t/sdk/build-tools/36.0.0/apksigner" <<'APKSIGNER'
#!/bin/sh
echo "Signer #1 certificate DN: CN=Test"
echo "Signer #1 certificate SHA-256 digest: $CERT"
APKSIGNER
chmod +x "$t/sdk/build-tools/36.0.0/apksigner"
package() { ANDROID_HOME="$t/sdk" REQUIRE_RELEASE_KEY=1 "$t/repo/tool/package_android.sh" > "$t/out" 2>&1; }

rc=0; CERT=0000000000000000000000000000000000000000000000000000000000000000 package || rc=$?
expect 'a release APK signed with another key is refused' 1 $rc not_packaged

rc=0; CERT=f39d4aed7ae6f8eb1bad7b1ad28c853db3fadb1fc153f0904080c498d853ffac package || rc=$?
expect 'a release APK signed with the release key is packaged' 0 $rc packaged

[ "$failures" = 0 ] || { echo "$failures check(s) failed" >&2; exit 1; }
echo "All checks passed."
