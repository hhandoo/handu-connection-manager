#!/usr/bin/env bash
# Packages a finished `flutter build linux --release` into dist/:
# always a .tar.gz, plus .deb, .rpm and .AppImage when dpkg-deb, rpmbuild and
# appimagetool (or $APPIMAGETOOL) with $APPIMAGE_RUNTIME are available.
set -euo pipefail
umask 022
cd "$(dirname "$0")/.."

app_id=io.github.hhandoo.handu_connection_manager
# The package name of releases up to 0.3.1: the new package replaces it,
# since both install the same launcher and icons.
previous_package=handu-connection-manager
homepage=https://github.com/hhandoo/handu-link
summary='Private SSH client with terminals, SFTP, port forwarding and server monitor'
# SPDX id of LICENSE, for the package metadata.
license=Apache-2.0
# Shipped in every package, next to the program.
notices=(LICENSE NOTICE THIRD_PARTY_NOTICES.txt)
version=$(sed -n 's/^version: *\([^+ ]*\).*/\1/p' pubspec.yaml)
# Debian and RPM sort 1.0.0~beta.1 before 1.0.0, and reject or misread "-".
pkg_version=${version/-/\~}
case "$(uname -m)" in
  x86_64) flutter_arch=x64 deb_arch=amd64 ;;
  aarch64) flutter_arch=arm64 deb_arch=arm64 ;;
  *) echo "Unsupported architecture: $(uname -m)" >&2; exit 1 ;;
esac
bundle=build/linux/$flutter_arch/release/bundle
[ -x "$bundle/handu_link" ] || { echo "Run 'flutter build linux --release' first." >&2; exit 1; }
for f in "${notices[@]}"; do [ -f "$f" ] || { echo "$f is missing." >&2; exit 1; }; done
grep -q 'Apache License' LICENSE || { echo "LICENSE is not $license: update license= in $0." >&2; exit 1; }

mkdir -p dist
name=handu-link-$version-linux-$flutter_arch
work=$(mktemp -d)
trap 'rm -rf -- "${work:?}"' EXIT

# Every format is made from this copy of the bundle.
app=$work/$name
cp -R "$bundle" "$app"
# jni's bridge to the Java VM: built when the build machine has a JDK, used
# only on Android, and it needs libjvm.so, which desktops lack.
rm -f "$app/lib/libdartjni.so"
cp "${notices[@]}" "$app/"
tar -C "$work" -czf "dist/$name.tar.gz" "$name"
echo "dist/$name.tar.gz"

