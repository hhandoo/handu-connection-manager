# handuLINK 0.4.0 feature plan

## Status (merged on dev, not yet released)

**Shipped in 0.4.0:** schema v4; proxies (SOCKS5, HTTP CONNECT; fail
closed); agent forwarding (Off / Ask / On, signatures in Activity); agent key
pinning; environment variables (secret values in the credential store);
SSH certificates (pasted or file, re-read each connection); FIDO2 keys
through ssh-agent; group settings with the resolver, impact check and safe
group delete; biometric unlock after the passphrase; encrypted opt-in
command history; autocomplete; snippet multi-run (Mode B: run on saved
servers and collect output); Telnet (direct or through SSH); serial on
Windows, macOS and Linux; cloud import through aws, doctl and az; the
Ansible runner (Linux and macOS, no PTY); launch links (`--open` on desktop,
`handulink://` on Linux and Windows); the manual Build check workflow and the
Linux glibc 2.35 floor.

**Dropped by owner decision:** local terminal, Mosh and `handu_pty` (no
native PTY); Android USB serial.

**Deferred or not done:**

- Multi-run Mode A (typing a snippet into several open terminals) and a file
  export of multi-run results; the autocomplete key (Ctrl+Space) is not in
  the rebindable keymap.
- `handulink://` links on macOS and Android (need a URL-event plugin);
  single-instance forwarding, so a link opened while the app runs starts a
  second copy, which still asks before opening anything.
- Ansible on Windows; Ansible vault and become passwords; "Refresh from
  cloud" on an imported group (importing again does the same through the
  preview).
- A group cannot say "no proxy" to override its parent's proxy, and a
  deleted terminal profile set by a group falls through to the parent.
- Security keys are not in backups. Environment variables go to interactive
  shells only, not exec channels (owner to confirm). "Reconnect to apply"
  opens a new tab instead of reconnecting the old one in place.
- Per-server "Remember commands" lives in the settings JSON, not a schema
  column, and is set from the terminal and Settings, not the connection
  editor.
- Never run on real hardware or systems: FIDO2 keys, Windows and macOS
  serial I/O, the native Android, macOS and Windows biometric code,
  Windows and macOS agent forwarding, real proxies, CA-issued RSA
  certificates against older servers, real cloud accounts, Ansible on macOS,
  `handulink://` registration on installed packages, and the Build check
  workflow itself on GitHub. Each track's manual checks list what to try
  before release.
- PRODUCT_VISION and FEATURE_MATRIX are not updated for these features yet.

## Owner decisions (these override anything below)

- **Cloud:** import servers only through the installed, signed-in `aws`, `doctl` and `az` CLIs; desktop only; the app stores no cloud keys.
- **Command history:** opt-in and off by default, per server, encrypted, with retention limits and a Clear button. Autocomplete uses history and snippets.
- **FIDO2** works only through ssh-agent. **Biometric unlock** for the app lock; the passphrase is required once after every app start, and biometrics unlock only after that.
- **No native PTY:** the local terminal and Mosh are dropped from this release, and `handu_pty` is not built. Ansible runs without a PTY: non-interactive, with key or agent logins only (BatchMode, no password prompts).
- **Serial** on Windows, macOS and Linux; Android USB serial is deferred.
- **Pre-release verification:** a build-only workflow that runs only when started by hand (workflow_dispatch), on any branch, builds and tests every platform and publishes nothing. It never runs on push or pull requests. Releases still publish only from main.
- **Ships as one release, 0.4.0.**
- **Review blockers:** a connection is pooled per route *and* security settings (proxy, agent forwarding, environment variables), and sessions with forwarding get their own non-pooled connection. Use dartssh2 as a caret range, not a pin.

# handuLINK 0.4.0: "Feature parity, still private". Implementation plan

## 1. Executive summary

**What ships:** 17 capabilities, in one release, behind one additive database migration (v3 → v4).
**What stays true:**
- No accounts, cloud, telemetry or data collection.
- Secrets live only in the OS secure store.
- Host keys are always verified.
- Every OS limit is shown honestly in Settings → Platform support.

| # | Feature | What the user gets | Win | macOS | Linux | Android | Size |
|---|---|---|---|---|---|---|---|
| 1 | Agent forwarding | Off / Ask before each use / On per connection; the server can use local keys but cannot add, delete or lock them | Yes (OpenSSH agent) | Yes | Yes | No (no agent) | M |
| 2 | SOCKS5 / HTTP CONNECT proxy | Reach a server (or its jump host) through a named, saved proxy | Yes | Yes | Yes | Yes (incl. Orbot) | L |
| 3 | Environment variables | Per-connection variables sent when a terminal opens; values can be secret | Yes | Yes | Yes | Yes | M |
| 4 | SSH certificates | Log in with OpenSSH user certificates (stored, file or agent) | Yes | Yes | Yes | Stored only | M |
| 5 | FIDO2 security keys | sk-ed25519 / sk-ecdsa keys through ssh-agent, with a "Touch your key" prompt | Limited (Win32-OpenSSH ≥ 8.9) | Limited (non-Apple agent) | Yes | No | M |
| 6 | Biometric unlock | Touch ID / Windows Hello / fingerprint or face unlock the app lock; the passphrase is always the fallback | Limited (Hello PIN always allowed) | Limited (Touch ID Macs) | No | Yes | M |
| 7 | Group-level settings | Groups set defaults (login, route, proxy, session, safety); connections inherit or override them | Yes | Yes | Yes | Yes | L |
| 8 | Command history | Opt-in, per server, AES-GCM encrypted, retention limits, Clear | Yes | Yes | Yes (needs keyring) | Yes | L |
| 9 | Autocomplete | Suggestions from history and snippets: on request (Ctrl+Space) or while typing | Yes | Yes | Yes | Yes (chip row) | M |
| 10 | Snippet multi-run | Type into several open terminals, or run on many saved servers and collect the output | Yes | Yes | Yes | Yes (in foreground) | L |
| 11 | Local terminal | A shell on this computer: bash/zsh/fish, PowerShell, cmd, Git Bash, WSL | Yes (Win10 1809+) | Yes | Yes | No | L |
| 12 | Telnet | Real Telnet sessions with an unencrypted warning; optionally through an SSH server | Yes | Yes | Yes | Yes | M |
| 13 | Mosh | "Open with Mosh" for an SSH connection, using the installed mosh-client | No | Needs tool | Needs tool | No | M |
| 14 | Serial | COM / tty ports with full line settings, break, DTR/RTS | Yes | Yes | Yes | No (deferred) | L |
| 15 | Cloud import | List and import servers through the signed-in aws, doctl or az CLI; the app stores no cloud keys | Yes | Yes | Yes | No | L |
| 16 | Ansible runner | Run playbooks against saved servers, check mode first, strict host keys | No | Needs tool | Needs tool | No | L |
| 17 | Launch links ("API bridge", narrow) | `handulink --open <id>` and opt-in `handulink://open/ssh/<id>`; the user confirms, and the link can only open a saved connection | Yes | Yes | Yes | Links only, off by default | M |

**Indicative effort:** about 16–20 engineer-weeks. The big items:
- the shared foundations (about 4 weeks)
- the native PTY and serial work (about 3 weeks)
- group settings (about 2.5 weeks)

The work can be split across about 3 engineers in parallel tracks (section 4).

**New third-party code:** the vendored fork `handu_pty` (MIT), `local_auth` (BSD-3), `app_links` (Apache-2.0) and `androidx.appcompat` (Apache-2.0); `ffi` and `win32` (BSD-3) become direct dependencies. None is paid. Nothing GPL or LGPL is linked or bundled: mosh-client and Ansible are the user's own installed programs, run as separate processes.

**Owner decisions applied:**
- FIDO2 works through the agent only; biometrics unlock the app lock.
- Cloud access goes through the installed CLIs, desktop only.
- Command history is opt-in and encrypted.
- Everything ships as one release.

---

## 2. Guiding principles (they hold for every feature)

1. **Private by construction.**
   - No account, server, telemetry or analytics of ours.
   - The app opens network traffic only to:
     - servers the user connects to;
     - a proxy the user explicitly chose (the app never reads HTTPS_PROXY or ALL_PROXY);
     - cloud providers, only through the user's own CLI when they press List or Refresh. We set the CLIs' telemetry opt-out variables.
   - Every new socket or process is listed in `docs/NETWORK_OPERATIONS.md`, and `test/unit/network_inventory_test.dart` enforces it.
2. **Secrets only in the OS secure store.** No password, passphrase, token, key, secret environment value, history key or Mosh key goes into a Drift column, a log, an activity event or an export, except passphrase-encrypted backups under the existing rules.
   - Typed command history is encrypted at rest.
   - MOSH_KEY lives in memory only.
   - FIDO PINs and become/vault passwords are never seen by the app.
