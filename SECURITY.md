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
receives security fixes; the in-app updater offers them to everyone.

## How the app protects you

| Risk | What the app does |
| --- | --- |
| Secrets on disk | Passwords, private keys and passphrases are stored only in the operating system's credential store (Windows Credential Manager, macOS Keychain, Secret Service on Linux, Android Keystore). The database holds references to them, never the values; a test checks every table. If no credential store is available, saving fails: there is no plain-text fallback |
| Someone intercepting the connection | Every server's host key is checked on every connection. An unknown key needs your decision; a changed key, or a key of a type not trusted before, shows a warning and offers only to abort or to trust the new key deliberately, never to connect anyway. The app asks servers for key types it already trusts first, as OpenSSH does, so that warning is never routine. Under the strict policy all three are refused. Keys marked `@revoked` are refused everywhere, and a host name with pattern characters (`*`, `?`, `,`, `!`) is never trusted |
| Self-signed HTTPS services | Trusted only by the exact certificate's SHA-256 fingerprint, compared before anything is sent; a changed certificate is refused, even one the system would trust. Certificate checks are never turned off |
| Exports and backups | Plain exports contain no secrets. Including secrets requires encryption: AES-256-GCM, with the key derived from your passphrase by Argon2id. On Linux and macOS the data folder, logs, backups and exports can be read only by you |
| Importing a file | You see what a file holds before anything is written. Records you already have are kept unless you choose to replace them, host keys in the file are trusted only if you tick the box, forwarding rules come in stopped and listening on this machine only, and a saved password or key is never linked to another server. A database backup is restored only if it holds nothing but the app's own tables |
| Phone backups | Android's cloud backup is turned off for the app, so your servers aren't copied to Google |
| Logs and bug reports | Messages pass through a redaction filter before they are logged. The log stays on your device, and a report leaves it only when you copy or save it |
| Running commands | Commands that look destructive, and pastes or snippet inserts that contain a line break, ask first. Commands the app runs on a server are sent so that no login shell (fish and csh included) can read them differently. Each server has a policy for commands the app runs outside a terminal (ask before changes, read-only, or none); it is checked again just before each command is sent, and an import can't loosen it. `sudo` passwords are sent to `sudo` directly and never appear on a command line |
| Terminal | Programs on a server can never read your clipboard, and can set it only if you allow it (Settings → Terminal). The terminal never types the window title back to the server |
| Files from servers | A server's file names can't leave the folder you chose, name a Windows device, or use text-direction characters to pose as another file type. Only regular files are downloaded, never through a link, and folder transfers have depth and size limits. A local start folder on a network share is never opened, so Windows doesn't send it your sign-in |
| Text from servers | Names and messages chosen by a server (process names, mount points, greetings) are shown without control characters or characters that reorder text, so they can't disguise themselves |
| Updates | Downloaded only from this repository's GitHub releases over HTTPS (redirects only within GitHub), into a new folder that only the user can open, and installed only if they match the release's `SHA256SUMS`, checked again just before installing. Only a newer version is installed, and only its own file. Android also requires the same signing key as the installed app |
| Unattended access | Optional app lock with a passphrase, and automatic lock after a period of inactivity (and, on phones, when the app goes to the background). The passphrase check is read once at start, so removing it from the credential store never opens the app. While locked, files dropped on the window and notifications wait, and passwords you chose not to save are forgotten |
| Telemetry | None. The app has no analytics, crash reporting or server of its own |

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
