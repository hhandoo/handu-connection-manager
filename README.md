<div align="center">

<img src="packaging/linux/icon-256.png" alt="" width="96" height="96">

# Handu Connection Manager

**A fast, private SSH client for Windows, macOS, Linux and Android.**
Terminals, file transfer, port forwarding and a live server monitor in one app.
No account, no cloud, no telemetry: everything stays on your device.

[![Latest release](https://img.shields.io/github/v/release/hhandoo/handu-connection-manager?label=download&color=2563eb)](https://github.com/hhandoo/handu-connection-manager/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/hhandoo/handu-connection-manager/total?color=10b981)](https://github.com/hhandoo/handu-connection-manager/releases)
[![Release build](https://github.com/hhandoo/handu-connection-manager/actions/workflows/release.yml/badge.svg)](https://github.com/hhandoo/handu-connection-manager/actions/workflows/release.yml)
![Platforms](https://img.shields.io/badge/platforms-Windows%20%7C%20macOS%20%7C%20Linux%20%7C%20Android-6b7280)

[**Download**](#download) · [Features](#features) · [User guide](docs/USER_GUIDE.md) · [Install help](docs/INSTALL.md) · [FAQ](docs/FAQ.md) · [Report a bug](https://github.com/hhandoo/handu-connection-manager/issues/new/choose)

<img src="docs/screenshots/terminal.png" alt="Two terminal panes on one SSH connection: a shell on the left, htop on the right" width="900">

</div>

## Why Handu Connection Manager?

- **Everything in one window.** Your servers, their terminals, their files,
  their tunnels and their health, without juggling five tools.
- **Private by design.** The app never talks to a server of ours, because
  there isn't one. The only thing it ever looks up on its own is whether a
  new version is out on GitHub, and you can switch that off.
- **Safe by default.** Passwords and keys live in your system's keychain,
  never in a plain file. Every server's identity is checked on every
  connection. Risky commands ask before they run.
- **The same app everywhere.** One design on Windows, macOS, Linux and
  Android, with a real phone layout and an extra row of terminal keys on
  Android.
- **Free, with the source in the open.** Read the code, build it yourself,
  suggest changes.

## Features

### An overview of everything

SSH and SFTP connections, open sessions, running transfers, favourites and
recent activity on one page, with light, dark and system themes.

<img src="docs/screenshots/overview.png" alt="The overview page with SSH and SFTP counts, recent connections and recent activity" width="900">

### Connections, organised

Groups, tags, favourites, environments (production, staging…) and instant
search. Import your existing `~/.ssh/config`, including `Include`,
`ProxyJump` and `IdentityFile`. Jump hosts, keep-alives and per-server
startup commands are built in.

<img src="docs/screenshots/connections.png" alt="The connection list with groups, tags and environments" width="900">

### A terminal that keeps up

Tabs, split panes that share one connection, find, zoom, themes and
automatic reconnect. Full-screen programs such as `htop`, `vim`, `nano` and
`less` work as they should, in colour and with full UTF-8.

### Files, side by side

SFTP connections of their own, kept apart from SSH connections, each with its
start folders and transfer preferences. A two-pane browser: your computer on
the left, the server on the right. Drag files between them or from your file
manager, with a transfer queue you can filter, cancel and retry, rename,
delete, new folders and permissions. Folder sizes are measured only when you
ask, with progress and a cancel button.

<img src="docs/screenshots/sftp.png" alt="The SFTP browser with a local folder and a server folder side by side" width="900">

<img src="docs/screenshots/sftp-connections.png" alt="Saved SFTP connections with favorites, groups and when each was last opened" width="900">

### Server monitor

Live CPU, memory, disk, network and load for your Linux servers, read over
the SSH connection you already have: nothing to install on the server.
Per-processor usage, the busiest processes, history up to 7 days, side-by-side
comparison and CSV or JSON export.

<img src="docs/screenshots/server-monitor.png" alt="The server monitor showing live CPU, memory, network and load charts" width="900">

### Port forwarding

Local, remote and dynamic (SOCKS5) tunnels, saved per server and started with
one click, or automatically when you connect.

<img src="docs/screenshots/port-forwarding.png" alt="Saved local, remote and SOCKS5 tunnels" width="900">

### Snippets and the command palette

Save the commands you type every day, with fill-in placeholders such as
`{{service:nginx}}`. Run them in a terminal, or as a background job on any
server. Press <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>K</kbd> (<kbd>⌘</kbd>+<kbd>K</kbd>
on a Mac) to reach any server, page or action by typing.

<table>
<tr>
<td><img src="docs/screenshots/snippets.png" alt="Saved snippets with placeholders"></td>
<td><img src="docs/screenshots/command-palette.png" alt="The command palette filtering servers"></td>
</tr>
</table>

### Security you can check

<img src="docs/screenshots/host-key.png" alt="The host key check shown on the first connection to a server" width="900">

- Secrets (passwords, private keys, passphrases) are kept only in the
  operating system's credential store: Windows Credential Manager, macOS
  Keychain, GNOME Keyring or KWallet, or the Android Keystore.
- Host keys are verified on every connection. A changed key is a hard stop
  with both fingerprints shown, never a "connect anyway".
- Generate Ed25519, ECDSA or RSA keys, or import your own, with or without a
  passphrase.
- App lock, and exports that can only include secrets when encrypted
  (AES-256-GCM with an Argon2id key).
- An activity history of what you ran and changed, kept on your device.

More in [SECURITY.md](SECURITY.md).

### Light or dark, desktop or phone

<table>
<tr>
<td width="62%"><img src="docs/screenshots/connections-light.png" alt="The connection list in the light theme"></td>
<td><img src="docs/screenshots/phone-connections.png" alt="The phone layout"></td>
<td><img src="docs/screenshots/phone-terminal.png" alt="A terminal on a phone, with the extra key row"></td>
</tr>
</table>

### And more

- **Dashboard** with your recent and favourite servers and what is running.
- **Endpoints**: save the web services your servers run and check them in
  one click, including self-signed HTTPS certificates you choose to trust.
- **Jobs**: run a command on a server in the background, with a time limit,
  cancel and retry.
- **Backups**: export your servers, keys and snippets to one file, or back up
  the whole database.
- **In-app updates**: the app tells you when a new version is out, downloads
  it, checks its checksum and installs it for you.

## Download

Get the latest version from the
[**releases page**](https://github.com/hhandoo/handu-connection-manager/releases/latest).

| Your system | Download |
| --- | --- |
| Windows 10 or 11 (64-bit) | `…-windows-x64-setup.exe` |
| macOS 12 or later (Intel and Apple Silicon) | `…-macos.dmg` |
| Android 7 or later | `…-android.apk` |
| Ubuntu 24.04+, Debian 13+ | `…-linux-x64.deb` |
| Fedora | `…-linux-x64.rpm` |
| Any other Linux | `…-linux-x64.AppImage` or `.tar.gz` |

The app isn't sold through an app store, so your system asks you to confirm
the first time you open it. [INSTALL.md](docs/INSTALL.md) shows what to click
on each system, and how to check a download against `SHA256SUMS`.

Once installed, the app keeps itself up to date: it checks for a new version
about once a day and asks before installing anything.

## Getting started

1. Open the app and click **New** (or press <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>N</kbd>).
2. Enter the server's address and your user name, and choose a password or a key.
   Already use OpenSSH? Click **Import** and pick your `~/.ssh/config` instead.
3. Double-click the server to connect. The first time, check the fingerprint
   the app shows you and click **Trust & connect**.

The [user guide](docs/USER_GUIDE.md) covers everything else, including
keyboard shortcuts.

## Privacy

Handu Connection Manager has no account, no analytics, no crash reporting and
no servers of its own. Your connections, settings and history are stored in a
database on your device, and your secrets in your system's credential store.
The app only connects to the servers you tell it to, and to GitHub to check
for updates (Settings → About lets you turn that off).
[docs/NETWORK_OPERATIONS.md](docs/NETWORK_OPERATIONS.md) lists every network
call in the code.

## Documentation

| For | Read |
| --- | --- |
| Using the app | [User guide](docs/USER_GUIDE.md) · [Installing](docs/INSTALL.md) · [FAQ and troubleshooting](docs/FAQ.md) |
| Security | [SECURITY.md](SECURITY.md): the security model, and how to report a vulnerability |
| Contributing | [CONTRIBUTING.md](CONTRIBUTING.md) · [DEVELOPMENT.md](DEVELOPMENT.md): setup, tests, database changes |
| How it's built | [ARCHITECTURE.md](ARCHITECTURE.md) · [docs/DATABASE_SCHEMA.md](docs/DATABASE_SCHEMA.md) · [docs/PROTOCOL_ARCHITECTURE.md](docs/PROTOCOL_ARCHITECTURE.md) |
| Where it's going | [PRODUCT_VISION.md](PRODUCT_VISION.md) · [IMPLEMENTATION_ROADMAP.md](IMPLEMENTATION_ROADMAP.md) · [FEATURE_MATRIX.md](FEATURE_MATRIX.md) · [DEVELOPMENT_STATUS.md](DEVELOPMENT_STATUS.md) |
| Maintainers | [docs/RELEASING.md](docs/RELEASING.md) · [docs/PACKAGING.md](docs/PACKAGING.md) · [docs/BRANDING.md](docs/BRANDING.md) |

## Build it yourself

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.50 or later.

```bash
git clone https://github.com/hhandoo/handu-connection-manager.git
cd handu-connection-manager
flutter pub get
flutter run -d linux   # or macos, windows, or a connected Android device
```

Linux and Android need a few more tools first; see [DEVELOPMENT.md](DEVELOPMENT.md).

## Contributing

Bug reports, ideas and pull requests are welcome. Start with
[CONTRIBUTING.md](CONTRIBUTING.md). If the app is useful to you, a ⭐ on
GitHub helps other people find it.

## Author

Made by **Harsh Handoo**: [@hhandoo](https://github.com/hhandoo) ·
[handoo.harsh@gmail.com](mailto:handoo.harsh@gmail.com)
