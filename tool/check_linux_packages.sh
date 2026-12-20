#!/usr/bin/env bash
# Installs the Linux packages from dist/ on clean distributions, each in its
# own Docker container, and checks that each installs with its declared
# dependencies alone, finds every library the app loads, starts, and
# uninstalls cleanly. Run from the repository root after tool/package_linux.sh:
#
#   tool/check_linux_packages.sh [IMAGE...]
#
# With no IMAGE it checks every image below. Debian and Ubuntu get the .deb,
# Fedora the .rpm, and every image also starts the .tar.gz and the .AppImage.
# CHECK_DOCKER_ARGS adds arguments to `docker run`, such as a proxy.
set -euo pipefail
images=(ubuntu:22.04 ubuntu:24.04 debian:12 debian:13 fedora:42 fedora:latest)
app_id=io.github.hhandoo.handu_connection_manager

if [ "${1:-}" != --inside ]; then
  cd "$(dirname "$0")/.."
  [ $# -gt 0 ] || set -- "${images[@]}"
  compgen -G 'dist/handu-link-*-linux-*.deb' > /dev/null || { echo "No packages in dist/: run tool/package_linux.sh first." >&2; exit 1; }
  read -ra extra <<< "${CHECK_DOCKER_ARGS:-}"
  failed=()
  for image in "$@"; do
    echo "=== $image"
    if docker run --rm "${extra[@]}" -v "$PWD/dist:/dist:ro" -v "$PWD/tool/check_linux_packages.sh:/check.sh:ro" \
      "$image" bash /check.sh --inside; then
      echo "=== $image: passed"
    else
      echo "=== $image: FAILED"
      failed+=("$image")
    fi
  done
  [ ${#failed[@]} = 0 ] || { echo "Failed on: ${failed[*]}" >&2; exit 1; }
  echo "Passed on: $*"
  exit 0
fi

# From here on: inside the container, as root.
ok() { echo "ok   $*"; }
fail() { echo "FAIL $*" >&2; exit 1; }
# shellcheck source=/dev/null
. /etc/os-release
echo "$PRETTY_NAME, $(ldd --version | head -n 1)"

if command -v apt-get > /dev/null; then
  format=deb
  export DEBIAN_FRONTEND=noninteractive
  # Only what the package declares: recommended packages would hide a missing dependency.
  add() { apt-get install -y -q --no-install-recommends "$@" > /tmp/add.log 2>&1 || { tail -n 25 /tmp/add.log; return 1; }; }
  remove() { apt-get remove -y -q handu-link > /tmp/remove.log 2>&1 || { tail -n 25 /tmp/remove.log; return 1; }; }
  apt-get update -q > /tmp/update.log 2>&1 || { tail -n 25 /tmp/update.log; fail "apt-get update"; }
elif command -v dnf > /dev/null; then
  format=rpm
  add() { dnf install -y -q --setopt=install_weak_deps=False "$@" > /tmp/add.log 2>&1 || { tail -n 25 /tmp/add.log; return 1; }; }
  remove() { dnf remove -y -q handu-link > /tmp/remove.log 2>&1 || { tail -n 25 /tmp/remove.log; return 1; }; }
else
  fail "this image has neither apt-get nor dnf"
fi
packages=(/dist/handu-link-*-linux-*."$format")
[ ${#packages[@]} = 1 ] && [ -f "${packages[0]}" ] || fail "expected one .$format in dist/"
package=${packages[0]}

add "$package" || fail "installing ${package##*/}"
ok "installs ${package##*/}"

for f in /opt/handu-link/handu_link /usr/bin/handu-link "/usr/share/applications/$app_id.desktop" \
  "/usr/share/icons/hicolor/256x256/apps/$app_id.png" "/usr/share/metainfo/$app_id.metainfo.xml" \
  /opt/handu-link/LICENSE /opt/handu-link/NOTICE /opt/handu-link/THIRD_PARTY_NOTICES.txt; do
  [ -e "$f" ] || fail "$f is missing"
done
[ ! -e /opt/handu-link/lib/libdartjni.so ] || fail "libdartjni.so (Android only) is installed"
if [ "$format" = deb ]; then
  [ "$(head -n 1 /usr/share/doc/handu-link/copyright)" = 'Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/' ] ||
    fail "/usr/share/doc/handu-link/copyright is not in the machine-readable format"
else
  [ "$(rpm -q --qf '%{LICENSE}' handu-link)" = Apache-2.0 ] || fail "the RPM's License is $(rpm -q --qf '%{LICENSE}' handu-link)"
  grep -qx /opt/handu-link/LICENSE <<< "$(rpm -qL handu-link)" || fail "the RPM does not mark LICENSE as its licence"
fi
ok "installs the program, launcher, icons, metadata, licence and notices"

# Before any test tool is installed, so nothing they bring hides a missing
# dependency. Only the program is checked: it finds its own libraries in lib/
# through its RUNPATH ($ORIGIN/lib), and ldd lists everything they need too.
# (The plugin libraries alone carry no usable RUNPATH and would report false
# misses.)
missing=$(ldd /opt/handu-link/handu_link | grep 'not found' || true)
[ -z "$missing" ] || fail "libraries not found: $(sort -u <<< "$missing" | tr -s ' \t\n' ' ')"
# Flutter loads these at run time, so ldd cannot see them.
libraries=$(ldconfig -p)
for so in libEGL.so.1 libGLESv2.so.2; do
  grep -q "[[:space:]]${so}[[:space:]]" <<< "$libraries" || fail "$so is not installed"
done
# The keyring check runs one of these (lib/core/security/secure_secret_store.dart).
command -v dbus-send > /dev/null || command -v gdbus > /dev/null || fail "neither dbus-send nor gdbus is installed"
ok "every library the app loads is installed"

if [ "$format" = deb ]; then
  add xvfb xauth dbus gnome-keyring libgl1-mesa-dri desktop-file-utils || fail "installing the test tools"
else
  add /usr/bin/Xvfb /usr/bin/dbus-run-session /usr/bin/gnome-keyring-daemon mesa-dri-drivers \
    /usr/bin/desktop-file-validate || fail "installing the test tools"
fi
desktop-file-validate "/usr/share/applications/$app_id.desktop" || fail "the launcher entry is not valid"
ok "the launcher entry is valid"

# Starts the app with a keyring unlocked, as on a desktop, and waits for the
# "Started" line it logs once its database and keyring are open; it must then
# still be running a few seconds later.
Xvfb :99 -screen 0 1280x800x24 -nolisten tcp > /tmp/xvfb.log 2>&1 &
export DISPLAY=:99
sleep 2
starts() { # program, name
  local home=/tmp/home-$2
  rm -rf "$home" && mkdir -p "$home" && mkdir -m 700 "$home/run"
  if ! HOME=$home XDG_RUNTIME_DIR=$home/run dbus-run-session -- bash -c '
    printf ci | gnome-keyring-daemon --unlock --components=secrets > /dev/null
    "$1" > "$HOME/app.out" 2>&1 & pid=$!
    started=false
    for _ in $(seq 90); do
      if grep -qs "\"message\":\"Started\"" "$2"; then started=true; break; fi
      kill -0 "$pid" 2> /dev/null || break
      sleep 1
    done
    $started && sleep 5
    alive=false
    kill -0 "$pid" 2> /dev/null && alive=true
    kill "$pid" 2> /dev/null && wait "$pid" 2> /dev/null
    $started && $alive' _ "$1" "$home/.local/share/$app_id/logs/handu-link.log"; then
    tail -n 25 "$home/app.out" "$home/.local/share/$app_id/logs/handu-link.log" 2> /dev/null || true
    fail "$2 did not start, or did not keep running"
  fi
  ok "$2 starts and keeps running"
}
starts /usr/bin/handu-link "the installed app"

# The archives, with the libraries the package brought.
mkdir -p /tmp/tgz && tar -xzf /dist/handu-link-*-linux-*.tar.gz -C /tmp/tgz
tgz=$(echo /tmp/tgz/handu-link-*)
for f in LICENSE NOTICE THIRD_PARTY_NOTICES.txt; do [ -e "$tgz/$f" ] || fail "the .tar.gz has no $f"; done
starts "$tgz/handu_link" "the .tar.gz"
cp /dist/handu-link-*-linux-*.AppImage /tmp/app.AppImage && chmod +x /tmp/app.AppImage
# Without FUSE (as in a container) an AppImage can still unpack itself.
(cd /tmp && ./app.AppImage --appimage-extract > /dev/null) || fail "the .AppImage does not unpack"
for f in LICENSE NOTICE THIRD_PARTY_NOTICES.txt "usr/share/metainfo/$app_id.metainfo.xml"; do
  [ -e "/tmp/squashfs-root/$f" ] || fail "the .AppImage has no $f"
done
starts /tmp/squashfs-root/AppRun "the .AppImage"

remove || fail "uninstalling"
for f in /opt/handu-link /usr/bin/handu-link "/usr/share/applications/$app_id.desktop" "/usr/share/metainfo/$app_id.metainfo.xml"; do
  [ ! -e "$f" ] && [ ! -L "$f" ] || fail "$f is still there after uninstalling"
done
ok "uninstalls"
