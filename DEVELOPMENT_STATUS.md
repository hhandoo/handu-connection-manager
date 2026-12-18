# Development status

Last updated: 2026-12-13, version 0.2.0.

**Summary:** every feature below is implemented on Linux, macOS, Windows and
Android. Linux and Android have been used by hand as well as tested. The macOS
and Windows builds pass their tests and package in CI, but nobody has used them
on a real computer yet. Released versions: 0.1.0 and 0.2.0
([releases](https://github.com/hhandoo/handu-connection-manager/releases)).

Work toward the infrastructure workstation ([PRODUCT_VISION.md](PRODUCT_VISION.md))
is under way: phase 1 steps 1.1 to 1.11 and phase 2 steps 2.1 and 2.2 of
[IMPLEMENTATION_ROADMAP.md](IMPLEMENTATION_ROADMAP.md) are done and listed under
"Phase 1 foundations" and "Phase 2" below. It was released in 0.2.0, but the
running app has not been tried by hand yet (only through automated tests and
their screenshots); [FEATURE_MATRIX.md](FEATURE_MATRIX.md) tracks every row.

## Checks

| Check | Result |
| --- | --- |
| `flutter analyze` | No issues |
| `flutter test` (Debian 13, OpenSSH 10.0) | 144 passed, 5 skipped (version 0.1.0) |
| `flutter test` (Ubuntu 24.04, OpenSSH 9.6) | 606 passed, 4 skipped (with the phase 1 work, phase 2 steps 2.1 and 2.2, and in-app updates; the 4th skip is the screenshot run, which needs `tool/screenshots.sh`) |
| Skipped here, run in CI | 3 password-login tests (they need a server that checks passwords) |
| Linux | Builds and starts (Debian 13, KDE). `flutter test integration_test -d linux` passed: native window, GNOME Keyring, connect, restart, reconnect |
| macOS, Windows | Build, tests and packaging passed in CI for the desktop version. Not used by hand |
| Android | Release build on an Android 16 emulator, by hand; see below. Not tried on a real phone |
| Release workflow | Ran on GitHub for 0.2.0 (every push to `main` releases): all four platforms built and published with `SHA256SUMS`. Installing an update over a real installation has not been tried yet; the first chance is 0.2.1 |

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
| SFTP connections saved separately from SSH connections (database version 3): list, search, favorites, editor, test connection, backups | Tested (unit, widget, OpenSSH) |
| Folder size on request: progress, cancel, unreadable folders, symlink loops, cached results | Tested (unit, widget, OpenSSH) |
| Terminal clipboard: <kbd>Ctrl</kbd>+<kbd>C</kbd> copies a selection or interrupts, <kbd>Ctrl</kbd>+<kbd>V</kbd>, context menu, toolbar | Tested (unit, widget). macOS shortcuts tested only as key logic |
| Transfer panel views, retry, time left; transfers at once from Settings | Retry and limits tested as units; the panel checked in widget tests of every page |
| Forwarding: local, remote, SOCKS5 | Tested |
| Connections, groups, tags, history, import and export | Tested |
| Saving secrets | Tested with GNOME Keyring and by hand on Android. KWallet, macOS Keychain and Windows **not tested** |
| Key generation and import (Ed25519, ECDSA, RSA) | Tested; files checked with `ssh-keygen` |
| Backups, migrations, corrupt-database recovery | Tested |
| App lock, command palette, terminal profiles | Tested |
| Android: every page and dialog at phone size, menus, Back | Tested |
| Android: background sessions, files, on-screen keyboard | Checked by hand on an emulator |

## Phase 1 foundations (released in 0.2.0)

| Area | State |
| --- | --- |
| Local-only: inventory of every network call, offline start with sockets trapped, local-endpoint policy | Tested |
| Shell quoting, input validators, command risk classification, path guard against `../` in downloads | Tested |
| Platform capabilities (Settings → Platform) | Tested |
| Running commands over SSH: output limits, time limits, cancel, sudo with a password that never appears on a command line; a stopped command's process group is killed on the server | Tested against OpenSSH with a stand-in `sudo` |
| Database version 2 with a copy of the old database before upgrading | Tested: every v1 row kept, three copies kept |
| Activity history: recording, search, filters, details, CSV and JSON export, retention, off switch | Tested (unit, widget, OpenSSH) |
| Background jobs: Jobs page, snippets run on a chosen server, cancel, time limit, retry rules, interrupted jobs after a crash | Tested (unit, widget) |
| Closing the app stops running jobs and closes connections | Tested in a widget test; not yet checked by hand on each desktop system |
| Endpoints page: saved HTTP and HTTPS services, check, check all, open in the browser; addresses with passwords or tokens refused; in backups | Tested (unit, widget, local HTTP and TLS servers) |
| Trusting a self-signed certificate by its SHA-256, compared with the server's own certificate before anything is sent; changed certificates refused | Tested with openssl-made certificates, including a pinned authority that must not vouch for another certificate |
| "Check reachability" of a saved connection: SSH version and connect time without logging in; through jump hosts, the first hop | Tested (unit, widget, OpenSSH) |
| Terminal reconnect waits: 2 s doubling to at most a minute, with jitter (was unbounded) | Tested (unit) |
| Sidebar sections fold from their heading and stay folded; a folded section still shows the open page and how much live work it hides | Tested (widget, desktop and phone menu) |
| Shared widgets for the coming modules: time-series chart with tooltip, keyboard and table view; sparkline; usage bar; sortable table; stat tile; loading skeleton | Tested (unit, widget) and looked at in light and dark. The Server Monitor (step 2.2) uses all of them |
| Log file: the redacted log also goes to `logs/` in the data folder, at most 3 files of 1 MB; Diagnostics shows earlier sessions, can turn the file off and delete it; the report includes earlier sessions and leaves the computer only when copied or saved | Tested (unit, widget with real files); looked at in light and dark. Not yet checked by hand after a real crash |
| Redaction of long texts: a 20 KB hex dump took 3 s (time grew with the square of the length); now milliseconds, and a log record redacts at most 32,000 characters | Tested (unit) |
| Commands from the app, per saved server: ask before changes (default), read-only, or off. The run dialog shows what a command can do and offers "Approve and run"; the job checks again before sending; "Run again" asks again; an import never loosens a server's setting | Tested (unit, widget, OpenSSH). Background commands are the only commands the app runs outside a terminal so far |
| Fixed: on a phone that opened on a page without a connection list (Snippets, Settings), "Run in the background" said "Save a connection first." and the command palette listed no connections or snippets the first time; both now read the saved lists from the database. The palette problem was in 0.1.0 | Tested (phone widget tests) |

## Phase 2 (released in 0.2.0)

| Area | State |
| --- | --- |
| Monitoring data from Linux servers over SSH (step 2.1): one read-only script per poll reads CPU (all and per processor, steal, I/O wait), memory and swap, load, uptime, network counters, filesystems with inodes, temperatures and every process. Rates come from the server's own clock, a restart is noticed, and other systems are named and reported as not supported | Tested (unit; the real scripts through `sh` on this computer; OpenSSH) |
| Server Monitor page (step 2.2, Infrastructure → Server monitor, or "Monitor" on a connection): an overview of up to 8 watched servers with their figures, sparklines and fullest disk; a server's page with tiles, CPU, memory, network and load charts, System and Processors cards, disks, interfaces with errors and drops, temperatures, and a sortable process table that is read only while it is open | Tested (unit with fake time, widget at desktop and phone sizes in dark and light, OpenSSH); looked at in screenshots |
| Polling: every 2 to 60 seconds (default 5), one poll at a time per server. Nothing is polled while the app is hidden or minimised, after leaving the page, or while paused; a server set to Off is never connected. Network failures are retried after 5 s, doubling to a minute; a refused login or host key stops polling until Retry | Tested (unit with fake time, widget, OpenSSH) |
| History, comparison and export: one averaged sample a minute per polled server in the local database, kept 7 days by default (Settings); charts for 1 hour to 7 days; up to 4 servers compared on one chart from saved history, without connecting; the live window or a range exported as CSV, JSON or a Markdown summary, saved where the user chooses, with figures and the server name only | Tested (unit, widget) |
| Updates (Settings → About → Updates): about once a day, starting a minute after the app opens, the app asks GitHub for the latest release and shows a banner when it is newer ("Update now", "What's new", "Later", "Skip this version"; "Check now" in Settings; the check can be turned off). "Update now" downloads the file for this kind of installation, checks it against the release's SHA256SUMS, and puts it in place: the Windows installer runs silently and restarts the app; on macOS the app bundle, on Linux the AppImage or the archive's folder is replaced after the app closes, and the new version starts; .deb and .rpm installs ask for the administrator's password; Android hands the APK to the system installer. A copy run from source opens the release page instead | Check, banner, skipping, download and checksum tested (unit, widget). **Replacing the installed version has not been tried on any real installation yet**; it needs a published release to try against |
| Fixed: the first lines of a failed command's error output were shown in error messages as the server sent them; characters that reorder text or move the cursor are now replaced, as for other text from servers | Tested (unit) |
| A server set to Off is not polled. The scripts are read-only, read no command lines or environments, and run under time and size limits; `df` cannot hang a poll | Tested (unit, OpenSSH) |
| Names that other people on a server choose cannot pass for other entries: a program that renames itself with a line break cannot pose as another process or hide one, and a FUSE mount point cannot add a made-up disk row. Text from servers (process names, mount points, SSH greetings, HTTP status text) is shown without control characters or characters that reorder text | Tested (unit, and a process renamed on this computer) |

Recorded activity: connections, drops and failed logins, host key decisions,
transfers, port forwards, jobs, credential and key changes, connection changes,
export, import and database backup, endpoint changes and checks, reachability
checks, and certificates trusted or forgotten. Typed terminal input is never
recorded.

## Not done

- Custom terminal colour schemes: only the built-in ones can be chosen.
- Font ligatures: not configured or checked.
- Shortcuts: only the command palette key can be changed.
- Window size and position are not remembered.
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
- Server Monitor: Linux servers only. History is recorded only while a server
  is on screen in the Server Monitor (there is no background collection), so
  it has gaps for the time nobody watched. Hardware details that need root
  (serial numbers, some firmware fields) are not read, and temperatures appear
  only where the kernel exposes sensors. Alerts are not implemented yet.
- Linux packages built on Debian 13 or Ubuntu 24.04 need glibc 2.38, so they do
  not run on Debian 12 or Ubuntu 22.04.
- Windows and macOS packages are unsigned until certificates are provided.

## Before a release

1. Run `tool/setup_android_signing.sh` once and back up the key it creates.
2. Install each package that CI produces. On macOS, Windows and a real Android
   phone: save a password, restart, and connect with it.
3. Choose a licence. The RPM metadata says "Proprietary" as a stand-in.
4. Optional: get signing certificates for Windows and macOS.
