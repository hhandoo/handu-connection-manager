# Technical assessment and gaps

Assessment of the code as found on 2026-12-12 (version 0.1.0, 9 commits),
before the work described in [IMPLEMENTATION_ROADMAP.md](IMPLEMENTATION_ROADMAP.md).
It is based on reading the code and running it, not only the documentation.

## 1. Current architecture

A layered Flutter application, described accurately by
[ARCHITECTURE.md](../ARCHITECTURE.md):

```
lib/app       bootstrap, composition root (providers.dart), router, theme
lib/core      errors, logging, redaction, platform helpers
lib/domain    entities, repository interfaces, pure services (parsers, key codec)
lib/data      Drift database, migrations, repositories, secure storage
lib/features  connections, credentials, known_hosts, ssh, terminal, sftp,
              port_forwarding, snippets, settings, dashboard
lib/shared    shell (sidebar, top bar, status bar, palette), dialogs, widgets
```

- Riverpod 3 for dependency injection and state. Infrastructure (database,
  secret store, settings, SSH interaction) is injected in `bootstrap.dart`;
  tests inject an in-memory database and secret store and run the production
  code paths.
- go_router with a single `ShellRoute`; the terminal workspace stays mounted
  behind other pages so sessions survive navigation.
- SSH is a clean stack: `SshTarget` → `SshConnector` (TCP, host key,
  authentication, jump hosts, history) → `SshConnection` (reference counted,
  shared by terminals, SFTP and forwards) → `ConnectionManager` (registry).
  Widgets never call dartssh2 directly.
- `SshInteraction` abstracts every question the SSH layer asks, so the same
  code runs with dialogs in the app and scripted answers in tests.

## 2. Existing features

All verified by running the test suite (`flutter analyze`: no issues;
`flutter test`: 145 passed, 3 skipped for missing environment variables).

| Feature | State |
| --- | --- |
| Connections: groups, tags, favourites, search, environments, history, quick connect | Implemented, tested |
| Jump hosts (saved profiles and ProxyJump strings), cycle detection | Implemented, tested |
| Auth: password, keyboard-interactive, private keys (Ed25519, ECDSA, RSA, encrypted), ssh-agent (Unix socket, Windows OpenSSH pipe) | Implemented; keyboard-interactive not tested |
| Host keys: unknown/changed/revoked, strict policy, known_hosts import | Implemented, tested |
| Terminal: tabs, splits, search, themes, profiles, reconnect, Android key bar | Implemented, tested |
| SFTP: two panes, queue, recursive transfers, cancel, permissions, drag and drop | Implemented, tested (drag and drop by hand) |
| Port forwarding: local, remote, SOCKS5, auto-start | Implemented, tested |
| Snippets with placeholders and destructive-command confirmation | Implemented, tested |
| ssh_config import with a list of unsupported directives | Implemented, tested |
| Backups (SQLite `VACUUM INTO`), restore on next start, corrupt database recovery | Implemented, tested |
| Encrypted export (AES-256-GCM, Argon2id) | Implemented, tested |
| App lock (Argon2id verifier, exponential delay after failures) | Implemented, tested |
| Android: phone layout, background service, file picker, key bar | Implemented; checked by hand on an emulator |

## 3. Technology stack

| Concern | Choice | Version |
| --- | --- | --- |
| Framework | Flutter (stable) / Dart | 3.50.3 / 3.14.3 |
| UI kit | shadcn_flutter | 0.0.55 |
| State, DI | flutter_riverpod | 3.5 |
| Routing | go_router | 18.2 |
| Database | drift + sqlite3 (native assets) | 2.36 / 3.9 |
| SSH | dartssh2 | 4.3 |
| Terminal | xterm2 | 5.6 |
| Secrets | flutter_secure_storage | 11.2 |
| Crypto | cryptography, pointycastle | 2.9 / 4.0 |
| Desktop | window_manager (0.5 on purpose), desktop_drop, file_picker | |

## 4. Database structure (schema v1)

Ten tables: `connection_groups`, `credentials`, `ssh_keys`,
`terminal_profiles`, `connections`, `known_hosts`, `session_history`,
`port_forwards`, `snippets`, `app_settings`. Foreign keys are enforced; WAL
mode; indexes on the columns used for filtering. No column holds a secret:
`credentials.secret_ref`, `ssh_keys.private_key_ref` and
`ssh_keys.passphrase_ref` are references into the OS credential store, and a
test dumps every table to prove it. Settings are one JSON document in
`app_settings`, so new preferences need no migration. A schema dump per
version lives in `drift_schemas/` with generated migration test helpers.

## 5. Third-party dependencies

20 direct dependencies, all maintained, none with network or telemetry code
paths used at runtime (checked by reading their `lib/` folders):
shadcn_flutter only mentions analytics in doc comments; dartssh2 contains an
unused HTTP-over-SSH helper. One build-time download exists: the `sqlite3`
native-assets hook fetches a hash-verified prebuilt SQLite library while the
app is built. Nothing is downloaded at run time.

## 6. Known limitations

