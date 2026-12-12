# Development status

Last updated: 2026-12-12, version 0.1.0.

**Summary:** every feature below is implemented. On Linux the app builds, runs
and passes its tests, including one that drives the native build with the real
keyring. It has not been built on macOS or Windows yet, so 0.1.0 is not ready to
release.

## Checks

| Check | Result |
| --- | --- |
| `flutter analyze` | No issues |
| `flutter test` (Debian 13, OpenSSH 10.0) | 124 passed, 5 skipped |
| Skipped | `tmux` and `htop` (not installed here), 3 password-login tests (need a server running as root). CI is set up to run all five |
| `flutter build linux --release` | Builds and starts (Debian 13, KDE). Idle: 0% CPU, about 200 MB of memory |
| `flutter test integration_test -d linux` | Passed: native window, GNOME Keyring, connect, full screen, restart, reconnect |
| `flutter build macos`, `flutter build windows` | **Not run**: need those systems, or CI |
| CI and release workflows | **Never run**; only their YAML syntax was checked |
| `.deb`, `.tar.gz` | Built from the real app. The unpacked `.deb` starts; it has not been installed |
| `.rpm`, `.AppImage`, `.dmg`, Windows installer | **Not run** |

## Features

"Tested" means an automated test covers the main behaviour. SSH tests use a real
OpenSSH server.

| Area | State |
| --- | --- |
| Public-key login (plain and encrypted keys), ssh-agent, jump hosts | Tested |
| Wrong password, wrong passphrase, timeout, refused, server disconnect | Tested |
| Successful password login | Implemented; test written, not yet run |
| Keyboard-interactive login | Implemented, not tested |
| Host keys: unknown, changed, strict policy, accept once | Tested |
| Terminal: PTY size, resize, UTF-8, exit, `less`, `top`, `nano`, `vi` | Tested |
| Tabs, split panes, find, shared connections | Tested |
| SFTP: files and folders, rename, permissions, cancel | Tested |
| SFTP drag and drop | Implemented, not tested |
| Forwarding: local, remote, SOCKS5 | Tested |
| Connections, groups, tags, history, import and export | Tested |
| Saving secrets | Tested with GNOME Keyring. KWallet, macOS Keychain and Windows **not tested** |
| Key generation and import (Ed25519, ECDSA, RSA) | Tested; files checked with `ssh-keygen` |
| Backups, migrations, corrupt-database recovery | Tested |
| App lock, command palette, terminal profiles | Tested |

## Not done

- Custom terminal colour schemes: only the built-in ones can be chosen.
- Font ligatures: not configured or checked.
- Shortcuts: only the command palette key can be changed.
- Window size and position are not remembered.
- Update checks: there is no update server, so there is no setting either.
- Windows on ARM64: no build is set up.

## Known limits

- The SSH library does not support compression. The preference is saved and
  exported, and the editor says that it has no effect.
- No SSH certificates, FIDO security keys, agent forwarding or X11 forwarding.
- App lock hides the window. Sessions keep running, and the database (hosts and
  user names, no secrets) is not encrypted.
- Linux needs a running Secret Service keyring to save secrets.
- Linux packages built on Debian 13 or Ubuntu 24.04 need glibc 2.38, so they do
  not run on Debian 12 or Ubuntu 22.04.
- Packages are unsigned until certificates are provided.

## Before a release

1. Build and start the app on macOS and Windows.
2. On each, save a password, restart, and connect with it.
3. Run the CI workflow and install each package it produces.
4. Choose a licence. The RPM metadata says "Proprietary" as a stand-in.
5. Optional: get signing certificates for Windows and macOS.
