#!/usr/bin/env bash
# Downloads the tools that make the .AppImage, each a fixed release checked
# against its SHA-256, into DIR:
#
#   tool/fetch_appimage_tools.sh DIR
#
# Then: APPIMAGETOOL=DIR/appimagetool APPIMAGE_RUNTIME=DIR/runtime tool/package_linux.sh
#
# The runtime is the program at the start of every AppImage. Without one,
# appimagetool would download whatever upstream's "continuous" build is that
# day, so tool/package_linux.sh never runs it without APPIMAGE_RUNTIME.
#
# Runtime: AppImage/type2-runtime release 20251108 (commit dd6cebe); its
# runtime-x86_64.sig verified against upstream's signing-pubkey.asc, key
# 570C77ACEA40C0F1B758902CBF96CCA56490F695. To update either tool, change the
# release and its checksum below together, after checking the new file.
set -euo pipefail

dir=${1:?usage: tool/fetch_appimage_tools.sh DIR}
# Only x86_64 is released.
[ "$(uname -m)" = x86_64 ] || { echo "No pinned AppImage tools for $(uname -m): add them to $0" >&2; exit 1; }
tool_sha256=46fdd785094c7f6e545b61afcfb0f3d98d8eab243f644b4b17698c01d06083d1
runtime_sha256=2fca8b443c92510f1483a883f60061ad09b46b978b2631c807cd873a47ec260d

fetch() { # url, sha256, file
  curl -fsSL --retry 3 -o "$3.part" "$1"
  echo "$2  $3.part" | sha256sum -c --quiet - || { rm -f "$3.part"; echo "$1 does not match its checksum" >&2; exit 1; }
  chmod +x "$3.part" && mv "$3.part" "$3"
}

mkdir -p "$dir"
fetch "https://github.com/AppImage/appimagetool/releases/download/1.9.0/appimagetool-x86_64.AppImage" \
  "$tool_sha256" "$dir/appimagetool"
fetch "https://github.com/AppImage/type2-runtime/releases/download/20251108/runtime-x86_64" \
  "$runtime_sha256" "$dir/runtime"
echo "$dir/appimagetool"
echo "$dir/runtime"
