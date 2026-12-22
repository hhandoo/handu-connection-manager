<div align="center">

<img src="assets/branding/logo.png" alt="handuLINK logo" width="120" height="120">

# handuLINK

**A fast, private SSH client for Windows, macOS, Linux and Android.**
Terminals, file transfer, port forwarding and a live server monitor in one app.
No account, no cloud, no telemetry. Your servers, settings and secrets stay on your device.

[![Latest release](https://img.shields.io/github/v/release/hhandoo/handu-link?label=download&color=2563eb)](https://github.com/hhandoo/handu-link/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/hhandoo/handu-link/total?color=10b981)](https://github.com/hhandoo/handu-link/releases)
[![Release build](https://github.com/hhandoo/handu-link/actions/workflows/release.yml/badge.svg)](https://github.com/hhandoo/handu-link/actions/workflows/release.yml)
![Platforms](https://img.shields.io/badge/platforms-Windows%20%7C%20macOS%20%7C%20Linux%20%7C%20Android-6b7280)

[**Download**](#download) · [Features](#features) · [User guide](docs/USER_GUIDE.md) · [Install help](docs/INSTALL.md) · [FAQ](docs/FAQ.md) · [Report a bug](https://github.com/hhandoo/handu-link/issues/new/choose)

<img src="docs/screenshots/terminal.png" alt="Two terminal panes on one SSH connection: a shell on the left, htop on the right" width="900">

</div>

## Why handuLINK?

- **Everything in one window.** Your servers, their terminals, their files,
  their tunnels and their health, without juggling five tools.
- **Private by design.** The app never talks to a server of ours, because
  there isn't one. The only thing it ever looks up on its own is whether a
  new version is out on GitHub, and you can switch that off.
- **Safe by default.** Passwords and keys live in your system's secure
  storage (the Keychain on macOS, the Secret Service on Linux,
  Keystore-protected storage on Android, a DPAPI-encrypted file on Windows),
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

- **Group settings**: give a group a username, login, jump host, proxy,
  variables or command policy once, and let its connections use them.
- **Proxies**: reach servers through a SOCKS5 proxy (Tor included) or an HTTP
  CONNECT proxy. A failing proxy stops the connection; it never goes direct.
- **Environment variables** per connection or group, with secret values kept
  in your credential store (the server must allow them with `AcceptEnv`).

<img src="docs/screenshots/connections.png" alt="The connection list with groups, tags and environments" width="900">

### A terminal that keeps up

Tabs, split panes that share one connection, find, zoom, themes and
automatic reconnect. Full-screen programs such as `htop`, `vim`, `nano` and
`less` work as they should, in colour and with full UTF-8.

- **Command history and suggestions**: off by default. Turn it on per server
  and the commands you run are kept encrypted on your device, for search and
  suggestions (<kbd>Ctrl</kbd>+<kbd>Space</kbd>). Password prompts are never
  kept, and a best-effort filter skips lines that look like they hold a
  secret; start a line with a space to keep it out for certain.
- **Telnet and serial consoles** in the same tabs: Telnet directly or through
  an SSH connection, clearly marked as not encrypted, and serial ports on
  Windows, macOS and Linux (not Android yet).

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
comparison and CSV, JSON or Markdown export.

<img src="docs/screenshots/server-monitor.png" alt="The server monitor showing live CPU, memory, network and load charts" width="900">

### Port forwarding

Local, remote and dynamic (SOCKS5) tunnels, saved per server and started with
one click, or automatically when you connect.

<img src="docs/screenshots/port-forwarding.png" alt="Saved local, remote and SOCKS5 tunnels" width="900">

### Snippets and the command palette

Save the commands you type every day, with fill-in placeholders such as
`{{service:nginx}}`. Run them in the focused terminal with one click, or on
several servers at once, with each server's command policy checked first and
the output of each shown side by side. Press <kbd>Ctrl</kbd>+<kbd>Shift</kbd>+<kbd>K</kbd> (<kbd>⌘</kbd>+<kbd>K</kbd>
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
  operating system's credential store: the macOS Keychain, the Secret Service
  on Linux (GNOME Keyring, KWallet, KeePassXC), Android Keystore-encrypted
  storage, or on Windows a file encrypted with DPAPI for your account.
- Host keys are verified on every connection. A changed key is a hard stop
  with both fingerprints shown, never a "connect anyway".
- Generate Ed25519, ECDSA or RSA keys, or import your own, with or without a
  passphrase. Attach SSH certificates, and use FIDO2 security keys through
  your SSH agent.
- Agent forwarding is off unless you turn it on for a connection, can ask
  before each key is used, and every use is recorded.
- App lock, with Touch ID, Windows Hello or fingerprint unlock once the
  passphrase has been typed after the app starts, and exports that can only
  include secrets when encrypted (AES-256-GCM with an Argon2id key).
- An activity history of your connections, host key decisions, transfers,
  tunnels and changes, kept on your device.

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

- **Activity**: a searchable history of connections, host key decisions,
  transfers, tunnels and changes, kept on your device and exportable as CSV
  or JSON.
- **Endpoints**: save the web services your servers run and check them in
  one click, including self-signed HTTPS certificates you choose to trust.
- **Backups**: export your servers, keys and snippets to one file, or back up
  the whole database.
- **Cloud import** (desktop): list your servers through the `aws`, `doctl` or
  `az` command-line tool you are already signed in to, and save the ones you
  pick. The app stores no cloud keys.
- **Ansible** (Linux and macOS): run a playbook on your saved servers, in
  check mode by default, with host keys checked against the ones you trusted
  in the app. Key and agent logins only.
- **Launch links**: open a saved connection from the command line
  (`--open <name>`, for example `handu-link --open web-01` with the Linux
  packages), or with a `handulink://` link on Linux and Windows (off until
  you turn it on). The app always asks before opening one.
- **In-app updates**: the app tells you when a new version is out, downloads
  it, checks its checksum and installs it for you.

## Download

Get the latest version from the
[**releases page**](https://github.com/hhandoo/handu-link/releases/latest).

| Your system | Download |
| --- | --- |
| Windows 10 or 11 (64-bit) | `…-windows-x64-setup.exe` |
| macOS 12 or later (Intel and Apple Silicon) | `…-macos.dmg` |
| Android 7 or later | `…-android.apk` |
| Ubuntu 22.04+, Debian 12+ | `…-linux-x64.deb` |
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

handuLINK has no account, no analytics, no crash reporting and
no servers of its own. Your connections, settings and history are stored in a
database on your device, and your secrets in your system's credential store.
The app only connects to the servers you tell it to (directly, or through
the proxy you chose), and to GitHub to check for updates (Settings → About
lets you turn that off). Command history is off until you turn it on, stays
encrypted on your device and is never put in the backups and exports you make.
Cloud import and Ansible run the programs installed on your computer, with
your own sign-in, only when you ask.
[PRIVACY.md](PRIVACY.md) says what the app stores, where, for how long and
how to delete it, and [docs/NETWORK_OPERATIONS.md](docs/NETWORK_OPERATIONS.md)
lists every network call in the code.

## Documentation

| For | Read |
| --- | --- |
| Using the app | [User guide](docs/USER_GUIDE.md) · [Installing](docs/INSTALL.md) · [FAQ and troubleshooting](docs/FAQ.md) |
| Security and privacy | [SECURITY.md](SECURITY.md): the security model, and how to report a vulnerability · [PRIVACY.md](PRIVACY.md): what is stored, what leaves your device |
| Contributing | [CONTRIBUTING.md](CONTRIBUTING.md) · [DEVELOPMENT.md](docs/DEVELOPMENT.md): setup, tests, database changes |
| How it's built | [ARCHITECTURE.md](docs/ARCHITECTURE.md) · [docs/DATABASE_SCHEMA.md](docs/DATABASE_SCHEMA.md) · [docs/PROTOCOL_ARCHITECTURE.md](docs/PROTOCOL_ARCHITECTURE.md) |
| Where it's going | [PRODUCT_VISION.md](docs/project/PRODUCT_VISION.md) · [IMPLEMENTATION_ROADMAP.md](docs/project/IMPLEMENTATION_ROADMAP.md) · [FEATURE_MATRIX.md](docs/project/FEATURE_MATRIX.md) · [DEVELOPMENT_STATUS.md](docs/project/DEVELOPMENT_STATUS.md) |
| Maintainers | [docs/RELEASING.md](docs/RELEASING.md) · [docs/PACKAGING.md](docs/PACKAGING.md) · [docs/BRANDING.md](docs/BRANDING.md) · [docs/COMPLIANCE.md](docs/COMPLIANCE.md) |

## Build it yourself

You need [Flutter](https://docs.flutter.dev/get-started/install) 3.50.3 or later.

```bash
git clone https://github.com/hhandoo/handu-link.git
cd handu-link
flutter pub get
flutter run -d linux   # or macos, windows, or a connected Android device
```

Linux and Android need a few more tools first; see [DEVELOPMENT.md](docs/DEVELOPMENT.md).

## Contributing

Bug reports, ideas and pull requests are welcome. Start with
[CONTRIBUTING.md](CONTRIBUTING.md). If the app is useful to you, a ⭐ on
GitHub helps other people find it.

## Licence

handuLINK is licensed under the [Apache License 2.0](LICENSE); see also
[NOTICE](NOTICE). It is built from, and ships, other people's open-source
software, fonts and icons, each under its own licence:
[THIRD_PARTY_NOTICES.txt](THIRD_PARTY_NOTICES.txt) lists them all, and the app
shows them under **Settings → About → Open-source licences**. The licence does
not grant permission to use the handuLINK name or logo (section 6).

## Author

Made by **Harsh Handoo**: [@hhandoo](https://github.com/hhandoo) ·
[handoo.harsh@gmail.com](mailto:handoo.harsh@gmail.com)