3. **Safe defaults and confirmations.**
   - Everything new is off by default: agent forwarding, history, URL links, applying group defaults to existing connections.
   - Host-key verification is never weakened; Ansible runs with `StrictHostKeyChecking=yes` against the app's own trusted keys.
   - Destructive or wide actions need confirmation:
     - deleting a proxy that is in use;
     - deleting a group;
     - clearing history;
     - a real Ansible run;
     - running a destructive snippet on 3 or more servers (the user types the server count).
4. **Never execute what a file says.**
   - An imported `ProxyCommand` is converted only from known safe patterns and never run.
   - `SendEnv` is not implemented, so the local environment is never sent.
   - Links cannot carry hosts or commands.
   - Imports cannot loosen policy, turn on agent forwarding or plant startup commands without consent.
5. **Platform honesty.** Every feature gets a `Capability` with a static per-OS level: available, limited (with the reason), needsTool (with an install hint) or unsupported (with the reason). Runtime checks (hardware, a signed-in CLI, an agent) are separate async providers. Nothing is faked.
6. **Backward compatibility.**
   - One additive migration, with defaults that leave existing rows behaving exactly as before.
   - Backup JSON stays `version: 1` with additive keys, and older builds ignore new endpoint protocols.
   - Saved workspace layouts without the new `kind` key read as SSH.
   - SSH and SFTP records stay independent: group defaults never apply to SFTP records.
7. **Licences:** MIT, BSD, Apache or MPL only, nothing paid, and THIRD_PARTY_NOTICES updated.

---

## 3. Shared foundations (built first)

### F1. Schema v4: one additive migration
In `lib/data/migrations/migrations.dart`, bump `currentVersion` to 4 and add `case 3:`. All columns are nullable or have a DEFAULT, and no row is rewritten.

| Object | Change | Used by |
|---|---|---|
| `network_proxies` (new table) | id PK, name, type (`socks5`\|`http`), host, port, username DEFAULT '', credential_id → credentials ON DELETE SET NULL, remote_dns BOOL DEFAULT 1, created_at, updated_at | Proxy |
| `connection_group_settings` (new table) | group_id PK → connection_groups ON DELETE CASCADE. Nullable columns: username, port, auth_method, credential_id (→credentials SET NULL), key_id (→ssh_keys SET NULL), jump_host_id (→connections SET NULL), proxy_jump, proxy_id (→network_proxies SET NULL), connect_timeout_seconds, keep_alive_seconds, compression, terminal_profile_id (→terminal_profiles SET NULL), startup_command, execution_policy, environment, agent_forwarding (TEXT off\|ask\|on), env_vars (JSON) | Group settings |
| `command_history` (new table) | id autoinc, connection_id → connections ON DELETE CASCADE, digest TEXT, sealed BLOB, use_count DEFAULT 1, first_used_at, last_used_at. UNIQUE(connection_id, digest); index (connection_id, last_used_at) | History |
| `connections` | `agent_forwarding TEXT NOT NULL DEFAULT 'off'`, `proxy_id TEXT NULL` (→network_proxies SET NULL), `env_vars TEXT NOT NULL DEFAULT '[]'`, `agent_key_fingerprint TEXT NULL`, `inherited_fields TEXT NOT NULL DEFAULT '[]'`, `mosh_options TEXT NOT NULL DEFAULT ''` | Several features |
| `sftp_connections` | `proxy_id TEXT NULL`, `agent_key_fingerprint TEXT NULL` | Proxy, FIDO2 (SFTP stays independent) |
| `ssh_keys` | `certificate TEXT NULL`, `certificate_path TEXT NULL`; new `source` value `security_key` (no DDL; unknown values still parse as imported) | Certificates, FIDO2 |
| Settings JSON (no DDL) | appLockBiometric, appLockBiometricDeviceCredential, commandHistoryEnabled=false, commandHistoryMaxPerServer=1000, commandHistoryMaxDays=90, commandHistoryIgnorePatterns=[], autocompleteMode='onDemand', launchLinksCommandLine=true, launchLinksUrls=false, tool path overrides, default local shell | Several features |
| `endpoints` (no DDL) | New protocol values `telnet`, `serial`, `local`, with typed options JSON. `via_connection_id` is used for the first time (Telnet through SSH) | Session types |

**Create order inside the step:** `network_proxies` first, then `connection_group_settings`, then `command_history`, then the `addColumn` calls.

**Deliverables:**
- `drift_schemas/drift_schema_v4.json`
- `test/data/generated/schema_v4.dart`
- `test/data/database_test.dart`:
  - every released schema (v1–v3) upgrades to v4;
  - existing rows keep their values and get the defaults;
  - the foreign-key cascades work: group settings are deleted with the group, history rows with the connection, and proxy and credential references become NULL when the target is deleted.
- An update to `docs/DATABASE_SCHEMA.md`.

**Secret-store keys** (vault references, never columns):
- `connection.<id>.env.<varId>`
- `group-env:<groupId>:<name>`
- `command-history.key.v1`
- `app.lock.biometric`
- proxy passwords as ordinary Credentials rows

There is **one CredentialVault helper** for scoped secrets, with cleanup on delete and inclusion in encrypted exports only.

**Agent forwarding is one enum everywhere** (off / ask / on), including the group slot. The group designer's bool is replaced by it.

