# Architecture

## Layers

```
lib/
  app/        startup, dependency wiring (providers.dart), router, theme
  core/       errors, logging, redaction, platform helpers
  domain/     entities, repository interfaces, pure services (parsers, key codec)
  data/       Drift database, migrations, repositories, secure storage
  features/   one folder per feature: logic at the top, widgets in ui/
  shared/     app shell, dialogs, common widgets
```

Dependencies point inwards: `features` and `data` use `domain`; `domain` knows
nothing about Flutter widgets, SQLite or SSH sessions. Widgets never call
dartssh2; they go through the services below.

Everything is injected with Riverpod. `app/bootstrap.dart` opens the database,
credential store and settings, then passes them to the widget tree as provider
overrides. Tests do the same with an in-memory database and secret store
(`test/support/test_env.dart`), so they run the production code.

## SSH

| Class | Role |
| --- | --- |
| `SshTarget` | A resolved, immutable description of what to connect to, including jump hosts |
| `SshConnector` | TCP, host-key check, authentication, jump hosts, history |
| `HostKeyVerifier` | Applies the host-key policy and asks the user |
| `SshInteraction` | The questions the SSH layer may ask; dialogs in the app, scripted answers in tests |
| `SshConnection` | One live connection, reference counted with `retain()` / `release()` |
| `ConnectionManager` | Registry of live connections |
| `TerminalSession` | One terminal and its buffer; lives outside the widget tree. Keeps the screen, clipboard rules, sticky keys, reconnecting and status |
| `TerminalBackend` | What a terminal talks to: `SshShellBackend` today, Telnet and serial backends later. One per connection attempt |
| `SessionOrigin` | Where a session goes (`SshOrigin`, `EndpointOrigin`): its label, status-bar text, how it splits and how the layout saves it |
| `CommandCapture` | Reads the command line typed at a shell prompt back from the screen (OSC 133 marks when the shell sends them). Records nothing unless a feature listens, and never a password, a full-screen program's input, a line starting with a space or one that looks like it holds a secret |
| `TransferQueue`, `ForwardingService` | Long-running work on top of a connection |

**Connections are shared.** Split panes, SFTP and forwards reuse a live
connection. Each user calls `retain()`, and the connection closes when the last
one calls `release()`. Nothing else may close it, which is why a
`ConnectCancellation` is disarmed as soon as connecting succeeds.

**Split panes follow the origin.** An SSH pane splits onto the same connection,
a Telnet pane opens a second line, and a serial port does not split. A saved
pane records its kind (`ssh` or `endpoint`); a layout saved before kinds existed
reads as SSH.

**Terminals survive navigation.** The workspace stays mounted behind the other
pages, so moving around the app never interrupts a session.

**Private keys are read late.** The public key is offered first. The private key
is read and decrypted only after the host key is accepted and the server asks
for a signature.

## Android

The code is shared with the desktop apps. `PlatformInfo.isAndroid` covers what
the system does differently, and `shared/layout.dart` covers screen size:
`Layout.isPhone` picks the phone layout, `Layout.isTouch` the larger touch
targets. A tablet gets the desktop layout with touch targets.

- **Sessions in the background.** `BackgroundSessions` runs a foreground service
  (`SessionService.kt`) exactly while something is connected, connecting or
  about to reconnect. Its notification can disconnect everything. Swiping the
  app away ends the sessions.
- **Files.** The app sees only its own folder, "Phone files". Files come in
  through the system picker and go out through the system save dialog, so it
  needs no storage permission. The picker leaves a copy in the app cache, which
  may be a private key; `withPickedFile` deletes it.
- **Typing.** On-screen keyboards send text, not keys. The key bar adds the
  missing keys, and its Ctrl and Alt are applied to the next character in
  `TerminalSession`.
- **No ssh-agent and no `~/.ssh`**, so those options are hidden.

## Data

SQLite through Drift, in WAL mode. Migrations live in
`data/migrations/migrations.dart`, with a schema dump per version in
`drift_schemas/`.

- A database that fails its integrity check is renamed, never deleted, and the
  app starts with an empty one and says so.
- A database from a newer version is refused and left untouched.
- A restore is swapped in at the next start; the replaced database is kept.
- JSON imports are atomic, including the secrets they write.

## Security model

| Risk | What the app does |
| --- | --- |
| Secrets on disk | Passwords, private keys and passphrases go only to the OS credential store. SQLite holds references. A test dumps every table to prove it |
| Android cloud backup | Switched off, so hosts and settings are not copied to Google. Use the app's own encrypted export |
| No credential store available | Saving fails with an explanation. There is no plaintext fallback |
| Man in the middle | Every host key is checked. Unknown keys need a decision. A changed key shows a warning with both fingerprints and offers only "abort" or "replace", never "connect once" |
| Revoked keys | A key marked `@revoked` is rejected on every host |
| Secrets in logs and reports | `AppException` messages, log entries and diagnostics pass through `core/security/redaction.dart`. This is a safety net; code must not log secrets to begin with |
| Log file | The redacted log is also written to `logs/` in the data folder (at most 3 files of 1 MB, off switch and delete button in Settings → Diagnostics). It sits next to the database with the same file permissions, and holds host and user names like the database does. Reports include it only when the user copies or saves one |
| Exports | Plain exports have no secrets. Secrets require encryption: AES-256-GCM with an Argon2id key (19 MiB, 2 passes) |
| Destructive snippets and pastes | Confirmation for commands that look destructive and for multi-line pastes |
| Commands the app runs for the user | Each saved server has a policy for commands run without a terminal: ask before changes (default), read-only, or off. It is checked when the user starts the command and again just before it is sent; an approval covers one run, and an import cannot loosen it. See [project/ARCHITECTURE_EVOLUTION.md](project/ARCHITECTURE_EVOLUTION.md) |
| Text from servers | Names and messages that a server, or other people on it, choose (process names, mount points, SSH greetings, HTTP status text, the error output of a failed command) are shown without control characters or characters that reorder text (`printable` in `core/utilities/format.dart`). Parsers do not let such a name pass for another entry: monitoring output is split at markers carrying a random value per poll, a process line needs more numbers than a name can hold, and df rows are checked against /proc/mounts |
| Unattended computer | App lock with an Argon2id verifier in the credential store. It hides and blocks the window; sessions keep running and the database is not encrypted |

Not covered: malware running as the same user, and a compromised server.

## Decisions and trade-offs

- **window_manager 0.5, not 0.7.** 0.7 compiles C++ in a build hook even for
  `flutter test`, which makes tests depend on GTK headers.
- **dartssh2** has no compression, SSH certificates, FIDO keys or agent
  forwarding. The app says so instead of ignoring the option silently:
  ssh_config import lists each unsupported directive.
- **macOS is not sandboxed.** An SSH client needs `~/.ssh`, the agent socket and
  arbitrary files. Distribute with Developer ID, not the App Store.
- **macOS uses the login keychain.** The data-protection keychain needs a
  provisioning profile.
- **GeistMono must be used with its `package`.** The shadcn base style names its
  package, and Flutter resolves merged font families inside it
  (see `monoFont` in `app_theme.dart`).