# The oldest glibc the build runs on depends on the build machine.
glibc=$(objdump -T "$app/handu_link" "$app"/lib/*.so | grep -oE 'GLIBC_[0-9.]+' | sed 's/GLIBC_//' | sort -V | tail -1)
[ -n "$glibc" ] || { echo "Could not determine the required glibc version" >&2; exit 1; }
echo "Requires glibc $glibc or later"
# MAX_GLIBC: stop when the build needs a newer glibc than that (a new native
# library, or a newer build system, would otherwise quietly raise the minimum
# for every package). The workflows set it to the build container's glibc.
if [ -n "${MAX_GLIBC:-}" ] && [ "$(printf '%s\n%s\n' "$glibc" "$MAX_GLIBC" | sort -V | tail -n 1)" != "$MAX_GLIBC" ]; then
  echo "The build needs glibc $glibc, but the packages may need at most glibc $MAX_GLIBC." >&2
  echo "These need it:" >&2
  for file in "$app/handu_link" "$app"/lib/*.so; do
    if grep -qE "GLIBC_${glibc//./\\.}([^0-9.]|$)" <<< "$(objdump -T "$file")"; then echo "  ${file#"$app"/}" >&2; fi
  done
  exit 1
fi

# AppStream metadata, so software centres show the app's name, summary,
# homepage and licence. The id is the desktop file's, which stays as it was.
metainfo() {
  cat <<METAINFO
<?xml version="1.0" encoding="UTF-8"?>
<component type="desktop-application">
  <id>$app_id</id>
  <metadata_license>CC0-1.0</metadata_license>
  <project_license>$license</project_license>
  <name>handuLINK</name>
  <summary>$summary</summary>
  <developer id="io.github.hhandoo">
    <name>Harsh Handoo</name>
  </developer>
  <description>
    <p>Saves connections locally, keeps passwords and private keys in the desktop keyring, and verifies host keys on every connection.</p>
  </description>
  <launchable type="desktop-id">$app_id.desktop</launchable>
  <url type="homepage">$homepage</url>
  <url type="bugtracker">$homepage/issues</url>
  <content_rating type="oars-1.1"/>
$1  <releases>
    <release version="$version" date="$(date -u +%Y-%m-%d)"/>
  </releases>
</component>
METAINFO
}

# Common file tree for the .deb and .rpm.
root=$work/root
mkdir -p "$root/opt/handu-link" "$root/usr/bin" "$root/usr/share/applications" "$root/usr/share/metainfo"
cp -R "$app/." "$root/opt/handu-link/"
ln -s /opt/handu-link/handu_link "$root/usr/bin/handu-link"
cp "packaging/linux/$app_id.desktop" "$root/usr/share/applications/"
for size in 64 128 256 512; do
  install -Dm644 "packaging/linux/icon-$size.png" "$root/usr/share/icons/hicolor/${size}x$size/apps/$app_id.png"
done
metainfo $'  <provides>\n    <binary>handu-link</binary>\n  </provides>\n' > "$root/usr/share/metainfo/$app_id.metainfo.xml"

if command -v rpmbuild >/dev/null; then
  # Libraries are required by soname, which Fedora, the RHEL family and
  # openSUSE all resolve. Flutter loads EGL and GLESv2 at run time, so no
  # automatic scan would find them. Versioned symbols (glibc, libstdc++) are
  # required at the highest version the build uses.
  requires=(libgtk-3.so.0'()(64bit)' libsecret-1.so.0'()(64bit)' libEGL.so.1'()(64bit)' libGLESv2.so.2'()(64bit)')
  while read -r lib prefix ver; do
    [ -e "$app/lib/$lib" ] || requires+=("$lib($prefix$ver)(64bit)")
  done < <(objdump -p "$app/handu_link" "$app"/lib/*.so | awk '
      / file format / { from = "" }
      $1 == "required" && $2 == "from" { from = $3; sub(/:$/, "", from); next }
      from != "" && $NF ~ /^[A-Z]+_[0-9][0-9.]*$/ { i = index($NF, "_"); print from, substr($NF, 1, i), substr($NF, i + 1) }' |
    sort -k1,2 -k3,3V | awk '{ last[$1 " " $2] = $0 } END { for (k in last) print last[k] }' | sort)
  files=$(for f in "$root"/opt/handu-link/*; do
    case "${f##*/}" in LICENSE | NOTICE | THIRD_PARTY_NOTICES.txt) echo "%license /opt/handu-link/${f##*/}" ;; *) echo "/opt/handu-link/${f##*/}" ;; esac
  done)
  cat > "$work/handu-link.spec" <<SPEC
Name: handu-link
Version: $pkg_version
Release: 1
Summary: $summary
License: $license
URL: $homepage
AutoReqProv: no
Obsoletes: $previous_package
Requires: $(printf '%s, ' "${requires[@]}")(/usr/bin/dbus-send or /usr/bin/gdbus)
Recommends: xdg-desktop-portal, xdg-desktop-portal-gtk
%description
Saves connections locally, keeps passwords and private keys in the desktop
keyring, and verifies host keys on every connection.
%install
cp -a "$root/." "%{buildroot}/"
%files
%dir /opt/handu-link
$files
/usr/bin/handu-link
/usr/share/applications/$app_id.desktop
/usr/share/icons/hicolor/*/apps/$app_id.png
/usr/share/metainfo/$app_id.metainfo.xml
SPEC
  rpmbuild -bb --quiet --define "_topdir $work/rpm" --define "_build_id_links none" \
    --define "__strip /bin/true" "$work/handu-link.spec"
  cp "$work"/rpm/RPMS/*/*.rpm "dist/$name.rpm"
  echo "dist/$name.rpm"
else
  echo "rpmbuild not found; skipped the .rpm"
fi