- dartssh2 has no compression, SSH certificates, FIDO/security keys, agent
  forwarding or X11 forwarding. ssh_config import reports these directives.
- Pageant (PuTTY's agent) is not supported on Windows.
- The terminal (`TerminalSession`) only knows SSH shells; there is no local
  shell, Telnet or serial terminal.
- `SshConnection.run` returns stdout only, without the exit code or stderr,
  and has no timeout or cancellation. Remote administration features need a
  proper execution layer.
- Transfers live in memory: no history, no resume after a failure, no
  checksum verification, no synchronisation.
- Logs are kept in a 2,000-entry memory buffer; an error that precedes a
  crash is lost unless the user exported diagnostics.
- English only.

## 7. Technical debt

| Item | Effect | Plan |
| --- | --- | --- |
| `core/errors/app_exception.dart` imports dartssh2 to map its errors | `core` depends on the SSH library | Acceptable for now; new protocol adapters map their own errors into `AppException` |
| `ConnectionProfile` is SSH-shaped (no protocol field) | Other protocols cannot be saved as connections | Separate `endpoints` table for non-SSH protocols; SSH profiles unchanged |
| `TerminalSession` couples terminal state with the SSH shell | New terminal backends need a seam | Introduce a backend seam when Telnet/serial/local terminals land, without changing SSH behaviour |
| Large widgets: `app_shell.dart` (1,057 lines), `settings_page.dart` (1,417) | Harder to review | New pages go in their own feature folders; the sidebar becomes data-driven |
| `providers.dart` is the single composition root | Grows with every module | Each new module exposes its providers from its own folder; `providers.dart` keeps infrastructure |
| History only covers SSH connection attempts | No audit of file, forwarding or settings operations | Central activity history (schema v2) |

## 8. Platform-specific limitations

| Platform | Limits |
| --- | --- |
| Linux | Needs a Secret Service keyring to save secrets; packages need glibc 2.38 |
| macOS | Not sandboxed (needs `~/.ssh`, the agent socket, arbitrary files); login keychain; unsigned until a Developer ID is provided; never used by hand |
| Windows | Pageant unsupported; unsigned; never used by hand |
| Android | No ssh-agent; files limited to the app folder and the system picker; background sessions can be stopped by battery savers; no split panes side by side on narrow screens |
| iOS | Not supported |

## 9. Security weaknesses

None critical. Points to improve:

- The SQLite database is not encrypted: host names, user names and notes are
  readable by anyone who can read the user's files. Secrets are not in it.
- Destructive-command detection is a list of regular expressions. It is a
  safety net for typing mistakes, not a security boundary, and must not be
  presented as one (it will also guard AI and automation, behind an explicit
  approval).
- Commands built from user input will become common (service names, process
  ids, paths, container names). There is no shared quoting or validation
  helper yet; each module would otherwise invent its own.
- No persistent audit trail of operations performed on servers.
- No local, persistent error log (see 6).

## 10. Areas needing architectural change

1. **Remote execution layer**: commands with exit codes, stderr, timeouts,
   cancellation, streaming output and optional sudo, shared by every
   administration module.
2. **Protocol adapters**: a registry with descriptors, capabilities, lifecycle
   states and reconnect policies, so non-SSH protocols plug in without
   touching SSH code.
3. **Background jobs**: persistent jobs with retries, timeouts, progress, logs
   and clear recovery rules after a restart.
4. **Schema evolution**: a v2 migration for activity history, jobs, metrics
   and the new modules, preserving every v1 row.
5. **Platform capability registry**: one place that says what each platform
   supports and why.
6. **Navigation**: grouped, collapsible sidebar sections, since the number of
   pages will triple.
7. **Network policy**: an enforced inventory of outbound network operations,
   and a rule that AI endpoints must be local.

## Gaps against the vision

| Gap | Resolution | Status |
| --- | --- | --- |
| No local-only enforcement | Network inventory test, startup network trap test, local endpoint policy | Phase 1 |
| No execution layer | `features/remote` | Phase 1 |
| No jobs, activity history | Schema v2, `features/jobs`, `features/activity` | Phase 1 |
| No protocol abstraction | `domain/protocols`, `features/protocols` | Phase 1 |
| No server administration | Monitoring, processes, services, logs, storage | Phase 2 (monitoring done in step 2.2) |
| No containers, databases, network tools, automation | Phase 3 modules | Phase 3 |
| No VNC/RDP/serial/Telnet/Mosh | Adapters; RDP through the system client; Mosh needs a local terminal | Phase 4 |
| No local AI or MCP | Local-only connector and stdio bridge | Phase 5 |
| Cloud management | Removed from scope by the local-only requirement | Not planned |
| Hosted notification services (Telegram) | Replaced by desktop notifications, user's SMTP server, self-hosted webhook | Phase 6 |
| SSH certificates, FIDO keys, agent forwarding, compression | Not possible with dartssh2; would need a different SSH engine (see ARCHITECTURE_EVOLUTION.md) | Blocked |
| SQL Server | No maintained pure-Dart driver; the available package needs native ODBC | Blocked |