### F2. Profile resolution: one place that turns a saved connection into what gets used
1. `ConnectionSettingsResolver` (pure Dart) does the group inheritance. `ConnectionProfile.inheritedFields` (empty means today's behaviour exactly) and `GroupDefaults` are defined in section 5.7.
2. `SshTargetResolver` (`lib/features/ssh/ssh_target.dart`) is **the only place** that fills `SshTarget`. It loads the group tree once per call, resolves the target, every saved jump host and every matched ProxyJump hop to their *effective* profiles, then fills the new per-hop fields:
   - `proxy`: first network hop only;
   - `agentForwarding` and `envVars`: final target only, and turned off on jump hops;
   - `agentKeyFingerprint`: per hop;
   - `mosh`: the final target.
3. Readers that bypass the resolver today switch to the effective providers:
   - `server_monitor.dart` (lines ~48, ~354);
   - `watch_dialog.dart`;
   - the detail panel in `connections_page.dart`;
   - `connection_actions.dart` "Copy ssh command";
   - `ssh_config_exporter.dart`;
   - display cards.

   A guard test fails if `lib/features/**` reads `.executionPolicy` (and the other inheritable fields) from a raw profile outside an allow-list.

### F3. Session-type abstraction (terminal backend)
- `lib/features/terminal/backends/terminal_backend.dart` defines abstract `TerminalBackend`: `open(cols, rows, onProgress, cancel)`, `output`, `write`, `resize`, `done` (sealed: `Exited(code, signal)` | `Lost(AppException)`), `close`, plus the flags `encrypted`, `supportsSplit` and `supportsFiles`.
- The current SSH code is extracted, with no behaviour change, into `ssh_shell_backend.dart`. `TerminalSession` keeps the xterm bridge, clipboard, sticky keys, reconnect and status.
- `session_origin.dart` is sealed: SshOrigin, MoshOrigin, EndpointOrigin (Telnet/serial) and LocalOrigin. Each gives the label, status-bar text, split strategy and layout persistence keys.
- `PaneLeaf` gains optional `kind`, `endpointId` and `shell`; a missing `kind` reads as `ssh`.
- Update the readers of `session.target`:
  - `app_shell.dart`
  - `background_sessions.dart`
  - `app/app.dart:106`
  - `terminal_workspace.dart`
  - `terminal_toolbar.dart`
  - `workspace_controller.dart`
- Write the regression widget tests before the extraction.

### F4. Input-line model: `CommandCapture`
`lib/features/terminal/history/command_capture.dart` is pure Dart over xterm2's `Terminal`:
- It uses OSC 133 marks when the shell sends them, otherwise a screen anchor.
- It exposes `currentInput`, `hasPrompt`, `inSecretPrompt` and a record-on-Enter callback.
- It skips:
  - lines typed while a full-screen program is running (alternate screen);
  - input that is not echoed, such as passwords;
  - lines after password/PIN/OTP prompts;
  - lines starting with a space;
  - lines that `redactKnown` would change;
  - lines over 4 KiB or containing a newline.

History, autocomplete, multi-run broadcast safety and the startup prompt wait all use it.

### F5. Local processes and external tools
- **`lib/core/platform/local_process.dart` (LocalProcessRunner):**
  - argument list, never a shell;
  - absolute executable path only;
  - timeout and cancellation;
  - process-tree kill (`taskkill /T /F` on Windows);
  - output capped through `OutputBuffer`;
  - logs basename, exit code, duration and byte counts only;
  - Windows `.cmd`/`.bat` guard that rejects `" % ^ & | < > !` and newlines.
- **`lib/core/platform/external_tool.dart`:**
  - adds extra search directories on macOS and Linux: `/opt/homebrew/bin`, `/usr/local/bin`, `/opt/local/bin`, `~/.local/bin`, `/snap/bin`;
  - adds per-tool path overrides in Settings → Integrations;
  - builds a clean child environment with the AppImage variables removed: LD_LIBRARY_PATH as set by AppImage, APPDIR, APPIMAGE, ARGV0, OWD.
- New validators: `cloudProfileName`, `awsRegion`, `uuid`, environment-variable name, Ansible tags and limit.

### F6. Native PTY: vendored `packages/handu_pty`
This is a fork of flutter_pty 0.4.2 (MIT), declared for linux, macos and windows only, so Android carries no native code. The published package is unsafe as it is. The fork fixes:
1. `execve` with argv and envp built in the parent; `_exit(127)` if exec fails.
2. `close_range`/`closefrom` in the child, the master opened `O_CLOEXEC`, and signal masks reset.
3. `pty_close`: SIGHUP to the process group, then reap the child.
4. Windows: UTF-8 → UTF-16 conversion, quoting by CommandLineToArgvW rules, a `CREATE_UNICODE_ENVIRONMENT` block, and `ClosePseudoConsole` with the handles closed.
5. No hard-coded environment list; the caller passes the full environment.
6. A macOS Swift package (Package.swift).

**Tests:**
- In the container: compile the C with `cc -shared` (the `HANDU_PTY_LIBRARY` override points the Dart side at it), then check echo, exit code, `stty size` and that the child holds no inherited file descriptors (`/proc/self/fd`).
- CI also runs `flutter test packages/handu_pty` on windows-2022 and macos-15.

**Users:** local terminal, Mosh, Ansible prompts.

### F7. SSH-layer plumbing
- Pin **dartssh2 to exactly 4.3.0**. The notices for refused agent-forwarding and environment requests parse its debug text, and a guard test checks those exact strings.
- `SshConnector._openOnce`:
  - picks ProxyConnector for a proxied first hop;
  - passes `agentHandler` for the final target only;
  - sets `pipelineChannelRequests: true` **only** when forwarding or environment variables are used;
  - routes printDebug "refused" messages into `SessionSetupNotice` banners;
  - wraps agent signing in the `_PromptGuard` so the watchdog pauses during a key touch.
- `SshAgentClient`:
  - `forwardRaw`;
  - RSA / RSA-cert → rsa-sha2-256 or rsa-sha2-512 (fixes the SHA-1 signature bug with agent-held RSA certificates);
  - an `aroundSign` hook;
  - fingerprint filtering;
  - certificates sorted first, so fewer attempts count against MaxAuthTries.
- `SshInteraction` gains `confirmAgentUse` and `securityKeyPresence`. Update the UI, `_GuardedInteraction` and the test fakes.
- New `lib/domain/services/ssh_certificate.dart` (the certkeys parser).
- New `lib/features/ssh/vault_agent_server.dart`: an SSH agent served from vault keys (dartssh2's `SSHKeyPairAgent`) on a private Unix socket. Ansible uses it.

### F8. Capability registry and Platform support
- New entries in `lib/core/platform/capabilities.dart`:
  - agentForwarding, proxies, sshCertificates, securityKeys, groupSettings, commandHistory, biometricUnlock, telnet, cloudImport, launchLinks.
  - Moved from planned to real levels: localTerminal, mosh, serialPorts, ansible.
- Update `test/unit/capabilities_test.dart`, which currently expects 'planned'.

### F9. UI scaffolding
- Split `connection_editor.dart` (551 lines) into sections: General / Login / Route / Session / Safety / Advanced.
- The rows go into a shared `profile_fields.dart` as `InheritableRow<T>`, used by both the connection editor and the group editor.
- New Settings → **Network** (proxies) and Settings → **Integrations** (tool paths, cloud, launch links).
- Rename NavSection.tools to **Automation** (Snippets, Multi-run, Ansible).
- A reusable `confirmOwner(reason)`: biometrics if on, otherwise the passphrase. Used before revealing a saved password, exporting with secrets, and clearing all history.

### F10. Test support (Linux container)
- `test/support/test_sshd.dart` extended with `extraConfig`.
- An ssh-agent launcher (`ssh-agent -a <tmp sock>`, `ssh-add`).
- Dart SOCKS5 and HTTP CONNECT relays.
- A fake agent socket that returns an sk-ed25519 blob after a delay.
- CA and certificate fixtures made with `ssh-keygen -s`.
- A fake Telnet server.
- A pty pair (posix_openpt) for serial.
- Fake `aws`, `doctl`, `az` and `ansible-playbook` scripts on PATH.
- Cloud JSON fixtures.

---

## 4. Milestones (build order)

Three parallel tracks after M0:
- **Track A:** SSH and groups
- **Track B:** sessions and terminal
- **Track C:** security and integrations

| Milestone | Contents | Depends on | Effort |
|---|---|---|---|
| **M0 Foundations** | F1 migration and entities; F2 resolver skeleton and SshTarget fields; F5 LocalProcessRunner and external tools; F7 pin, SshInteraction and agent client changes; F8 capability entries; F9 editor split; F10 harness | none | L (about 4 weeks, 2 engineers) |
| **M1 Terminal backend and CommandCapture** | F3 extraction (no behaviour change), F4 | M0 | M |
| **M2 handu_pty** | F6 native fork and CI | M0 | L |
| **M3 SSH connection options** | Agent forwarding, proxy, environment variables, certificates, FIDO2 via agent; ssh_config import/export as one coordinated change | M0 | L |
| **M4 Group-level settings** | Resolver complete, group editor, inherited display, GroupService (delete modes, impact preview), backup and ssh-config interop | M0, M3 (slots) | L |
| **M5 New session types** | Telnet (M1); Local terminal (M1, M2); Mosh (M1, M2, M3 resolver); Serial (M1) | M1, M2 | L |
| **M6 Terminal productivity** | Command history, autocomplete, snippet multi-run (two modes) | M1 (F4) | L |
| **M7 Biometric unlock** | local_auth, enrolment canary, Android FlutterFragmentActivity and AppCompat theme, macOS channel | M0 only; can start in week 1 | M |
| **M8 Integrations** | Cloud import (F5); Ansible (F5, F6, VaultAgentServer, known_hosts export, M3); launch links | M0, M2, M3 | L |
| **M9 Hardening and release** | Full regression, Windows/macOS/Android CI on `main`, the manual device matrix, docs, CHANGELOG, notices, version bump | all | M |

**Release gate:** every feature has a build-time flag (`kFeatureX`) only as a contingency. If one feature fails its manual check, it can be held back without delaying the release or changing the migration, since the schema already contains its columns.

---

## 5. Features

### 5.1 Agent forwarding
- **What the user gets:** Off / Ask before each use / On per connection, with a key badge on the tab. In "Ask" mode a dialog reads "<server> wants to use your key <comment> (SHA256:…)", with Deny / Allow once / Allow for this connection.
- **Design:**
  - `ForwardedAgentHandler implements SSHAgentHandler` relays to the local agent through `SshAgentClient.forwardRaw`.
  - Message allowlist: REQUEST_IDENTITIES, SIGN_REQUEST, and EXTENSION limited to `query`. Everything else gets AGENT_FAILURE, so the server cannot add, remove or lock keys or remove all of them. This is stricter than OpenSSH.
  - Final target only, never jump hops.
  - If the server refuses forwarding, the shell still opens and a notice is shown.
  - `ForwardAgent yes|no` is imported as **Ask** (safer than OpenSSH's On), with a note in the preview; the exporter writes `ForwardAgent yes`.
  - Documented limitation: no `session-bind@openssh.com`, so keys added with `ssh-add -h` are refused for forwarded use.
- **Platforms:** Windows (OpenSSH agent pipe; Pageant unsupported), macOS and Linux (SSH_AUTH_SOCK). Android unsupported.
- **Privacy and security:**
  - Off by default, with a red warning in the editor.
  - Turning it on for a Production-tagged connection needs confirmation.
  - Each signature goes into the activity log as fingerprint and server only.
  - Imports never turn it on.
- **Tests:**
  - Unit: handler allowlist, Ask caching, Deny; parser, importer and exporter; JSON defaults.
  - Integration with TestSshd and a real ssh-agent: remote `ssh-add -l` lists the key; remote `ssh-add -D` fails while the local key survives; `AllowAgentForwarding no` still opens the shell and shows the notice.

### 5.2 SOCKS5 / HTTP CONNECT proxy
- **What the user gets:**
  - Named proxies in Settings → Network.
  - A "Proxy" select in the SSH and SFTP editors.
  - "via proxy X" in headers and connection tests.
  - Deleting a proxy in use asks for confirmation and lists the affected records.
- **Design:**
  - `ProxyConnector` in pure Dart:
    - SOCKS5 per RFC 1928/1929, with remote DNS on by default (ATYP domain);
    - HTTP CONNECT with a 16 KB header cap, 2xx required, 407 mapped to an authentication error, and no redirects.
  - `_ProxiedSocket implements SSHSocket` re-emits leftover bytes and passes back-pressure through.
  - The first hop only. An unsaved ProxyJump hop inherits the target's proxy; a saved jump host uses its own.
  - Safe `ProxyCommand` patterns are converted on import (`ssh -W`, `nc -X 5/connect`, `ncat --proxy`, `connect -S/-H`) and never executed.
- **Platforms:** all four.
- **Privacy and security:**
  - Used only when chosen; the app never reads HTTPS_PROXY or ALL_PROXY.
  - The password is kept in the vault.
  - A warning explains that HTTP Basic auth to a plain-HTTP proxy is sent in clear.
  - The proxy cannot alter the session, because host-key verification still applies to the real host.
- **Tests:**
  - Unit: codec reply codes; leftover bytes; the first-hop rule; the ProxyCommand conversion table.
  - Integration: relays with and without auth, through a jump host, wrong password, banner sent in the same write as the reply, timeout, and a 50 MB SFTP transfer through the proxy for back-pressure.
  - Migration test.

### 5.3 Environment variables per connection
- **What the user gets:**
  - A table in the editor: Name, Value, Secret toggle (masked, with reveal).
  - Helper text about the server's AcceptEnv.
  - A banner in the terminal listing variables the server refused.
- **Design:**
  - Stored as `connections.env_vars` JSON. Secret values go to the vault, and the JSON keeps an empty value.
  - Names that look secret (TOKEN, SECRET, PASS, KEY, AUTH, CRED, SESSION) are marked secret automatically.
  - Validation: names must match `^[A-Za-z_][A-Za-z0-9_]{0,63}$`; values up to 4 KB with no NUL; at most 32 variables.
  - Sent only for interactive shells (`client.shell(environment:)`), not for commands the app runs itself.
  - Group variables merge from root to the connection, and the connection's names win.
  - Import: `SetEnv` is supported; `SendEnv` stays unsupported and shows a warning.
  - Export: non-secret variables only.
- **Platforms:** all four.
- **Privacy and security:** secrets are never in Drift, logs or plain exports; activity records names only; the local environment is never sent.
- **Tests:**
  - Unit: validators, the secret heuristic, vault save/read/delete and cleanup when a connection is deleted.
  - Integration: `AcceptEnv HANDU_*` echoes the value; a refused variable leaves the shell open and appears in the banner.
  - Migration test.

### 5.4 SSH certificates
- **What the user gets:**
  - Attach a certificate (stored text, or a file path reread at every connect for short-lived step-ca or Vault certificates) to a key.
  - Key details: principals, validity with a countdown, CA fingerprint, serial.
  - Status in the editor, red when expired.
  - Agent-held certificates work.
- **Design:**
  - `SshCertificate.parse`: 16 KB cap, trailing bytes rejected, host certificates refused.
  - Attaching checks that the certificate's public blob matches the key.
  - `SSHIdentity.custom(type: '*-cert-v01@openssh.com', publicKey: SSHRawHostKey(certBlob), signer: key.sign)` is offered before the plain key. The passphrase is asked once.
  - Expired or not-yet-valid certificates are skipped with an activity warning.
  - The agent's RSA-certificate algorithm is fixed (F7).
  - `CertificateFile` is imported and exported.
  - There is no new AuthMethod value, so existing profiles are untouched.
- **Platforms:** stored certificates on all four; file certificates on desktop; agent certificates on desktop.
- **Privacy and security:**
  - The key ID (often an email address) is never logged; activity records the serial and CA fingerprint only.
  - The server validates the CA; the app trusts nothing by itself.
- **Tests:**
  - Parser fixtures: ed25519, ecdsa, rsa, expired, host certificate, truncated.
  - Integration with `TrustedUserCAKeys` and empty authorized_keys: each key type logs in; a wrong principal fails; an expired certificate falls back; an agent-held RSA certificate logs in (SHA-1 regression).

### 5.5 FIDO2 security keys (through the agent)
- **What the user gets:**
  - Import an `sk-*` key file as a public-only "Security key" reference.
  - "SSH agent → use key: <this key>" pinning in the editor.
  - A "Touch your security key" toast naming the server.
  - Clear errors for "not loaded", "not touched in time" and "PIN needed".
- **Design:**
  - Sign requests for sk keys run inside the prompt guard (no 15 s watchdog kill), with a 60 s timeout.
  - `agent_key_fingerprint` filters the agent's identities to one key, including that key's certificate.
  - sk files are inspected without decryption, so the app keeps no private material (sentinel `key.<id>.none`, which `deleteKey` skips).
  - `SecurityKeyProvider` is ignored quietly on import.
  - Forwarded sign requests from a server also show the toast.
  - No native USB/NFC (owner decision).
- **Platforms:**
  - Linux: available (OpenSSH ≥ 8.2 agent).
  - Windows: limited (Win32-OpenSSH ≥ 8.9 agent).
  - macOS: limited (Apple's OpenSSH lacks FIDO; needs e.g. Homebrew's agent).
  - Android: unsupported.
- **Privacy and security:** the key handle and PIN stay in the agent and the hardware; the app stores only the public key and fingerprint.
- **Tests:**
  - Fake agent with a delayed signature: the 1 s watchdog does not fire, the toast appears and is dismissed, FAILURE gives the sk message.
  - Pinning; `inspect()` on an sk fixture; the importer path.
  - **Manual:** a YubiKey on Linux, Windows 11 and macOS before release.

### 5.6 Biometric unlock (app lock)
- **What the user gets:**
  - "Unlock with Touch ID / Windows Hello / fingerprint or face" in Settings → Security → App lock.
  - A button on the lock screen above the passphrase field, which is always present.
- **Design:**
  - `local_auth` behind a `BiometricAuthenticator` seam.
  - The authoritative "on" flag is the secret-store record `app.lock.biometric`, so editing the database alone cannot turn biometrics on.
  - Turning it on needs the passphrase plus one biometric success. Turning it off needs nothing.
  - Enrolment-change detection turns it off; the passphrase turns it back on:
    - Android: a Keystore canary key with `setInvalidatedByBiometricEnrollment`;
    - macOS: a hash of `evaluatedPolicyDomainState`;
    - Windows: not detectable, so it is shown as limited.
  - Never offered when the passphrase verifier is missing.
  - Biometric-only by default, with an opt-in "also accept device PIN or password" on Android and macOS. On Windows the UI states that the Hello PIN is accepted.
  - On desktop it prompts automatically only when the window has focus.
  - Android: `MainActivity` becomes `FlutterFragmentActivity`; add the USE_BIOMETRIC permission and the AppCompat theme (minSdk 24).
  - macOS: channel `handu_link/macos`.
  - Backup import always resets the setting to off.
- **Platforms:**
  - Android: available.
  - macOS: limited (Touch ID Macs).
  - Windows: limited (Hello PIN cannot be refused; not over RDP).
  - Linux: unsupported (no standard API; fprintd is not a safe unlock).
- **Privacy and security:**
  - The OS does the match and the app receives only yes or no.
  - SECURITY.md states plainly that the app lock is a UI gate, not encryption.
- **Tests:**
  - Unit: wrong passphrase writes nothing; success, cancel and lockout; tampered setting with no record; enrolment invalidated; a `lock()` during a pending prompt keeps the app locked; flaky store; capability levels.
  - Widget: the lock screen and the settings switch reasons.
  - **Manual:** Android 7/8 (theme), Android 14 adding a finger, saveToPhone and the APK installer after the activity change, a Touch ID Mac, Windows Hello face and PIN, RDP.

### 5.7 Group-level settings
- **What the user gets:**
  - An "Edit group…" editor with defaults:
    - Login: username, port, auth bundle.
    - Route: jump bundle, proxy.
    - Session: timeouts, keep-alive, compression, terminal profile, startup command, environment variables, agent forwarding.
    - Safety: execution policy, environment badge.
  - Connection fields show "Inherited from Prod / EU" with Override and "Use group value".
  - An impact confirmation for risky changes.
  - Group delete with "Keep their current values" (the default) or "Use the parent group's settings".
- **Design:**
  - `GroupDefaults`, `InheritableField` and `ConnectionSettingsResolver` (F2).
  - Precedence: the connection's own value, then the nearest group up the chain, then the app default. Environment variables merge.
  - Auth and jump are atomic bundles. A deleted reference becomes "not set" plus a note and never falls through to another level. A self-referencing jump is dropped.
  - Existing connections have an empty `inheritedFields` and never start inheriting silently. "Make existing connections use these settings…" is an opt-in checklist, with risky fields unticked by default.
  - `GroupService.previewImpact` lists:
    - a password or key newly offered to servers;
    - a loosened execution policy;
    - agent forwarding turned on;
    - a startup command change;
    - jump changes.

    A jump loop blocks the save.
  - Backup: connections are exported **flattened** (effective values) plus `inherits`. Group defaults are sanitised like connections (proven secrets only, never loosen policy, never enable agent forwarding, startup commands only with consent).
  - SSH config import has an opt-in "Save settings shared by all imported hosts on the group".
  - SFTP records are never group-resolved.
- **Platforms:** all four.
- **Privacy and security:** local data only; credentials are referenced by id and secrets stay in the vault; the confirmation dialogs are the main control.
- **Tests:**
  - Resolver precedence over 3 nested groups, bundles, merges, a cycle, idempotency.
  - The backward-compatibility property: for every fixture with an empty set, the effective profile equals the stored one and the SshTarget is unchanged.
  - Resolver with a bastion inside its own group.
  - Data: cascades, and delete in keepValues mode.
  - The guard test.
  - Backup round trip and a hostile file.
  - Widget tests for the editors.
  - Integration: username and key that come only from the group log in to sshd.

### 5.8 Shell command history (opt-in, encrypted)
- **What the user gets:**
  - Settings → Terminal → Command history: off by default; keep the last N commands (100–10,000, default 1,000); delete after N days (default 90); ignore patterns; "Clear all…" (confirmed).
  - Per server: "Remember commands on this server" (off by default) and "Clear this server's history".
  - A history search dialog that inserts the command without pressing Enter.
  - A toolbar indicator: Recording / Paused.
- **Design:**
  - CommandCapture (F4) feeds `CommandHistoryRepository`.
  - Encryption: AES-256-GCM with the connection id as AAD. The key is 32 random bytes in the secret store, with HKDF subkeys. Dedup uses a keyed HMAC digest, so the database has no hashes that can be looked up.
  - Retention pruning at startup and after each record.
  - The in-memory `HistoryIndex` is wiped on app lock.
  - "Clear all" deletes the rows **and the key** (crypto-shredding).
  - Saved connections only; quick-connect sessions are never recorded.
  - Never in backups.
- **Platforms:** all four. On Linux it needs a Secret Service keyring; without one, the switch is disabled with the reason.
- **Tests:**
  - CommandCapture over escape-sequence scripts: OSC 133, anchor mode, wrapped lines, Tab redraw, no-echo password, prompt regex, alternate screen, leading space, a token-looking line.
  - Repository: round trip, wrong AAD fails, dedup, pruning, clearAll deletes the key, **no plaintext in the SQLite bytes**, record and load refused while locked.
  - Integration: `echo hi` plus a wrong sudo password stores only `echo hi`.
  - Migration test.

### 5.9 Autocomplete
- **What the user gets:**
  - A popup at the cursor with history (if on) and snippets.
  - Modes: Off / When I ask (Ctrl+Space, the default) / While typing.
  - The Right arrow at the end of the line accepts the suggestion's remaining text.
  - Android: a chip row above the key bar.
- **Design:**
  - `CompletionEngine` ranks history by frecency (prefix matches), then snippets (fuzzy).
  - Shown only at a reliable prompt. Never shown in a full-screen program, with mouse mode on, over a secret prompt, or while locked.
  - It never sends Enter.
  - Snippets with placeholders open the existing placeholder dialog.
  - The shortcut is rebindable.
  - Remote path completion is not built.
- **Platforms:** all four (macOS uses Ctrl+Space, because Cmd+Space is Spotlight).
- **Tests:**
  - Engine ranking.
  - Controller visibility matrix.
  - Widget: Right arrow sends the suffix; Up passes through; Ctrl+Space, Down, Enter inserts with no `\r`; nothing shows in vim.
  - Phone layout.

### 5.10 Snippet multi-execution
- **What the user gets:** "Run on…" from a snippet, the command palette or the terminal toolbar.
  - **Mode A**, type into open terminals: a full-screen program, a password prompt or a disconnected session is skipped.
  - **Mode B**, run on saved servers and collect output:
    - targets chosen by group or tag;
    - a live results page with exit codes and output;
    - Re-run on failed, Stop all;
    - a closing summary such as "6 succeeded, 1 failed, 1 refused".
- **Design:**
  - `MultiRunService`: concurrency 4 through `inBatches`.
  - `ExecutionGate` is checked in the dialog **and again just before sending**.
  - Each run goes RemoteAccess.lease, then SshCommandRunner.
  - Per-target `{{@host}}`, `{{@user}}` and `{{@name}}`, shell-quoted.
  - Output is capped at 1 MiB per target and held in memory only, cleared on close or lock, with an explicit "Export…".
  - Activity records the redacted command, exit code and duration per target.
  - Host-key and password prompts come one at a time and name the server.
- **Platforms:** all four. On Android the app should stay in the foreground during a long run.
- **Privacy and security:** the policy is enforced twice; destructive commands on 3 or more targets need the server count typed; sudo passwords use the memory-only session path.
- **Tests:**
  - Service: policy matrix, the policy changing between dialog and send, concurrency, quoting, cancel, timeout, one target disconnecting.
  - Broadcast skip rules.
  - Dialog typed confirmation.
  - Integration: two profiles against TestSshd running `echo {{@name}}; exit 3`.

### 5.11 Local terminal
- **What the user gets:**
  - "Local terminal" in the + menu, Quick connect and the palette (Ctrl+Shift+`).
  - Detected shells: $SHELL as a login shell; pwsh, Windows PowerShell, cmd, Git Bash and WSL distributions.
  - "Process exited with code N" with Restart.
  - A default-shell setting.
- **Design:**
  - `ShellCatalog` (injectable OS and file system; WSL list decoded from UTF-16LE).
  - `child_environment` cleaning (F5), plus TERM=xterm-256color.
  - `LocalShellBackend` over handu_pty.
  - A split starts a new shell. No auto-reconnect.
  - Saved local shell profiles are optional `endpoints` rows with protocol `local`.
- **Platforms:** Linux, macOS, Windows 10 1809+. Android unsupported.
- **Privacy and security:** no file descriptors leak to the child; no elevation; no output is recorded; activity records start and exit only.
- **Tests:**
  - Catalog, WSL decoding, environment cleaning, the Windows quoting table, layout round trip.
  - Native PTY tests (F6).
  - Widget test with a fake backend.

### 5.12 Telnet
- **What the user gets:**
  - A "Telnet connection" editor: host, port, encoding, Enter key, local echo, "Reach through SSH connection".
  - Unencrypted warnings in the editor, the list, the status bar and the first terminal line.
  - Check, Quick connect (`telnet host [port]`) and the palette.
- **Design:**
  - Pure Dart codec with RFC 1143 Q-method negotiation.
  - Accepted options: ECHO, SGA, TTYPE (XTERM-256COLOR), NAWS, BINARY.
  - Refused: NEW-ENVIRON (would leak the environment), TSPEED, XDISPLOC, LINEMODE.
  - IAC escaping; CR NUL / CR LF mapping.
  - Routing through an SSH server uses a dartssh2 `forwardLocal` channel.
  - Stored in `endpoints`. No saved passwords and no auto-login.
- **Platforms:** all four.
- **Tests:**
  - Codec: negotiation, loop prevention, IAC escaping in both directions, a split SB, TTYPE cycling, NAWS with 0xFF.
  - Fake-server integration; the SSH route through TestSshd.
  - The network inventory test.

### 5.13 Mosh
- **What the user gets:** an SSH | Mosh transport choice per connection, "Open with Mosh" for one-off use, and a status chip.
- **Design:**
  - Bootstrap over the verified SSH connection: run `mosh-server new -s -c 256 -l LANG=…` and parse `MOSH CONNECT <port> <key>`.
  - Start the installed `mosh-client` in a handu_pty, with MOSH_KEY in the child's environment only.
  - Refused over a jump chain unless a "Mosh address" override is set.
  - Options in `connections.mosh_options`.
- **Platforms:**
  - Linux and macOS: needs mosh-client; Homebrew paths are searched.
  - Windows and Android: unsupported.
- **Privacy and security:** mosh-client is GPL but separate, never linked or bundled; the key is never logged or stored; an idle timeout prevents orphaned servers.
- **Tests:**
  - Bootstrap parser fixtures; the jump-chain refusal; capability lookup.
  - Linux CI integration with `apt install mosh` (skipped if absent).

### 5.14 Serial
- **What the user gets:**
  - A "Serial connection" editor: port picker with stable names, baud rate, data bits, parity, stop bits, flow control, DTR/RTS, Enter key, echo.
  - Send break, DTR and RTS toggles, Reconnect.
  - A dialout-group hint on Linux.
  - Split is disabled with a reason.
- **Design:**
  - Our own FFI code; flutter_libserialport is LGPL and rejected.
  - POSIX (Linux, macOS): termios through libc, with per-OS struct layouts; TIOCEXCL; a reader isolate polling every 200 ms.
  - Windows: CreateFileW overlapped, DCB, the registry port list (`win32`).
  - A restored serial pane waits for the user to click Connect.
- **Platforms:** Linux, macOS, Windows. Android is unsupported this release (see Not doing).
- **Tests:**
  - Pure flag and DCB mapping; struct sizes; scanner over a fake file system.
  - **Pty-pair integration** in the container and on macOS CI.
  - **Manual:** real Windows COM I/O with an adapter.

### 5.15 Cloud server import (AWS, DigitalOcean, Azure)
- **What the user gets:**
  - Import → "From a cloud CLI": a 3-step dialog.
    1. CLI status and account (profile / context / subscription) plus regions.
    2. A results table marked New / Already imported / Address changed / Not in cloud.
    3. Address choice, username, key, grouping.
  - "Refresh from cloud" on groups created by an import.
- **Design:**
  - Runs `aws`, `doctl` and `az` with JSON output through LocalProcessRunner.
  - The app never runs a login command; it shows the exact command to copy (`aws sso login --profile P`, `doctl auth init`, `az login`).
  - Tolerant parsers run in an isolate. All CLI output is treated as untrusted: printable text only, length caps, host validation, 16 MiB cap, at most 5,000 servers.
  - Provenance goes in metadata `cloud.*`, shown read-only.
  - A refresh updates only the addresses the user ticks and never deletes; missing servers get a badge.
  - Telemetry opt-out variables are set (e.g. `AZURE_CORE_COLLECT_TELEMETRY=0`).
- **Platforms:** Windows, macOS, Linux (needsTool when no CLI is found; limited for Flatpak or Snap builds). Android unsupported.
- **Privacy and security:**
  - The app stores no cloud keys and never reads `~/.aws` and similar folders; the CLI talks to the provider with the user's own sign-in.
  - Account ids and ARNs are shown, never stored or logged.
  - PRODUCT_VISION, ARCHITECTURE_EVOLUTION and FEATURE_MATRIX P-01 must be updated: they currently list cloud as out of scope.
- **Tests:**
  - Parser fixtures, including hostile ones.
  - Planner diff.
  - The `.cmd` guard.
  - LocalProcessRunner: timeout, output cap, and `$(…)` passed literally.
  - Fake CLI scripts for the whole flow.
  - **Manual:** one real account per provider.

### 5.16 Ansible playbook runner
- **What the user gets:**
  - An Automation → Ansible page: playbook picker, target tree (excluded hosts greyed with a reason), Check mode on by default, Diff, tags, limit, forks, become and vault prompts.
  - A coloured output view with Save log.
  - "Run for real" opens a confirmation listing Production hosts, with a typed confirmation when any are included.
- **Design:**
  - The inventory is generated as JSON from the resolved SshTargets, including ProxyJump.
  - A known_hosts file is exported with the app's trusted public keys only; `StrictHostKeyChecking=yes`.
  - Vault keys are served by a short-lived `VaultAgentServer`: a 0600 socket in a 0700 temp directory, holding only the selected hosts' keys. Keys are never written to disk.
  - Password-auth hosts are excluded. Hosts whose policy is Off are excluded; read-only hosts are allowed in check mode only.
  - Become and vault prompts are typed straight into the handu_pty; the app never sees them.
  - Cancel sends SIGINT, then SIGTERM, then SIGKILL.
  - Temporary files are swept at startup.
- **Platforms:** Linux and macOS (needs ansible-playbook). Windows and Android unsupported.
- **Tests:**
  - Inventory builder, including a scan that finds no secrets; known_hosts format; argument injection rejected.
  - VaultAgentServer against SshAgentClient (0600 socket, removed after close).
  - CI integration: ansible-core from pip, a ping playbook against TestSshd in check mode, real mode, cancel, and an unknown host key failing strictly.

### 5.17 Launch links ("API bridge", narrow)
- **What the user gets:**
  - `handulink --open <uuid>` and `--open-name "web-1"` (command line only).
  - `handulink://open/ssh|sftp/<uuid>` (URLs off by default).
  - "Copy launch link" and "Copy command line" in the connection menu.
  - A confirmation before opening; the app lock comes first.
- **Design:**
  - A strict `LaunchRequestParser`: no hosts, commands or query parameters.
  - Single-instance forwarding:
    - Linux: GApplication `HANDLES_COMMAND_LINE`.
    - Windows: named mutex plus WM_COPYDATA.
    - macOS: Apple Events.
  - The `app_links` package receives URLs.
  - The scheme is registered by the installers and packages (.desktop, Inno/MSIX, Info.plist).
- **Platforms:**
  - Linux, macOS, Windows: available. A bare AppImage or the Windows zip gets the command line only.
  - Android: links only, off by default.
- **Privacy and security:** no socket, no token and no vault reads; a link can only *open* an existing connection.
- **Tests:**
  - Parser rejection table: hosts, commands, query parameters, non-UUIDs, wrong schemes, overlong input, percent-encoding tricks.
  - Handler widget tests.
  - Linux xvfb test that a second process forwards its arguments and exits.

---

## 6. New dependencies and licences

| Dependency | Version | Licence | Platforms | Why |
|---|---|---|---|---|
| `handu_pty` (vendored fork of flutter_pty 0.4.2, path dependency) | in repo | MIT (TerminalStudio notice kept) | Linux, macOS, Windows | Local terminal, Mosh, Ansible prompts |
| `local_auth` | ^3.0.4 | BSD-3 | Android, macOS, Windows | Biometric unlock |
| ↳ `local_auth_android` 2.4.0 / `local_auth_darwin` 2.2.0 / `local_auth_windows` 2.0.2 | (transitive) | BSD-3 | | |
| ↳ `androidx.biometric`, `androidx.fragment` | (transitive) | Apache-2.0 | Android | |
| `androidx.appcompat:appcompat` | 1.7.x | Apache-2.0 | Android | Theme needed by BiometricPrompt |
| `app_links` | ^7.2.2 | Apache-2.0 | all | handulink:// URLs |
| `ffi` | ^2.1 (now direct) | BSD-3 | desktop | termios, PTY |
| `win32` | ^6.3 (now direct) | BSD-3 | Windows | Serial port, registry |
| `dartssh2` | **pinned 4.3.0** (was ^4.3.0) | MIT | all | Notice parsing depends on its debug text |

Already present and reused: cryptography (Apache-2.0), xterm2 / xterm2_core (MIT, with OSC 133 and SuggestionPortal), flutter_secure_storage, drift, riverpod.

**External programs (never linked or bundled; stated in THIRD_PARTY_NOTICES):**
- mosh-client and mosh-server (GPL-3)
- ansible-core (GPL-3)
- aws CLI (Apache-2.0)
- doctl (Apache-2.0)
- az (MIT)
- the user's OpenSSH ssh-agent

**Rejected:**
- flutter_libserialport and libserialport (LGPL-3)
- `pty` and `dart_pty` (unmaintained)
- unpatched flutter_pty (unsafe)
- any native CTAP library

---

## 7. Explicitly NOT done (and why)

See the `not_doing` list. In short:
- **Excluded by our rules or by safety:**
  - true vault encryption under the app-lock key;
  - native USB/NFC FIDO;
  - a scriptable API that reads the vault;
  - executing ProxyCommand;
  - SendEnv;
  - automatic use of system proxies;
  - saved Telnet passwords;
  - quick-connect history.
- **Not possible on that platform:** Linux biometrics, Windows Ansible, Windows and Android Mosh, Android agent features.
- **Scope trimmed to protect one big release:** Android USB serial, WSL Mosh, named workspaces, broadcast typing, NTLM proxies.

---

## 8. Verification strategy

1. **Linux container (every PR):**
   - `export PATH=/opt/flutter-sdk/flutter/bin:$PATH`
   - `flutter analyze`
   - `flutter test test/unit test/data test/widget`
   - `flutter test test/integration` against the local OpenSSH in `test/support/test_sshd.dart`, plus ssh-agent and ssh-keygen. This covers certificates, agent forwarding, proxies, environment variables, groups, history, multi-run, Telnet, the Mosh bootstrap and Ansible.
   - `flutter test packages/handu_pty`
   - pty-pair serial tests.
   - Migration tests v1 → v4 and v2 → v4 and v3 → v4.
   - The network-inventory guard and the profile-field guard.
2. **CI on `main`** (ci.yml and release.yml run only on main):
   - windows-2022: build, `flutter test packages/handu_pty` (ConPTY), Windows unit tests (quoting, DCB, `.cmd` guard).
   - macos-15: build, universal lipo check, handu_pty and termios size tests.
   - Android: build an APK with minSdk 24, with no native PTY code included.
   - Linux packages: .desktop scheme registration.

   Because these jobs run only on `main`, run a `workflow_dispatch` dry run of the release workflow on a release-candidate branch before the final merge, if the workflow allows it. Otherwise merge an RC version first.
3. **Manual device matrix (the owner must do or approve):**
   - **FIDO2:** a YubiKey on Linux, Windows 11 (OpenSSH ≥ 8.9 agent) and macOS (Homebrew OpenSSH agent): login, touch prompt, PIN, timeout.
   - **Biometrics:** Android 7/8 emulator (theme, no crash); Android 14 with a fingerprint, including adding a finger (it must turn off); saveToPhone and the APK installer after the FlutterFragmentActivity change; a Touch ID Mac, including adding a finger; a Mac without Touch ID; Windows 11 Hello face and PIN; RDP shows unavailable.
   - **Local terminal:** Windows 10/11 with PowerShell, cmd, Git Bash and WSL; a path with spaces and a non-ASCII user name; resize; macOS launched from Finder (PATH); Linux AppImage.
   - **Serial:** real USB-serial adapters (FTDI, CP210x, CH340) on each desktop OS, including unplugging mid-session.
   - **Mosh:** Linux and macOS to a real server, including a network change (roaming).
   - **Cloud:** one real account each on AWS (SSO profile), DigitalOcean and Azure.
   - **Ansible:** a real playbook with become.
   - **Launch links:** each package format (deb, rpm, AppImage, MSIX/Inno, zip, dmg).
   - **Proxy:** a real corporate HTTP proxy and Tor (Orbot on Android).
4. **Upgrade test:** install 0.3.5 with real data (connections, groups, keys, SFTP records, workspace layout), upgrade, and confirm everything behaves identically and every new feature is off.

---

## 9. Risks and mitigations

| Risk | Mitigation |
|---|---|
| One big release gives a large blast radius | Build-time feature flags as a contingency; one migration that already contains every column; RC on a branch; the upgrade test |
| Owning native C code (PTY fork, serial FFI) | Small, reviewed code (fork() child path async-signal-safe); per-OS CI; struct-size and pty tests; manual hardware checks |
| `pipelineChannelRequests` and debug-text parsing in dartssh2 | Enabled only when needed; exact version pin; guard test on the message strings |
| A code path reads raw profile fields after group settings | One resolver; effective providers; guard test |
| History captures a secret at an unusual prompt | Several skip rules; ignore patterns; per-server off; Clear; encrypted at rest; key shredding |
| Android activity and theme switch breaks the installer or saveToPhone | Regression pass on the manual matrix |
| FIDO, Hello and serial cannot be tested automatically | Fakes in CI plus the owner's manual hardware checklist, which is a release gate |
| CLI output formats change | Tolerant parsers; fixtures per CLI version; clear errors |
| GUI apps on macOS get a minimal PATH | Extra search directories plus per-tool path overrides |
| Users see the CLIs' own traffic as "the app phoning home" | Documented in NETWORK_OPERATIONS and the dialog; telemetry opt-outs set |
| Ctrl+Space clashes (emacs, tmux, macOS input source) | Rebindable; does nothing in the alternate screen; default mode is "When I ask" |
| Group defaults surprise users ("nearest wins" vs OpenSSH "first match wins") | Inherited chips in the UI, impact preview, docs |
| Version confusion: pubspec is 0.3.2+5 while CHANGELOG is at 0.3.5 | Settle at release: bump pubspec to 0.4.0+N and add a `## 0.4.0` section |

---

## 10. Docs to update
- **README.md:** feature list (protocols, authentication, productivity, integrations), the privacy statement, platform table.
- **docs/USER_GUIDE.md:** a section per feature, including:
  - AcceptEnv for environment variables;
  - the agent forwarding risk;
  - proxy setup;
  - certificate renewal;
  - FIDO2 with ssh-add;
  - group inheritance;
  - history and the optional OSC 133 snippet for bash/zsh (the app never injects it);
  - multi-run;
  - local, Telnet, Mosh and serial sessions;
  - cloud import;
  - Ansible;
  - launch links.
- **docs/INSTALL.md** (there is no PLATFORMS.md; the Platform support text lives here and in the app):
  - install mosh, ansible, aws/doctl/az;
  - Linux dialout group and keyring;
  - Windows OpenSSH agent ≥ 8.9;
  - Homebrew OpenSSH for FIDO on macOS;
  - scheme registration per package.
- **SECURITY.md:**
  - app lock threat model (a UI gate, not encryption);
  - what biometrics add;
  - agent forwarding allowlist;
  - history encryption and crypto-shredding;
  - Ansible's temporary agent;
  - link restrictions.
- **docs/FAQ.md:**
  - "variable not applied";
  - "proxy only allows port 443";
  - "security key not touched";
  - "no Linux biometrics";
  - "Ansible on Windows";
  - "why Telnet is unencrypted".
- **docs/DATABASE_SCHEMA.md:** v4.
- **docs/ARCHITECTURE.md / PROTOCOL_ARCHITECTURE.md:** TerminalBackend, the resolver, LocalProcessRunner, handu_pty.
- **docs/NETWORK_OPERATIONS.md:** every new socket and process.
- **docs/project/*:** PRODUCT_VISION, ARCHITECTURE_EVOLUTION, FEATURE_MATRIX (P-01 cloud, A-24, N-01..07 MCP still planned).
- **THIRD_PARTY_NOTICES.txt and NOTICE:** new dependencies and the external programs.
- **CHANGELOG.md:** a new `## 0.4.0` section above 0.3.5, written in the existing plain one-line style.


---

## Review findings folded into this plan

An independent reviewer checked the plan against the code. Verdict: Workable, but not ready to build as written. Most claims check out against the code: dartssh2 4.3.0 has agentHandler, a per-call environment map, pipelineChannelRequests, SSHIdentity.custom, SSHRawHostKey and SSHKeyPairAgent. capabilities.dart already has the limited, needsTool and unsupported levels. Schema v3 to v4 follows the existing migrations.dart pattern. There is no GPL or LGPL code in the plan. Five things need fixing before work starts. (1) Connection reuse ignores proxy, forwarding and env settings, so a proxied connection can silently go direct. (2) Agent forwarding and request pipelining are set on the shared SSHClient, not per session. (3) The exact pin to dartssh2 4.3.0 freezes out 4.5.0. (4) The RSA certificate algorithm naming is unspecified. (5) The release and CI plan assumes a pre-main dry run that release.yml forbids. Several smaller items are also wrong: the Flatpak/Snap claims, the glibc floor, secret-store key naming, Ansible with a proxy, and notice generation for the path package.

- **BLOCKER — Proxy / connection pooling (privacy).** ConnectionManager.existingFor reuses a live connection when _sameRoute(a, b) matches (lib/features/ssh/connection_manager.dart:43-58). _sameRoute compares only host, port, username and the jump-chain hops. If a user adds a proxy (for example Tor/Orbot) to a connection that is already open, new tabs, SFTP, monitoring and multi-run silently reuse the direct connection. The user believes traffic goes through the proxy and it does not. The same applies when agent forwarding, environment variables, the agent key fingerprint, the certificate or a group-inherited route changes. The pending-connect dedupe at line 82 uses the same check. The plan never mentions this.
  - **Change:** Add a route/security fingerprint to SshTarget (proxy id+host+port+type, agentForwarding mode, envVars hash, agentKeyFingerprint, per hop) and require it to match in _sameRoute and in the _pending map. When a saved profile changes while connected, show 'Reconnect to apply'. Add an integration test: open direct, add a proxy, open a second tab, and assert that the relay saw the connection.
- **BLOCKER — Agent forwarding scope (F7, 5.1).** agentHandler and pipelineChannelRequests are fields of SSHClient (dartssh2 ssh_client.dart:229, 271, 658). _sessionSetupRequests adds 'request agent forwarding' to EVERY session channel: shell, execute, and any command the app runs. Connections are shared across tabs, SFTP, forwards, the server monitor, multi-run and Telnet-via-SSH (ssh_connector.dart:41). Two consequences: (a) the claim 'final target only, interactive only' holds at hop level, but every monitor or job exec on that connection also requests forwarding, and the server can open auth-agent channels at any time (_handleAgentChannelOpen, line 1457). (b) Turning on pipelining for that client changes the refused-request semantics of every exec on the shared connection. The setting also cannot change without a reconnect.
  - **Change:** Say plainly that forwarding is connection-scoped. Either give forwarding/env shells a dedicated SSHClient that is not pooled, or document that monitoring and job execs on that connection also get forwarding, and keep 'Ask' as the effective prompt for every agent use. Include the forwarding mode in the pool key (see the pooling item). Test: with forwarding on, the server monitor exec on the same connection sends auth-agent-req, and the Ask dialog still gates signing.
- **MAJOR — dartssh2 pin.** The plan pins dartssh2 to exactly 4.3.0 so it can parse printDebug text ('SSHClient._setUpSession: the server refused to set environment variable: X, continuing'). pub.dev's latest is 4.5.0 (the lock is 4.3.0), so the pin freezes out security fixes in the SSH stack for a parsing convenience. The debug text also embeds the variable name, which then reaches the app's log path unless it is filtered.
  - **Change:** Use a caret range. Make the notice parser tolerant: on no match, show a generic 'some session options were refused' banner. Keep the guard test as a warning that is updated on upgrade, not a hard pin. Make sure printDebug output that carries env names never reaches the persistent error log, or redact it.
- **MAJOR — SSH certificates (5.4).** SSHIdentity.custom(type: '*-cert-v01@openssh.com') is used directly as publicKeyAlgorithm (ssh_client.dart:1237, 1698, 1709). For RSA certificates the algorithm must be rsa-sha2-256-cert-v01@openssh.com or rsa-sha2-512-cert-v01@openssh.com, and the signature format must match. The plan fixes this only for agent-held RSA certificates (F7). For stored RSA keys it uses signer: key.sign, which signs with whatever dartssh2's OpenSSHRsaKeyPair defaults to, so modern OpenSSH (ssh-rsa disabled) may reject it.
  - **Change:** Spell out the algorithm mapping for stored RSA certificates: type 'rsa-sha2-512-cert-v01@openssh.com' plus an explicit RSA-SHA512 signer. Add an integration test with an RSA user certificate signed by a CA, against an sshd with default PubkeyAcceptedAlgorithms.
- **MAJOR — Release / CI ordering (M9, section 8).** The plan proposes 'a workflow_dispatch dry run of the release workflow on a release-candidate branch'. release.yml says dispatch is 'refused on any branch but main' (job `if: github.ref == 'refs/heads/main'`), and every push to main publishes a GitHub release. The fallback 'merge an RC version first' therefore ships a public release. Native code (handu_pty CMake/Swift, win32 serial, the local_auth Android activity change) would first build on Windows, macOS and Android only after merge.
  - **Change:** Add a ci.yml dispatch or a separate build-only workflow (no publish, contents: read) that can run on a branch. That needs the owner's OK, because the 'release only from main' rule was a deliberate decision (task #19). Otherwise state plainly that the first Windows/macOS/Android build of the native pieces happens on main, and plan a '[skip release]' merge for it.
- **MAJOR — Linux packaging for native .so (F6, serial).** tool/package_linux.sh derives the minimum glibc from objdump over the bundle's lib/*.so (lines 47-50). A handu_pty built with close_range() (glibc 2.34) or other new symbols raises the floor for every package. The plan doesn't touch the packaging scripts.
  - **Change:** Call close_range through syscall(), falling back to a /proc/self/fd loop, rather than the glibc wrapper. Assert in the package_linux.sh check that the glibc floor did not change, and update the INSTALL.md minimums if it does.
- **MAJOR — Third-party notices for the vendored package.** tool/third_party_notices.py builds notices from .dart_tool/package_graph.json and package_config.json, and parses 'source: hosted' entries from the lockfile. A path dependency (packages/handu_pty) with the TerminalStudio MIT notice may be skipped or mishandled. The plan says 'THIRD_PARTY_NOTICES updated' but not how.
  - **Change:** Extend third_party_notices.py to handle path packages under packages/ by reading their LICENSE. Add a check that the TerminalStudio copyright line appears in the generated file.
- **MAJOR — Ansible with proxies and Telnet routes (5.16).** The inventory is built 'from the resolved SshTargets, including ProxyJump', but section 5.2 adds SOCKS/HTTP proxies on the first hop. OpenSSH can only reach those through ProxyCommand (nc/connect), which the app would then have to run or generate. The plan doesn't say what happens: either hosts are silently exposed directly (a privacy surprise for a Tor user), or the run breaks.
  - **Change:** Exclude proxied hosts from Ansible runs and show the reason in the greyed target tree ('reaches the server through a proxy; not supported for Ansible'). Add this to the not_doing list.
- **MINOR — Platform honesty: Flatpak/Snap.** Section 5.15 says cloud import is 'limited for Flatpak or Snap builds'. The repo has no Flatpak or Snap packaging (packaging/linux and tool/package_linux.sh build deb, rpm, AppImage and tar.gz only).
  - **Change:** Remove the claim, or say 'sandboxed packages (none shipped today)'.
- **MINOR — Secret-store key naming (F1).** The new keys mix two schemes: 'connection.<id>.env.<varId>' and 'app.lock.biometric' use dots, while 'group-env:<groupId>:<name>' uses colons and is keyed by NAME. Renaming a group variable orphans its secret, and the CredentialVault cleanup-by-prefix becomes error-prone.
  - **Change:** Use one dotted scheme keyed by stable ids (e.g. 'group.<groupId>.env.<varId>'). Add a test that deleting a group or connection removes every key under its prefix.
- **MINOR — Biometric unlock Android (5.6).** MainActivity.kt extends FlutterActivity and has a custom onActivityResult path (line ~127, commented 'FlutterActivity is not a ComponentActivity, so result contracts are not available'). Switching to FlutterFragmentActivity is more than a theme change: that saveToPhone/APK-installer code should move to Activity Result contracts. The current themes are @android:style/Theme.Black.NoTitleBar, so LaunchTheme, NormalTheme and values-v31 all need AppCompat parents.
  - **Change:** List the MainActivity refactor (result contracts) and all three style files as explicit M7 tasks, with a Robolectric or instrumentation test for the save/install result path.
- **MINOR — Biometric 'authoritative flag' claim.** Storing the 'on' flag in the secret store stops a database-only edit. But local_auth returns only a bool, so anyone who can patch the process bypasses it. The plan does say the lock is a UI gate. local_auth_windows cannot enforce biometricOnly.
  - **Change:** Keep the SECURITY.md wording. Make sure the Windows capability detail says 'Windows Hello (PIN also accepted)', and that biometricOnly is not passed on Windows, so the call does not throw.
- **MINOR — Group-level settings vs connection pooling and backups.** Changing a group default (route, proxy, user) changes the effective SshTarget of every child, but open pooled connections keep the old route (see the pooling item). Backups export connections 'flattened plus inherits'. On import into 0.4.0 the plan doesn't say which wins: the flattened value or the inherits list. Old builds (backup version 1) will read the flattened values, which is fine.
  - **Change:** Define it: on import, fields listed in 'inherits' are restored as inherited only if the referenced group defaults were also imported; otherwise keep the flattened value. Add a round-trip test for both cases.
- **MINOR — Command history crypto details.** There is one global key with HKDF subkeys. 'Clear this server's history' deletes rows but cannot crypto-shred, because the key is shared, and deleted SQLite pages and WAL frames keep the ciphertext. That is acceptable, but the 'crypto-shredding' wording only holds for Clear all. On Linux without libsecret, UnavailableSecretStore exists (lib/data/secure/secure_secret_store.dart:164), so the disabled-switch path is feasible.
  - **Change:** State in SECURITY.md that per-server clear deletes rows only. Optionally run VACUUM or `PRAGMA secure_delete=ON` for the command_history table after a clear, and test that it happens.
- **MINOR — Agent forwarding on Windows.** SshAgentClient._transactPipe opens the named pipe with File.open per transaction and does blocking reads (ssh_agent_client.dart:148-160). A FIDO touch waits up to 60 s on a forwarded sign, and concurrent forwarded requests from several remote agent channels then serialise or hold isolate I/O threads.
  - **Change:** Put forwardRaw on Windows in a small queue with a concurrency cap and per-request timeout. Test two concurrent forwarded sign requests with the fake agent.
- **MINOR — Capability test churn.** capabilities.dart currently returns planned() for serialPorts with the tool 'stty' (line 178-180). The new FFI serial implementation needs no stty, so the tools list and test/unit/capabilities_test.dart expectations change, not just the level.
  - **Change:** Drop 'stty' from the serial tools and update the test so the expected values are per-OS levels, including Android = unsupported for serial, local terminal, mosh and ansible.