if command -v dpkg-deb >/dev/null; then
  # Added after the .rpm is built, whose file list must not include them.
  mkdir -p "$root/DEBIAN" "$root/usr/share/doc/handu-link"
  cat > "$root/usr/share/doc/handu-link/copyright" <<COPYRIGHT
Format: https://www.debian.org/doc/packaging-manuals/copyright-format/1.0/
Upstream-Name: handuLINK
Source: $homepage

Files: *
Copyright: 2026 Harsh Handoo
License: $license
Comment: The program includes third-party software, fonts and icons under
 their own licences. Their notices are in /opt/handu-link/NOTICE and
 /opt/handu-link/THIRD_PARTY_NOTICES.txt.

License: $license
 Licensed under the Apache License, Version 2.0 (the "License"); you may not
 use this file except in compliance with the License. You may obtain a copy of
 the License at
 .
     http://www.apache.org/licenses/LICENSE-2.0
 .
 Unless required by applicable law or agreed to in writing, software
 distributed under the License is distributed on an "AS IS" BASIS, WITHOUT
 WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied. See the
 License for the specific language governing permissions and limitations under
 the License.
 .
 The full text is in /opt/handu-link/LICENSE and, on Debian systems, in
 /usr/share/common-licenses/Apache-2.0.
COPYRIGHT
  cat > "$root/DEBIAN/control" <<CONTROL
Package: handu-link
Version: $pkg_version
Architecture: $deb_arch
Maintainer: ${DEB_MAINTAINER:-Harsh Handoo <handoo.harsh@gmail.com>}
Installed-Size: $(du -sk "$root/opt" | cut -f1)
Depends: libc6 (>= $glibc), libgtk-3-0 | libgtk-3-0t64, libsecret-1-0, libstdc++6, libegl1, libgles2, dbus-bin | libglib2.0-bin
Conflicts: $previous_package
Replaces: $previous_package
Recommends: gnome-keyring | kwalletmanager | keepassxc, xdg-desktop-portal, xdg-desktop-portal-gtk | xdg-desktop-portal-gnome | xdg-desktop-portal-kde | xdg-desktop-portal-lxqt
Section: net
Priority: optional
Homepage: $homepage
Description: $summary
 Saves connections locally, keeps passwords and private keys in the desktop
 keyring, and verifies host keys on every connection.
CONTROL
  dpkg-deb --root-owner-group --build "$root" "dist/$name.deb" >/dev/null
  echo "dist/$name.deb"
else
  echo "dpkg-deb not found; skipped the .deb"
fi

# The .AppImage needs appimagetool and the runtime it puts at the start of
# the file, both from tool/fetch_appimage_tools.sh, which checks them against
# pinned checksums. Without APPIMAGE_RUNTIME, appimagetool would embed an
# unchecked download of upstream's latest runtime, so it is never run so.
appimagetool=${APPIMAGETOOL:-$(command -v appimagetool || true)}
runtime=${APPIMAGE_RUNTIME:-}
if [ -z "$appimagetool" ]; then
  echo "appimagetool not found; skipped the .AppImage (see tool/fetch_appimage_tools.sh)"
elif [ -z "$runtime" ]; then
  echo "APPIMAGE_RUNTIME is not set; skipped the .AppImage (see tool/fetch_appimage_tools.sh)"
else
  [ -f "$runtime" ] || { echo "APPIMAGE_RUNTIME: $runtime does not exist." >&2; exit 1; }
  appdir=$work/AppDir
  mkdir -p "$appdir/usr/share/metainfo"
  cp -R "$app/." "$appdir/"
  cp "packaging/linux/$app_id.desktop" "$appdir/"
  cp packaging/linux/icon-256.png "$appdir/$app_id.png"
  # No <provides>: the AppImage puts no handu-link command on the PATH.
  metainfo '' > "$appdir/usr/share/metainfo/$app_id.metainfo.xml"
  cat > "$appdir/AppRun" <<'APPRUN'
#!/bin/sh
exec "$(dirname "$(readlink -f "$0")")/handu_link" "$@"
APPRUN
  chmod +x "$appdir/AppRun"
  ARCH=$(uname -m) "$appimagetool" --no-appstream --runtime-file "$runtime" "$appdir" "dist/$name.AppImage" >/dev/null
  echo "dist/$name.AppImage"
fi
