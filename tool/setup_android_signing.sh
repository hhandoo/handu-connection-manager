#!/usr/bin/env bash
# Gives the key that signs the Android app to GitHub Actions. Run it once,
# before the first release, and again only on the computer that has the key
# (the folder below): it uploads that same key.
#
# Android only installs an update if it is signed with the same key as the
# installed app. Whoever has the key can publish updates, and without it
# nobody can, so keep a private backup of the folder below. The script refuses
# to create or upload any other key unless run with --new-key.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.local/bin:$PATH"
umask 077

fail() { echo "Error: $*" >&2; exit 1; }

repo=hhandoo/handu-link
alias=handu-connection-manager
dir=${ANDROID_SIGNING_DIR:-$HOME/handu-android-signing}
keystore=$dir/release.p12
password_file=$dir/password.txt
# The certificate of every released APK so far (apksigner's SHA-256 digest).
release_cert=${RELEASE_CERT_SHA256:-f39d4aed7ae6f8eb1bad7b1ad28c853db3fadb1fc153f0904080c498d853ffac}

new_key=false
case "${1:-}" in
  --new-key) new_key=true ;;
  '') ;;
  *) fail "usage: tool/setup_android_signing.sh [--new-key]" ;;
esac

command -v keytool >/dev/null || fail "keytool is missing; install a JDK (sudo apt install default-jdk)"
command -v gh >/dev/null || fail "the GitHub command line tool (gh) is missing"
gh auth status >/dev/null 2>&1 || fail "sign in to GitHub first: gh auth login"
# Nothing is created or uploaded unless GitHub can be asked what it has.
secrets=$(gh secret list --repo "$repo") || fail "could not list the secrets of $repo"

if $new_key; then
  echo "A new key stops every installed copy of the Android app from updating:"
  echo "people would have to uninstall it, and lose its data, to get a new version."
  read -rp "Type 'new key' to continue: " answer
  [ "$answer" = "new key" ] || fail "nothing was changed"
fi

if [ -f "$keystore" ]; then
  [ -f "$password_file" ] || fail "$keystore exists but $password_file is missing"
  echo "Using the existing key in $dir"
else
  if grep -q '^ANDROID_KEYSTORE_BASE64' <<< "$secrets" && ! $new_key; then
    fail "GitHub already has a signing key, but $keystore is missing. Restore your backup of $dir (or set ANDROID_SIGNING_DIR to it)."
  fi
  mkdir -p "$dir"
  od -An -N24 -tx1 /dev/urandom | tr -d ' \n' > "$password_file"
  KEY_PASSWORD=$(cat "$password_file") keytool -genkeypair -storetype PKCS12 -keystore "$keystore" \
    -alias "$alias" -keyalg RSA -keysize 4096 -validity 18250 \
    -dname "CN=Harsh Handoo, O=handuLINK" -storepass:env KEY_PASSWORD
  echo "Created a new key in $dir"
fi

certificate=$(keytool -list -v -storetype PKCS12 -keystore "$keystore" -alias "$alias" -storepass:file "$password_file" |
  sed -n 's/^[[:space:]]*SHA256:[[:space:]]*//p' | tr -d ':' | tr 'A-F' 'a-f')
[ -n "$certificate" ] || fail "could not read the certificate of $keystore"
if [ "$certificate" != "$release_cert" ] && ! $new_key; then
  fail "the key in $dir (certificate $certificate) is not the one released apps are signed with ($release_cert). Installed copies would refuse updates signed with it. Restore the right folder."
fi

# For release builds on this computer. The file is ignored by git.
cat > android/key.properties <<PROPERTIES
storeFile=$keystore
storePassword=$(cat "$password_file")
keyAlias=$alias
keyPassword=$(cat "$password_file")
PROPERTIES

base64 < "$keystore" | gh secret set ANDROID_KEYSTORE_BASE64 --repo "$repo"
gh secret set ANDROID_KEYSTORE_PASSWORD --repo "$repo" < "$password_file"

echo
echo "Done. Releases will now include an Android app signed with certificate $certificate."
if $new_key; then echo "Update release_cert in tool/setup_android_signing.sh and tool/package_android.sh to it."; fi
echo "Back up this folder somewhere private: $dir"
