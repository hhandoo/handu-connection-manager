#!/usr/bin/env bash
# Creates the key that signs the Android app and gives it to GitHub Actions.
# Run it once, before the first release. Running it again uploads the same key.
#
# Android only installs an update if it is signed with the same key as the
# installed app. Whoever has the key can publish updates, and without it
# nobody can, so keep a private backup of the folder below.
set -euo pipefail
cd "$(dirname "$0")/.."
export PATH="$HOME/.local/bin:$PATH"
umask 077

fail() { echo "Error: $*" >&2; exit 1; }

repo=hhandoo/handu-connection-manager
alias=handu-connection-manager
dir=${ANDROID_SIGNING_DIR:-$HOME/handu-android-signing}
keystore=$dir/release.p12
password_file=$dir/password.txt

command -v keytool >/dev/null || fail "keytool is missing; install a JDK (sudo apt install default-jdk)"
command -v gh >/dev/null || fail "the GitHub command line tool (gh) is missing"
gh auth status >/dev/null 2>&1 || fail "sign in to GitHub first: gh auth login"

if [ -f "$keystore" ]; then
  [ -f "$password_file" ] || fail "$keystore exists but $password_file is missing"
  echo "Using the existing key in $dir"
else
  mkdir -p "$dir"
  od -An -N24 -tx1 /dev/urandom | tr -d ' \n' > "$password_file"
  KEY_PASSWORD=$(cat "$password_file") keytool -genkeypair -storetype PKCS12 -keystore "$keystore" \
    -alias "$alias" -keyalg RSA -keysize 4096 -validity 18250 \
    -dname "CN=Harsh Handoo, O=Handu Connection Manager" -storepass:env KEY_PASSWORD
  echo "Created a new key in $dir"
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
echo "Done. Releases will now include a signed Android app."
echo "Back up this folder somewhere private: $dir"
