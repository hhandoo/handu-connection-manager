# Security

handuLINK holds the keys to people's servers, so security
problems are treated as the most urgent kind of bug.

## Reporting a vulnerability

Please **don't open a public issue** for a security problem. Instead:

- Use GitHub's private reporting: the **Report a vulnerability** button on the
  [Security tab](https://github.com/hhandoo/handu-link/security/advisories/new), or
- email [handoo.harsh@gmail.com](mailto:handoo.harsh@gmail.com) with
  "Security" in the subject.

Include what you found, how to reproduce it, the app version (Settings →
About) and your operating system. You'll get a reply within a few days. Once a
fix is released, you'll be credited in the release notes unless you'd rather
not be.

Only the [latest release](https://github.com/hhandoo/handu-link/releases/latest)
receives security fixes. While update checks are on, the in-app updater
offers them; otherwise download them from the releases page.

## How the app protects you

| Risk | What the app does |
| --- | --- |
| Secrets on disk | Passwords, private keys, passphrases, proxy passwords, secret environment variables and the command history key are stored only in the operating system's credential store: the macOS login Keychain, the Secret Service on Linux (through libsecret), Android storage encrypted with a key held in the Android Keystore, and on Windows a file in the user's data folder encrypted with DPAPI for that Windows account (the app keeps a backup copy of it and takes a lock around changes, so a crash or a second copy of the app cannot wipe it). The database holds references to them, never the values; a test checks every table. If no credential store is available, saving fails: there is no plain-text fallback |
| Someone intercepting the connection | Every server's host key is checked on every connection. An unknown key needs your decision; a changed key, or a key of a type not trusted before, shows a warning and offers only to abort or to trust the new key deliberately, never to connect anyway. The app asks servers for key types it already trusts first, as OpenSSH does, so that warning is never routine. Under the strict policy all three are refused. Keys marked `@revoked` are refused everywhere, and a host name with pattern characters (`*`, `?`, `,`, `!`) is never trusted |
| Self-signed HTTPS services | Trusted only by the exact certificate's SHA-256 fingerprint, compared before anything is sent; a changed certificate is refused, even one the system would trust. Certificate checks are never turned off |
| Exports and backups | Plain exports contain no saved passwords, keys, passphrases or secret variables; text you typed yourself (snippets, startup commands, other variable values) is exported as written. Including secrets requires encryption: AES-256-GCM, with the key derived from your passphrase by Argon2id. On Linux and macOS the app makes its data folder, logs, backups and the files it saves readable only by you, where the file system allows it |
| Importing a file | You see what a file holds before anything is written. Records you already have are kept unless you choose to replace them, host keys in the file are trusted only if you tick the box, forwarding rules come in stopped and listening on this machine only, and a saved password or key is never linked to another server. A database backup is restored only if it holds nothing but the app's own tables |
| Phone backups | Android's cloud backup is turned off for the app, so your servers aren't copied to Google |
| Logs and bug reports | Messages pass through a redaction filter before they are logged. The filter removes secrets, not names: the log and the diagnostics report still contain host, user and connection names and file paths, so read a report before you post it publicly. The log stays on your device, and a report leaves it only when you copy or save it |
| Running commands | Commands that look destructive, and pastes or snippet inserts that contain a line break, ask first. Commands the app runs on a server are sent so that no login shell (fish and csh included) can read them differently. Each server has a policy for commands the app runs outside a terminal (ask before changes, read-only, or none); it is checked again just before each command is sent, and an import can't loosen it. `sudo` passwords are sent to `sudo` directly and never appear on a command line |
| Terminal | Programs on a server can never read your clipboard, and can set it only if you allow it (Settings → Terminal). The terminal never types the window title back to the server |
| Files from servers | A server's file names can't leave the folder you chose, name a Windows device, or use text-direction characters to pose as another file type. Only regular files are downloaded, never through a link, and folder transfers have depth and size limits. A local start folder on a network share is never opened, so Windows doesn't send it your sign-in |
| Text from servers | Names and messages chosen by a server (process names, mount points, greetings) are shown without control characters or characters that reorder text, so they can't disguise themselves |
| Updates | Downloaded only from this repository's GitHub releases over HTTPS (redirects only within GitHub), into a new folder that only the user can open, and installed only if they match the release's `SHA256SUMS`, checked again just before installing. Only a newer version is installed, and only its own file. Android also requires the same signing key as the installed app |
| Unattended access | Optional app lock with a passphrase, and automatic lock after a period of inactivity (and, on phones, when the app goes to the background). The passphrase check is read once at start, so removing it from the credential store never opens the app. While locked, files dropped on the window and notifications wait, and passwords you chose not to save are forgotten |
| Biometric unlock | Touch ID, Windows Hello or a fingerprint or face (Android) can open the app lock, but only after the passphrase has been typed once since the app started: biometrics never replace it at start. The operating system does the match and the app learns only yes or no; no biometric data reaches it. Turning it on needs the passphrase and one successful check. A random key sealed with AES-256-GCM under an Argon2id key derived from the passphrase is stored in the credential store; that record, not a database setting, decides whether biometric unlock is on, so editing the database cannot turn it on or allow the device PIN. Adding a fingerprint or face turns it off on Android (the Keystore key is invalidated) and macOS (the enrolment state changes); Windows cannot tell, and Windows Hello always accepts its PIN. Changing the passphrase turns it off |
| Command history | Off by default, and kept only for servers you choose. Each command is encrypted with AES-256-GCM under a key in the credential store, with the connection as associated data; repeats are found with a keyed HMAC, so the database holds no plain hash. Lines typed at password prompts, lines starting with a space, lines that look like they hold a secret, full-screen programs, and Telnet and serial sessions are never recorded. Nothing is recorded or read while the app is locked, and history is never in the backups or exports you make. The safety copies of the database that the app keeps in its data folder before an upgrade or a restore still hold it, encrypted. Deletes use SQLite's `secure_delete`, so deleted rows are overwritten in the database file. That cannot reach copies outside SQLite's control (file system snapshots, flash wear levelling, system backups), which is why **Clear all history…** also deletes the key: whatever copy remains can no longer be decrypted. Clearing one server deletes its rows only, since the key is shared. The shell's own history on the server (`~/.bash_history`) is not touched |
| Running a snippet on several servers | Each server's command policy is checked when you review the run and again just before sending; Read-only and Off servers refuse changes and are skipped. A destructive command on 3 or more servers needs you to type the number of servers. Output stays in memory, capped at 1 MiB per server, is never written to disk or Activity, and is cleared when the results close or the app locks |
| Proxies | SOCKS5 and HTTP CONNECT proxies carry only the first hop. The server's host key is still checked end to end, so a proxy cannot read or change the session. A proxy that fails stops the connection: the app never falls back to connecting directly, and a proxy in use cannot be deleted without choosing where its users go. With SOCKS5 the proxy looks up host names by default, so they never reach this computer's DNS. An HTTP proxy receives its password unencrypted (basic authentication), and the editor says so. A connection is reused only when its proxy, jump hosts, agent forwarding, variables and agent key are the same, so a new proxy is never bypassed by a connection opened before it |
| Agent forwarding | Off unless turned on for a connection or group; turning it on for a Production server asks first. With forwarding on, anyone with root on that server can use the keys in your agent while you are connected; that is why **Ask before each use** exists: each key needs your consent the first time the server wants it, once or for the rest of the connection. The server can only list keys and ask for signatures: it can never add, remove or export them. Each signature is recorded in Activity by the key's fingerprint, never the data signed. A session with forwarding gets its own connection; file browsing, tunnels, the server monitor and other commands the app runs use a connection without forwarding or variables |
| Environment variables | Values of variables whose names look secret (TOKEN, SECRET, PASS, KEY, AUTH…), or that you mark secret, are kept only in the credential store and masked in the editor; the database keeps names only. Variables are sent to interactive shells only, never to the app's own commands. Secret values are never written to an ssh_config export; like passwords, they go only into an export encrypted with your passphrase |
| SSH certificates and security keys | Certificates are public data. A certificate file is size-checked and read again, and its validity checked, at every connection; an expired one is skipped. For FIDO2 security keys (sk-ed25519, sk-ecdsa) the app stores only the public key: the private part never leaves the hardware key and your ssh-agent, which does the signing. Security keys are not exported |
| Host keys for Ansible | Ansible runs OpenSSH with host-key checking on, through a `KnownHostsCommand` that accepts only the fingerprints you trusted in the app; an unknown or changed key stops the run |
| Keys lent to Ansible | For each run, a private agent listens on a Unix socket in a new folder only you can open. It offers only the keys of the servers you selected (and, for servers that sign in with your own agent, passes their requests on), answers only list and sign requests, refuses SHA-1 RSA signatures, keeps keys in memory, and is removed when the run ends. The inventory and configuration written for the run hold names only, in a temporary folder only you can open, deleted afterwards. OpenSSH connection sharing is turned off so no connection outlives the run |
| Cloud import | The app runs the `aws`, `doctl` or `az` tool you installed, with your own sign-in, and only read-only commands (who am I, list servers). It never runs a login command, never reads the tools' configuration folders and stores no cloud keys. The tools' telemetry and prompts are turned off for these calls. Their output is treated as untrusted input; account ids are shown, never stored or logged (an Azure subscription is saved only as a one-way pseudonym, the first 12 hex digits of its SHA-256, to tell listings apart) |
| Launch links | A command-line `--open` or a `handulink://` link names a saved connection only, never a host, user, password or command. Links are off until turned on, and work on Linux and Windows only. A request waits for the app lock to be unlocked, and the app always asks before opening the connection |
| Telnet and serial lines | Telnet is unencrypted, and the app says so wherever a Telnet line is shown. No Telnet password is stored and the app never logs in by itself; it never sends your local environment (no NEW-ENVIRON), only the terminal type and window size. A Telnet line set to go through an SSH connection is never opened directly, even after that connection is deleted. Serial ports are opened exclusively, only under `/dev` (or as `COMn` on Windows), and a device that is not a terminal is refused. Neither is ever recorded in command history |
| Telemetry | None. The app has no analytics, crash reporting or server of its own. The daily update check asks GitHub for the latest release, so GitHub sees your IP address and the time, as with any web request; Settings → About turns it off. [PRIVACY.md](PRIVACY.md) lists what the app stores and what leaves your device |

The details are in [ARCHITECTURE.md](docs/ARCHITECTURE.md#security-model) and
[ARCHITECTURE_EVOLUTION.md](docs/project/ARCHITECTURE_EVOLUTION.md); every network call the
code makes is listed in [docs/NETWORK_OPERATIONS.md](docs/NETWORK_OPERATIONS.md).

## Known limitations

- The Windows installer and the macOS app aren't code-signed yet, so their
  first launch shows a warning, and a download's authenticity rests on GitHub
  and the published checksums.
- A `SHA256SUMS` file proves a download is intact and matches the release; it
  is published alongside the files, so it doesn't protect against someone who
  can change the release itself.
- Anyone who can use your unlocked computer account can usually read your
  credential store. Use the app lock, and lock your computer.
- The app lock, with or without biometrics, is a gate in the app's interface,
  not encryption: someone who can change the running program, or read your
  account's credential store and the database, gets past it.
- Agent forwarding trusts the server: while you are connected, its root user
  can ask your agent to sign. Use **Ask before each use**, or keep it off.
- A Telnet line, and a serial cable, carry everything you type in the clear.
- Deleted command history can survive in copies the app does not control
  until **Clear all history…** deletes its key.
- The app's database, its automatic safety copies and its log files are not
  encrypted. They hold server names, addresses, user names, trusted host
  keys, settings, activity and connection history (secrets themselves are
  only in the credential store). Protect them with your system's disk
  encryption and account password. On Windows and Android the app relies on
  the per-user folder's own permissions.
- Text you copy (terminal output, commands, reports) goes to the system
  clipboard, and the app does not clear it; clipboard history and sync
  tools can keep it.
- On Android, the app does not block screenshots or screen recording, and
  the recent-apps screen can show a picture of a terminal before the app
  lock hides it.
