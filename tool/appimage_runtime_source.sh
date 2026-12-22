#!/usr/bin/env bash
# Writes the source code of the AppImage runtime into DIR, as one file that
# goes out with each release next to the .AppImage:
#
#   tool/appimage_runtime_source.sh DIR
#
# Every .AppImage starts with the AppImage runtime (tool/fetch_appimage_tools.sh),
# a program statically linked with libfuse, which is under the GNU Lesser
# General Public License 2.1. Shipping it alongside the source of the runtime
# and of that libfuse (section 6 of the licence) lets anyone rebuild and
# relink it. The file holds:
#
#   type2-runtime-<commit>/  the runtime at the pinned commit, with its build
#                            scripts and the patch it applies to libfuse
#   fuse-3.15.0.tar.xz       libfuse, the release those scripts build
#   README.txt               what this is and how it is built
#
# The runtime is checked by its git commit and libfuse by its SHA-256, so the
# file only changes when the pins below do. Keep them in step with
# tool/fetch_appimage_tools.sh and the runtime's scripts/common/install-dependencies.sh.
set -euo pipefail

dir=${1:?usage: tool/appimage_runtime_source.sh DIR}
runtime_release=20251108
runtime_commit=dd6cebedcbddde9c82f89b011e8e1d40b6e43868
fuse_version=3.15.0
fuse_sha256=70589cfd5e1cff7ccd6ac91c86c01be340b227285c5e200baa284e401eea2ca0

version=$(sed -n 's/^version: *\([^+ ]*\).*/\1/p' pubspec.yaml)
[ -n "$version" ] || { echo "No version in pubspec.yaml; run this from the repository root." >&2; exit 1; }
name=handu-link-$version-appimage-runtime-source
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
mkdir -p "$work/$name" "$dir"

git -c advice.detachedHead=false clone --quiet https://github.com/AppImage/type2-runtime.git "$work/runtime"
git -C "$work/runtime" -c advice.detachedHead=false checkout --quiet "$runtime_commit"
[ "$(git -C "$work/runtime" rev-parse HEAD)" = "$runtime_commit" ] || { echo "type2-runtime is not at $runtime_commit" >&2; exit 1; }
git -C "$work/runtime" archive --prefix="type2-runtime-${runtime_commit:0:7}/" HEAD | tar -x -C "$work/$name"

curl -fsSL --retry 3 -o "$work/$name/fuse-$fuse_version.tar.xz" \
  "https://github.com/libfuse/libfuse/releases/download/fuse-$fuse_version/fuse-$fuse_version.tar.xz"
echo "$fuse_sha256  $work/$name/fuse-$fuse_version.tar.xz" | sha256sum -c --quiet - \
  || { echo "fuse-$fuse_version.tar.xz does not match its checksum" >&2; exit 1; }

cat > "$work/$name/README.txt" <<README
Source code of the AppImage runtime in handuLINK $version for Linux (.AppImage)
================================================================================

The .AppImage file of handuLINK begins with the AppImage runtime, the small
program that mounts the image and starts the app. It is release
$runtime_release of https://github.com/AppImage/type2-runtime
(commit $runtime_commit), used unmodified.

The runtime is statically linked with libfuse $fuse_version (GNU Lesser General
Public License 2.1), squashfuse 0.5.2, zstd, zlib and musl libc. This folder
holds the complete source code of the runtime and of that libfuse:

  type2-runtime-${runtime_commit:0:7}/   the runtime; scripts/ builds it, and
                               patches/libfuse/mount.c.diff is the change it
                               makes to libfuse before building it
  fuse-$fuse_version.tar.xz           libfuse $fuse_version, as released by the libfuse project

To rebuild the runtime, with or without your own changes to libfuse, follow
type2-runtime-${runtime_commit:0:7}/BUILD.md. Then replace the first part of the
.AppImage with it, or make a new .AppImage from the app's files with
appimagetool --runtime-file.

The licences of the runtime and of each library are in THIRD_PARTY_NOTICES.txt,
inside the .AppImage and in the handuLINK source repository.
README

tar --sort=name --mtime=@0 --owner=0 --group=0 --numeric-owner -C "$work" -czf "$dir/$name.tar.gz" "$name"
echo "$dir/$name.tar.gz"
