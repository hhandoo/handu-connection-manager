# Privacy

handuLINK is a program that runs on your device. There is no handuLINK
account, server, analytics, crash reporting or remote configuration, so the
developer receives nothing about you or the way you use the app. This page
says what the app keeps on your device, what it sends over the network, and
how to remove it. It describes version 0.4 of the app; the
[network list](docs/NETWORK_OPERATIONS.md) and [SECURITY.md](SECURITY.md)
give the technical detail.

## What leaves your device

**Only what you ask for, plus one update check.**

| When | Where it goes | What is sent |
| --- | --- | --- |
| About once a day, and when you press **Check now** (Settings → About; on by default, the first check a minute after the app starts) | `api.github.com`, for the latest release of this app | A request with the fixed user agent `handuLINK-Update`. Nothing in it identifies you, your computer or your installation, but GitHub sees your IP address and the time, as with any web request. Turn **Check for new versions** off to stop it |
| When you press **Update now** | `github.com` release downloads | The download request. The file is checked against the release's checksums before it is installed |
| When you connect, browse files, run a tunnel, monitor a server or check an endpoint | The servers, proxies and endpoints you saved | What the protocol needs: your user name and the credential you chose for SSH, the commands you type, the files you transfer. Every SSH server sees the client name `handuLINK`, and endpoint checks use the user agent `handuLINK-Check`. Telnet and serial lines are unencrypted |
| When you import from a cloud provider or run Ansible | The `aws`, `doctl`, `az` or `ansible` programs installed on your computer, with your own sign-in | Read-only listing commands for cloud import, with the tools' own telemetry turned off; the playbook you chose for Ansible |
| When you open a link (About page, an endpoint, a release page) | Your browser or mail app | The link |
| When you copy, save or export something | Your clipboard, or the file you choose | Exactly what you copied or exported |

The app reconnects on its own after a dropped connection (Settings, on by
default), to the same server.

## What the app keeps on your device

Everything below is in the app's data folder; **Settings → Backup & data**
shows its path. The database is a SQLite file named
`handu_connection_manager.sqlite`, and it is **not encrypted**: protect it
with your system's disk encryption and account password.

| What | Kept | Default | How to remove it |
| --- | --- | --- | --- |
| Connections, SFTP records, groups, snippets, tunnels, proxies, endpoints, terminal profiles, trusted host keys | Until you delete them | | Delete them in the app |
| Settings, including the open tabs and layout | Until you change them | | Settings |
| Connection history (which server, address, port and user name, when) | 90 days, the same as activity; kept after the connection is deleted until then | On | Settings → History → **Clear connection history** |
| Activity (what you did and what the app did, such as connections, transfers and changes; it can contain host names, user names and file paths) | 90 days (Settings → History → **Keep activity for**) | On | Settings → History: turn off **Record activity**; **Clear history** on the Activity page |
| Output of commands the app ran for you (server tasks), with secrets removed | 30 days after they finish | On | Deleted automatically |
| Server monitor readings | 7 days (Settings → History) | Only for servers you monitor | Deleted automatically |
| Typed command history | Up to 1,000 commands per server, 90 days | **Off**; only for servers you choose | **Clear all history…**, which also deletes its key |
| Log files (`logs/handu-link.log`, at most 3 files of 1 MB), with secrets removed but host, user and connection names and file paths kept | Until they rotate | On | Settings → Diagnostics: turn the log off or delete it |
| Safety copies of the database: the 3 newest made before an upgrade, and the 3 newest set aside before a restore or after damage | Until replaced by newer ones | Made automatically | Delete them from the data folder |
| On Android, the **Phone files** folder | Until you delete the files | | The app's file browser |

Typed command history is encrypted (AES-256-GCM) with a key kept in your
credential store. Lines typed at password prompts, lines that look like they
hold a secret, full-screen programs, Telnet and serial sessions are never
recorded.

## Passwords, keys and other secrets

Passwords, private keys, passphrases, proxy passwords, secret environment
variables and the command history key are never stored in the database,
the settings or the logs. They are kept in your system's secure storage,
under the name `io.github.hhandoo.handu_connection_manager`:

| System | Where |
| --- | --- |
| macOS | Your login Keychain |
| Linux | The Secret Service (GNOME Keyring, KWallet, KeePassXC), through libsecret. Without one, the app opens but cannot save secrets: you type them when asked or use the SSH agent. It never falls back to a plain file |
| Android | App storage encrypted with a key held in the Android Keystore |
| Windows | A file in the app's data folder encrypted with DPAPI for your Windows account, with a backup copy |

## Exports, backups and reports

- **Export** writes the file you choose. A plain export contains no saved
  passwords, keys, passphrases or secret variables, but text you typed
  yourself (snippets, startup commands, other variable values) is exported
  as written. To include secrets, the export must be encrypted with a
  passphrase of at least 12 characters (AES-256-GCM, Argon2id).
- **Back up database** copies the whole database except typed command
  history: activity and connection history are included.
- **Diagnostics** builds a report from the log, with secrets removed. It still
  contains the database path, host names, user names, connection names and
  file paths. It leaves your device only if you copy or save it; read it
  before you post it anywhere public.
- On Linux and macOS the app makes its data folder, logs, backups and the
  files it saves readable only by you, where the file system allows it. On
  Windows and Android it relies on the per-user folder's own permissions.
- Android's cloud backup and device-to-device transfer are turned off for the
  app.

## App lock and biometrics

The optional app lock hides the window behind a passphrase. It is a gate in
the app, not encryption: the database stays unencrypted. Only a verifier of
the passphrase (Argon2id) is stored, in the credential store. With biometric
unlock, your system checks the fingerprint or face and tells the app only
whether it matched; no biometric data reaches the app.

## Permissions

| System | What the app may ask for |
| --- | --- |
| Android | Internet; a foreground service and notifications, to keep sessions open in the background (notifications are marked private on the lock screen); installing packages, only for its own updates; biometrics, only if you turn on biometric unlock. No storage, location, contacts or camera permission |
| macOS | Local network access, the first time you connect to a server on your network, and Touch ID if you turn on biometric unlock. The app is not sandboxed |
| Linux | None. At start it asks the session bus whether a Secret Service is running. The `.deb` and `.rpm` register `handulink://` links, which do nothing until you turn them on |
| Windows | None |

## Limits

- Anyone who can use your unlocked computer account can usually read your
  credential store and the database. Lock your computer, and use the app lock.
- Text you copy goes to the system clipboard, and the app does not clear it;
  clipboard history and sync tools can keep it.
- On Android, the app does not block screenshots or screen recording, and the
  recent-apps screen can show a picture of a terminal before the lock hides it.
- The servers you connect to keep their own logs (for example of your logins
  and commands). The app cannot see or remove them.

## Removing your data

Uninstalling removes the program but not your data. To remove that too:

1. Delete the data folder shown in **Settings → Backup & data** (on Windows
   this also removes the secrets file).
2. Delete the entries named `io.github.hhandoo.handu_connection_manager` from
   your credential store (Keychain Access on macOS, Seahorse or KWallet
   Manager on Linux). On Android, uninstalling removes them.
3. Delete any exports, backups or reports you saved elsewhere.

## Questions

Ask in a [GitHub issue](https://github.com/hhandoo/handu-link/issues), or,
for anything you'd rather not post publicly, by email to the address in
[SECURITY.md](SECURITY.md).
