# Development status

Last updated: 2026-12-12, version 0.1.0.

**Summary:** every feature below is implemented on Linux, macOS, Windows and
Android. Linux and Android have been used by hand as well as tested. The macOS
and Windows builds pass their tests and package in CI, but nobody has used them
on a real computer yet. Nothing has been released.

## Checks

| Check | Result |
| --- | --- |
| `flutter analyze` | No issues |
| `flutter test` (Debian 13, OpenSSH 10.0) | 144 passed, 5 skipped |
| Skipped here, run in CI | `tmux`, `htop` and 3 password-login tests |
| Linux | Builds and starts (Debian 13, KDE). `flutter test integration_test -d linux` passed: native window, GNOME Keyring, connect, restart, reconnect |
| macOS, Windows | Build, tests and packaging passed in CI for the desktop version. Not used by hand |
| Android | Release build on an Android 16 emulator, by hand; see below. Not tried on a real phone |
| Release workflow | **Never run** |

Checked on the Android emulator: importing a key from Downloads, verifying a
host key, typing with the on-screen keyboard and the key bar, `top` in both
orientations, Back, a session surviving more than a minute with the screen off
in forced Doze, reconnecting after a drop, "Disconnect all", SFTP both ways with
matching checksums, saving to Downloads, and a database backup. No private key
was readable in the app's files.

## Features

"Tested" means an automated test covers the main behaviour. SSH tests use a real
OpenSSH server.

| Area | State |
| --- | --- |
| Public-key login (plain and encrypted keys), ssh-agent, jump hosts | Tested |
| Wrong password, wrong passphrase, timeout, refused, server disconnect | Tested |
| Successful password login | Tested in CI |
| Keyboard-interactive login | Implemented, not tested |
| Host keys: unknown, changed, strict policy, accept once | Tested |
| Terminal: PTY size, resize, UTF-8, exit, `less`, `top`, `nano`, `vi` | Tested |
| Tabs, split panes, find, shared connections | Tested |
| SFTP: files and folders, rename, permissions, cancel | Tested |
| SFTP drag and drop | Implemented, not tested |
| Forwarding: local, remote, SOCKS5 | Tested |
| Connections, groups, tags, history, import and export | Tested |
| Saving secrets | Tested with GNOME Keyring and by hand on Android. KWallet, macOS Keychain and Windows **not tested** |
| Key generation and import (Ed25519, ECDSA, RSA) | Tested; files checked with `ssh-keygen` |
| Backups, migrations, corrupt-database recovery | Tested |
| App lock, command palette, terminal profiles | Tested |
| Android: every page and dialog at phone size, menus, Back | Tested |
| Android: background sessions, files, on-screen keyboard | Checked by hand on an emulator |

## Not done

- Custom terminal colour schemes: only the built-in ones can be chosen.
- Font ligatures: not configured or checked.
- Shortcuts: only the command palette key can be changed.
- Window size and position are not remembered.
- Update checks: there is no update server, so there is no setting either.
- Windows on ARM64: no build is set up.
- Play Store and F-Droid: not set up. The APK is for direct download.
- iOS.

## Known limits

- The SSH library does not support compression. The preference is saved and
  exported, and the editor says that it has no effect.
- No SSH certificates, FIDO security keys, agent forwarding or X11 forwarding.
- App lock hides the window. Sessions keep running, and the database (hosts and
  user names, no secrets) is not encrypted.
- Android: some phone makers stop background apps anyway to save battery. If
  sessions drop, exclude the app from battery optimisation.
- Android: swiping the app away from the recent apps ends its sessions.
- Android: no ssh-agent, no split panes side by side on a narrow screen, and
  files are limited to the app's own folder plus what the system picker gives.
- Linux needs a running Secret Service keyring to save secrets.
- Linux packages built on Debian 13 or Ubuntu 24.04 need glibc 2.38, so they do
  not run on Debian 12 or Ubuntu 22.04.
- Windows and macOS packages are unsigned until certificates are provided.

## Before a release

1. Run `tool/setup_android_signing.sh` once and back up the key it creates.
2. Install each package that CI produces. On macOS, Windows and a real Android
   phone: save a password, restart, and connect with it.
3. Choose a licence. The RPM metadata says "Proprietary" as a stand-in.
4. Optional: get signing certificates for Windows and macOS.
