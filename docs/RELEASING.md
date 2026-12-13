# Releasing

## Once, before the first release

```bash
tool/setup_android_signing.sh
```

This creates the key that signs the Android app, in `~/handu-android-signing`,
and stores it as a secret in the GitHub repository. **Back up that folder in a
private place.** Android installs an update only if it has the same key, so if
the key is lost, people must uninstall the app, and lose their data, to get a
new version.

## Every release

From an up-to-date `main` branch with everything committed:

```bash
tool/release.sh 0.2.0
```

The script runs the checks, asks for confirmation, sets the version, and pushes
a tag named `v0.2.0`. GitHub Actions then tests and builds the app for Linux,
Windows, macOS and Android. If all of that succeeds, it publishes a release with:

| System | File |
| --- | --- |
| Windows | `…-windows-x64-setup.exe` |
| macOS (Intel and Apple Silicon) | `…-macos.dmg` |
| Android 7 or later | `…-android.apk` |
| Debian, Ubuntu | `…-linux-x64.deb` |
| Fedora | `…-linux-x64.rpm` |
| Other Linux | `…-linux-x64.AppImage`, `…-linux-x64.tar.gz` |
| Checksums | `SHA256SUMS` |

If a build fails, nothing is published. Fix the problem and release the next
version number.

- A version with a suffix, such as `1.0.0-beta.1`, is marked as a pre-release.
- The text at the top of each release is in `.github/release-notes.md`. GitHub
  adds the list of changes below it.
- The Windows and macOS files are not signed, so those systems warn users the
  first time. See [PACKAGING.md](PACKAGING.md) for what signing needs.
- Android's version code comes from the version: 1.4.2 becomes 10402. Keep the
  second and third numbers below 100.

## In-app updates

Installed copies check `https://api.github.com/repos/hhandoo/handu-connection-manager/releases/latest`
about once a day and offer the new version. For that to keep working:

- Keep the file names the release workflow produces
  (`handu-connection-manager-<version>-…`): the app picks its file by them.
- Keep `SHA256SUMS` in every release. Without it the app refuses to install
  the release and sends the user to the release page.
- Tag versions as `vMAJOR.MINOR.PATCH`. Pre-releases are not offered.
- Sign Android builds with the same key every time (see above), or Android
  refuses the update.
- Never change the Windows installer's `AppId`.

Copies released before the updater existed (0.1.0) cannot check for updates:
their users install the new version once by hand, over the old one. Their
data is kept, and the database is upgraded with a copy made first.
