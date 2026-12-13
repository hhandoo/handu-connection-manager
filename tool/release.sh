#!/usr/bin/env bash
# Releases a new version: tool/release.sh 1.2.0
#
# Starts a new minor or major version. (Every push to main already releases
# the next patch version on its own; you only need this to jump ahead.)
#
# Checks the code, sets the version in pubspec.yaml, commits it and pushes
# main. The push starts .github/workflows/release.yml, which builds every
# platform, tags the commit and publishes the GitHub release.
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "Error: $*" >&2; exit 1; }

version=${1:-}
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.]+)?$ ]] || fail "usage: tool/release.sh 1.2.0"
tag=v$version

[ "$(git branch --show-current)" = main ] || fail "switch to the main branch first"
[ -z "$(git status --porcelain)" ] || fail "commit or stash your changes first"
git fetch --quiet --tags origin main
[ -z "$(git rev-list HEAD..origin/main)" ] || fail "main is behind GitHub; run git pull first"
! git rev-parse -q --verify "refs/tags/$tag" >/dev/null || fail "$tag already exists"
if command -v gh >/dev/null && secrets=$(gh secret list --repo hhandoo/handu-connection-manager 2>/dev/null); then
  grep -q ANDROID_KEYSTORE_BASE64 <<< "$secrets" || fail "run tool/setup_android_signing.sh once first, to create the Android signing key"
fi

flutter analyze
flutter test

read -rp "Publish $tag to everyone on GitHub? [y/N] " answer
[[ $answer =~ ^[Yy]$ ]] || { echo "Nothing was changed."; exit 0; }

current=$(sed -n 's/^version: *//p' pubspec.yaml)
build=${current##*+}
[ "${current%%+*}" != "$version" ] || fail "pubspec.yaml already says $version; push to main to release it"
sed -i.bak "s/^version: .*/version: $version+$((build + 1))/" pubspec.yaml && rm pubspec.yaml.bak
git commit --quiet -m "Release $version" pubspec.yaml
git push origin main
echo "Building. Follow it at https://github.com/hhandoo/handu-connection-manager/actions"
