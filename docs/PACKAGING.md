# Packaging

Each desktop platform must be built on that platform; Android builds on any of
them. The release workflow builds all four for every push to `main` and
publishes the results as a release; see [RELEASING.md](RELEASING.md).

| Platform | Commands | Output in `dist/` |
| --- | --- | --- |
| Linux | `flutter build linux --release`, then `tool/package_linux.sh` | `.tar.gz`, `.deb`, `.rpm`, `.AppImage` |
| macOS | `flutter build macos --release`, then `tool/package_macos.sh` | `.dmg` |
| Android | `tool/build_android.sh` (repeats the build when a download fails), then `tool/package_android.sh` | `.apk` |
| Windows | `flutter build windows --release`, then `iscc /DAppVersion=0.1.0 packaging\windows\handu_link.iss` | setup `.exe` |

The Linux script builds the `.rpm` and `.AppImage` only if `rpmbuild` and
`appimagetool` are installed (`appimagetool` also needs `desktop-file-utils`). A build only runs on systems whose
glibc is at least as new as the one it needs; the script prints that version.
Builds from Debian 13 or Ubuntu 24.04 need glibc 2.38, so they do not start on
Debian 12 or Ubuntu 22.04. The release builds in an `ubuntu:22.04` container
with `MAX_GLIBC=2.35`: `tool/package_linux.sh` then stops, naming the
libraries, if the build would need a newer glibc. Set `MAX_GLIBC` the same
way for your own builds. Arch users can use the `.AppImage` or `.tar.gz`.

Every `.AppImage` starts with the AppImage runtime, which contains libfuse
(LGPL-2.1). Whoever publishes an `.AppImage` also publishes the runtime's
source: `tool/appimage_runtime_source.sh dist` writes it as
`handu-link-<version>-appimage-runtime-source.tar.gz`, and the release does
this on its own. Keep the pins in that script in step with
`tool/fetch_appimage_tools.sh` (a test checks). See [COMPLIANCE.md](COMPLIANCE.md).

The version comes from `pubspec.yaml`. Set `DEB_MAINTAINER="Name <email>"`
to change the maintainer shown in the `.deb`.

## Links and launchers

- **Linux**: the `.desktop` file in `packaging/linux/` runs `handu-link %u`
  and declares `MimeType=x-scheme-handler/handulink;`, so the `.deb` and
  `.rpm` register `handulink://` links. `/usr/bin/handu-link` points at
  `/opt/handu-link/handu_link`. The AppImage and `.tar.gz` register nothing.
- **Windows**: the Inno Setup script registers the `handulink` URL protocol
  for the installing user (or all users, for an all-users install) and
  removes it on uninstall.
- **macOS and Android** do not hand `handulink://` links to the app in this
  release, so nothing is registered there.

Links stay off in the app until the user turns them on.

## Native code and permissions

- Serial ports are opened through `dart:ffi` (termios on Linux and macOS, the
  Win32 API on Windows): no helper program is shipped.
- macOS: `Info.plist` has `NSFaceIDUsageDescription` for the biometric prompt.
- Android: the app uses `FlutterFragmentActivity` with AppCompat themes and
  asks for `USE_BIOMETRIC`.

## Signing

Windows and macOS builds are unsigned unless you provide an identity. Users will
then see a Gatekeeper or SmartScreen warning.

**Android**: `tool/setup_android_signing.sh` creates the key and
`android/key.properties`, which release builds use. Without that file they get a
debug key, which is fine for testing but cannot update a released app.

**macOS**: needs an Apple Developer ID certificate.

```bash
export MACOS_SIGN_IDENTITY="Developer ID Application: Your Name (TEAMID)"
export MACOS_NOTARY_PROFILE=your-notarytool-profile
tool/package_macos.sh
```

**Windows**: sign `handu_link.exe` before running `iscc`, and the installer
afterwards, with `signtool sign /fd SHA256 /tr <timestamp-url> /td SHA256`.

Keep certificates in the CI secret store, never in the repository.
