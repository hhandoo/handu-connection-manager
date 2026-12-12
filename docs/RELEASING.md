# Releasing

From an up-to-date `main` branch with everything committed:

```bash
tool/release.sh 0.2.0
```

The script runs the checks, asks for confirmation, sets the version, and pushes
a tag named `v0.2.0`. GitHub Actions then tests and builds the app on Linux,
Windows and macOS. If all of that succeeds, it publishes a release with:

| System | File |
| --- | --- |
| Windows | `…-windows-x64-setup.exe` |
| macOS (Intel and Apple Silicon) | `…-macos.dmg` |
| Debian, Ubuntu | `…-linux-x64.deb` |
| Fedora | `…-linux-x64.rpm` |
| Other Linux | `…-linux-x64.AppImage`, `…-linux-x64.tar.gz` |
| Checksums | `SHA256SUMS` |

If a build fails, nothing is published. Fix the problem and release the next
version number.

- A version with a suffix, such as `1.0.0-beta.1`, is marked as a pre-release.
- The text at the top of each release is in `.github/release-notes.md`. GitHub
  adds the list of changes below it.
- The files are not signed, so Windows and macOS warn users the first time. See
  [PACKAGING.md](PACKAGING.md) for what signing needs.
