#!/usr/bin/env bash
# Packages a finished `flutter build linux --release` into dist/:
# always a .tar.gz, plus .deb, .rpm and .AppImage when dpkg-deb, rpmbuild and
# appimagetool (or $APPIMAGETOOL) are available.
set -euo pipefail
umask 022
cd "$(dirname "$0")/.."

app_id=io.github.hhandoo.handu_connection_manager
# The package name of releases up to 0.3.1: the new package replaces it,
# since both install the same launcher and icons.
previous_package=handu-connection-manager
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

mkdir -p dist
name=handu-link-$version-linux-$flutter_arch
work=$(mktemp -d)
trap 'rm -rf -- "${work:?}"' EXIT

cp -r "$bundle" "$work/$name"
tar -C "$work" -czf "dist/$name.tar.gz" "$name"
echo "dist/$name.tar.gz"

# The oldest glibc the build runs on depends on the build machine.
glibc=$(objdump -T "$bundle/handu_link" "$bundle"/lib/*.so | grep -oE 'GLIBC_[0-9.]+' | sed 's/GLIBC_//' | sort -V | tail -1)
[ -n "$glibc" ] || { echo "Could not determine the required glibc version" >&2; exit 1; }
echo "Requires glibc $glibc or later"

# Common file tree for the .deb and .rpm.
root=$work/root
mkdir -p "$root/opt/handu-link" "$root/usr/bin" "$root/usr/share/applications"
cp -r "$bundle/." "$root/opt/handu-link/"
ln -s /opt/handu-link/handu_link "$root/usr/bin/handu-link"
cp "packaging/linux/$app_id.desktop" "$root/usr/share/applications/"
for size in 64 128 256 512; do
  install -Dm644 "packaging/linux/icon-$size.png" "$root/usr/share/icons/hicolor/${size}x$size/apps/$app_id.png"
done

if command -v rpmbuild >/dev/null; then
  cat > "$work/handu-link.spec" <<SPEC
Name: handu-link
Version: $pkg_version
Release: 1
Summary: SSH connection manager with terminals, SFTP and port forwarding
License: Proprietary
AutoReqProv: no
Obsoletes: $previous_package
Requires: glibc >= $glibc, gtk3, libsecret, libstdc++
%description
Saves connections locally, keeps passwords and private keys in the desktop
keyring, and verifies host keys on every connection.
%install
cp -a "$root/." "%{buildroot}/"
%files
/opt/handu-link
/usr/bin/handu-link
/usr/share/applications/$app_id.desktop
/usr/share/icons/hicolor/*/apps/$app_id.png
SPEC
  rpmbuild -bb --quiet --define "_topdir $work/rpm" --define "_build_id_links none" \
    --define "__strip /bin/true" "$work/handu-link.spec"
  cp "$work"/rpm/RPMS/*/*.rpm "dist/$name.rpm"
  echo "dist/$name.rpm"
else
  echo "rpmbuild not found; skipped the .rpm"
fi

if command -v dpkg-deb >/dev/null; then
  mkdir -p "$root/DEBIAN"
  cat > "$root/DEBIAN/control" <<CONTROL
Package: handu-link
Version: $pkg_version
Architecture: $deb_arch
Maintainer: ${DEB_MAINTAINER:-Harsh Handoo <handoo.harsh@gmail.com>}
Installed-Size: $(du -sk "$root/opt" | cut -f1)
Depends: libc6 (>= $glibc), libgtk-3-0 | libgtk-3-0t64, libsecret-1-0, libstdc++6
Conflicts: $previous_package
Replaces: $previous_package
Recommends: gnome-keyring | kwalletmanager | keepassxc
Section: net
Priority: optional
Description: SSH connection manager with terminals, SFTP and port forwarding
 Saves connections locally, keeps passwords and private keys in the desktop
 keyring, and verifies host keys on every connection.
CONTROL
  dpkg-deb --root-owner-group --build "$root" "dist/$name.deb" >/dev/null
  echo "dist/$name.deb"
else
  echo "dpkg-deb not found; skipped the .deb"
fi

appimagetool=${APPIMAGETOOL:-$(command -v appimagetool || true)}
if [ -n "$appimagetool" ]; then
  appdir=$work/AppDir
  mkdir -p "$appdir"
  cp -r "$bundle/." "$appdir/"
  cp "packaging/linux/$app_id.desktop" "$appdir/"
  cp packaging/linux/icon-256.png "$appdir/$app_id.png"
  cat > "$appdir/AppRun" <<'APPRUN'
#!/bin/sh
exec "$(dirname "$(readlink -f "$0")")/handu_link" "$@"
APPRUN
  chmod +x "$appdir/AppRun"
  ARCH=$(uname -m) "$appimagetool" --no-appstream "$appdir" "dist/$name.AppImage" >/dev/null
  echo "dist/$name.AppImage"
else
  echo "appimagetool not found; skipped the .AppImage"
fi
