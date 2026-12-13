# Packaging

Each desktop platform must be built on that platform; Android builds on any of
them. CI does all four, and every push to `main`
publishes the results as a release; see [RELEASING.md](RELEASING.md).

| Platform | Commands | Output in `dist/` |
| --- | --- | --- |
| Linux | `flutter build linux --release`, then `tool/package_linux.sh` | `.tar.gz`, `.deb`, `.rpm`, `.AppImage` |
| macOS | `flutter build macos --release`, then `tool/package_macos.sh` | `.dmg` |
| Android | `tool/build_android.sh` (repeats the build when a download fails), then `tool/package_android.sh` | `.apk` |
| Windows | `flutter build windows --release`, then `iscc /DAppVersion=0.1.0 packaging\windows\handu_connection_manager.iss` | setup `.exe` |

The Linux script builds the `.rpm` and `.AppImage` only if `rpmbuild` and
`appimagetool` are installed (`appimagetool` also needs `desktop-file-utils`). A build only runs on systems whose
glibc is at least as new as the one it needs; the script prints that version.
Builds from Debian 13 or Ubuntu 24.04 need glibc 2.38, so they do not start on
Debian 12 or Ubuntu 22.04. Build on an older system to support those. Arch users can use the `.AppImage` or `.tar.gz`.

The version comes from `pubspec.yaml`. Set `DEB_MAINTAINER="Name <email>"`
to change the maintainer shown in the `.deb`.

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

**Windows**: sign `handu_connection_manager.exe` before running `iscc`, and the installer
afterwards, with `signtool sign /fd SHA256 /tr <timestamp-url> /td SHA256`.

Keep certificates in the CI secret store, never in the repository.
