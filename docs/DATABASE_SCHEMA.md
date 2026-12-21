# Database schema

Everything the app keeps, apart from secrets, is in one local SQLite database
(Drift). Its path is shown in Settings → Backup & data → Location. Nothing in
it is sent anywhere; see [NETWORK_OPERATIONS.md](NETWORK_OPERATIONS.md).

The source of truth is `lib/data/database/tables.dart`; the tables below are
taken from the schema dump `drift_schemas/drift_schema_v4.json`.

## Conventions

- Ids are UUID strings, except in append-only history tables
  (`activity_events`, `job_logs`, `metric_samples`, `command_history`), which use an
  auto-increment integer so that rows written in the same second keep their
  order.
- Dates are stored as whole seconds since the Unix epoch (Drift's default).
- Booleans are `0` or `1`. Lists and maps are JSON text (`tags`, `metadata`,
  `params`, `details`, `extra`, `options`).
- Foreign keys are enforced (`PRAGMA foreign_keys = ON`). Deleting a
  connection removes its forwards, monitoring samples and command history;
  session and activity rows keep their content and lose the link
  (`set null`). Deleting a group removes its settings. A proxy that a
  connection, SFTP server or group setting still names cannot be deleted
  (`restrict`): the app first moves them to another proxy, or to a direct
  connection when the user chooses that, so nothing goes direct because its
  proxy disappeared.

## Secrets are not stored here

No password, private key, passphrase or token is written to this database.
`credentials.secret_ref`, `ssh_keys.private_key_ref` and
`ssh_keys.passphrase_ref` name entries in the operating system's credential
store (macOS Keychain, a DPAPI-encrypted file on Windows, Secret Service, Android
Keystore-encrypted storage), which
`CredentialVault` reads and writes. Activity events and job logs are redacted
before they are written (`redact`, `redactKnown`): known token and key
formats, `password=`-style pairs and the literal secrets the caller passes are
replaced. Summaries can still contain host names, user names and paths.

Secrets that belong to a record are named after the record's id under one
dotted scheme, and `CredentialVault.deleteConnection` / `deleteGroup` delete
everything under the record's prefix after the row:

| Credential-store name | Holds |
| --- | --- |
| `credential.<id>.password` | A saved password (also proxy passwords) |
| `key.<id>.private`, `key.<id>.passphrase` | A private key and its remembered passphrase |
| `connection.<id>.env.<varId>` | The value of a secret environment variable of a connection |
| `group.<id>.env.<varId>` | The value of a secret environment variable of a group |
| `command-history.key.v1` | The key that encrypts `command_history` (deleting it makes every stored command unreadable) |
| `app.lock.biometric` | Present while biometric unlock of the app lock is on; the settings flag alone never turns it on |

`<varId>` is the variable's stable id, so renaming a variable keeps its
secret. In the database a secret variable is stored with an empty value.

## Versions

| Version | Adds | Since |
| --- | --- | --- |
| 1 | `connection_groups`, `credentials`, `ssh_keys`, `terminal_profiles`, `connections`, `known_hosts`, `session_history`, `port_forwards`, `snippets`, `app_settings` | 0.1.0 |
| 2 | `activity_events`, `jobs`, `job_logs`, `metric_samples`, `endpoints` and their indexes; the column `connections.execution_policy` | 0.2.0 |
| 3 | `sftp_connections` and its index | 0.3.0 |
| 4 | `network_proxies`, `connection_group_settings`, `command_history` and its index; the columns `connections.agent_forwarding`, `proxy_id`, `env_vars`, `agent_key_fingerprint`, `inherited_fields`, `sftp_connections.proxy_id`, `agent_key_fingerprint`, `ssh_keys.certificate`, `certificate_path` | 0.4.0 |

Rules (`lib/data/migrations/migrations.dart`):

- A step only adds tables, columns and indexes. Version 2 adds one column
  with a default to `connections` (`execution_policy`, so every saved server
  starts at "Ask before changes") and rewrites no v1 row. Version 3 adds one
  table and changes no existing row: SSH connections are not copied into it.
  Version 4 adds three tables and nine columns, each nullable or with a
  default that keeps a saved record working as before: agent forwarding
  `off`, no proxy, no environment variables, nothing inherited from a group,
  no certificate. From v2, step 2 creates `sftp_connections` with its v4
  columns already, so step 3 adds them only where they are missing.
- A version that has been merged is never edited; a change gets a new
  version.
- Each step runs inside the transaction Drift opens for the upgrade, so a
  failed upgrade leaves the database at its old version.
- A database newer than the build refuses to open with a message, instead of
  being changed.
- `test/data/database_test.dart` upgrades every earlier schema to the current
  one with Drift's migration verifier, checks that every row of a filled v1
  database is still readable afterwards, and runs `PRAGMA foreign_key_check`.
  `test/data/schema_v4_test.dart` upgrades filled v1, v2 and v3 databases,
  checks the new columns' defaults and every v4 foreign key.

### Copy before an upgrade

Before upgrading an existing database, `DatabaseOpener` writes a consistent
copy of it next to the database with `VACUUM INTO`, named
`<database>.pre-v<new version>-<UTC time>` (for example `.pre-v2-…` before
the upgrade to version 2), and keeps the three newest copies.
SQLite schema changes cannot be undone in place: going back to an older
version of the app means restoring that copy with Settings → Backup & data →
Restore database. Settings shows where the copy is after an upgrade. A copy
that cannot be written is logged and does not stop the upgrade.

## Retention

History tables are pruned by `RetentionService` 30 seconds after start-up and
then daily, with deletes on indexed date columns. The periods are set in
Settings → Backup & data → History:

| Table | Kept | Default |
| --- | --- | --- |
| `activity_events` | Events newer than the period | 90 days |
| `jobs`, `job_logs` | Finished jobs (completed, failed, cancelled, interrupted) newer than the period, with their logs; unfinished jobs are always kept | 30 days |
| `metric_samples` | Samples newer than the period | 7 days |
| `session_history` | Sessions started within the activity period | 90 days |

Settings → Backup & data → Clear connection history removes all of
`session_history` at once. A job keeps at most 20,000 log lines of at most
4,000 characters each.

## Tables

The `endpoints` table holds saved services that are not SSH servers (the
Endpoints page; HTTP and HTTPS so far). `metric_samples` is written by the
monitoring module (Phase 2) and pruned by retention already.

### `connection_groups` (v1)

| Column | Type | Null | Notes |
| --- | --- | --- | --- |
| `id` | TEXT | no | primary key |
| `name` | TEXT | no | length 1–200 |
| `parent_id` | TEXT | yes | → `connection_groups.id` on delete set null |
| `sort_order` | INTEGER | no | default `0` |
| `color` | INTEGER | yes |  |

Indexes: `idx_groups_parent` (parent_id)

### `credentials` (v1)

| Column | Type | Null | Notes |
| --- | --- | --- | --- |
| `id` | TEXT | no | primary key |
| `label` | TEXT | no | length 1–200 |
| `username` | TEXT | no | default `''` |
| `secret_ref` | TEXT | no | unique |
| `created_at` | INTEGER (date, s) | no |  |
| `updated_at` | INTEGER (date, s) | no |  |
| `last_used_at` | INTEGER (date, s) | yes |  |

### `ssh_keys` (v1)

| Column | Type | Null | Notes |
| --- | --- | --- | --- |
| `id` | TEXT | no | primary key |
| `label` | TEXT | no | length 1–200 |
| `algorithm` | TEXT | no |  |
| `public_key` | TEXT | no |  |
| `fingerprint` | TEXT | no |  |
| `comment` | TEXT | no | default `''` |
| `encrypted` | INTEGER (bool) | no |  |
| `private_key_ref` | TEXT | no | unique |
| `passphrase_ref` | TEXT | yes |  |
| `source` | TEXT | no | default `'imported'` |
| `created_at` | INTEGER (date, s) | no |  |
| `updated_at` | INTEGER (date, s) | no |  |
| `last_used_at` | INTEGER (date, s) | yes |  |
| `certificate` | TEXT | yes | v4. An OpenSSH user certificate for the key, one line; public |
| `certificate_path` | TEXT | yes | v4. A certificate file read again at every connection |

`source` is `imported`, `generated` or (v4) `security_key` for a FIDO2 key
used through the SSH agent. A value the app does not know reads as
`imported`.

### `terminal_profiles` (v1)

| Column | Type | Null | Notes |
| --- | --- | --- | --- |
| `id` | TEXT | no | primary key |
| `name` | TEXT | no |  |
| `config` | TEXT | no |  |

### `connections` (v1)

| Column | Type | Null | Notes |
| --- | --- | --- | --- |
| `id` | TEXT | no | primary key |
| `name` | TEXT | no | length 1–200 |
| `host` | TEXT | no | length 1–255 |
| `port` | INTEGER | no | default `22` |
| `username` | TEXT | no | default `''` |
| `description` | TEXT | no | default `''` |
| `group_id` | TEXT | yes | → `connection_groups.id` on delete set null |
| `tags` | TEXT | no | default `'[]'` |
| `auth_method` | TEXT | no |  |
| `credential_id` | TEXT | yes | → `credentials.id` on delete set null |
| `key_id` | TEXT | yes | → `ssh_keys.id` on delete set null |
| `terminal_profile_id` | TEXT | yes | → `terminal_profiles.id` on delete set null |
| `startup_command` | TEXT | no | default `''` |
| `connect_timeout_seconds` | INTEGER | no | default `15` |
| `keep_alive_seconds` | INTEGER | no | default `30` |
| `compression` | INTEGER (bool) | no | default `0` |
| `jump_host_id` | TEXT | yes | → `connections.id` on delete set null |
| `proxy_jump` | TEXT | no | default `''` |
| `environment` | TEXT | no | default `'none'` |
| `execution_policy` | TEXT | no | default `'approval'`; v2. What the app may run here without a terminal: `approval` (ask before changes), `readOnly` or `off`. A name the app does not know reads as `off` |
| `metadata` | TEXT | no | default `'{}'` |
| `favorite` | INTEGER (bool) | no | default `0` |
| `sort_order` | INTEGER | no | default `0` |
| `created_at` | INTEGER (date, s) | no |  |
| `updated_at` | INTEGER (date, s) | no |  |
| `last_connected_at` | INTEGER (date, s) | yes |  |
| `connect_count` | INTEGER | no | default `0` |
| `agent_forwarding` | TEXT | no | default `'off'`; v4. `off`, `ask` or `on`; unknown values read as `off` |
| `proxy_id` | TEXT | yes | v4. → `network_proxies.id` on delete restrict |
| `env_vars` | TEXT | no | default `'[]'`; v4. JSON list of `{id, name, value, secret}`; a secret's `value` is always empty |
| `agent_key_fingerprint` | TEXT | yes | v4. With the agent login, offer only this key (`SHA256:…`) |
| `inherited_fields` | TEXT | no | default `'[]'`; v4. JSON list of setting names taken from the group (`username`, `port`, `login`, `jump`, `proxy`, `connectTimeout`, `keepAlive`, `compression`, `terminalProfile`, `startupCommand`, `envVars`, `agentForwarding`, `executionPolicy`, `environment`); empty means none |

Indexes: `idx_connections_group` (group_id), `idx_connections_favorite` (favorite), `idx_connections_last_connected` (last_connected_at)

### `known_hosts` (v1)

| Column | Type | Null | Notes |
| --- | --- | --- | --- |
| `id` | TEXT | no | primary key |
| `host_pattern` | TEXT | no |  |
| `key_type` | TEXT | no |  |
| `fingerprint` | TEXT | no |  |
| `public_key_base64` | TEXT | yes |  |
| `comment` | TEXT | no | default `''` |
| `source` | TEXT | no | default `'user'` |
| `revoked` | INTEGER (bool) | no | default `0` |
| `created_at` | INTEGER (date, s) | no |  |
| `last_seen_at` | INTEGER (date, s) | yes |  |

Indexes: `idx_known_hosts_pattern` (host_pattern)

### `session_history` (v1)

| Column | Type | Null | Notes |
| --- | --- | --- | --- |
| `id` | TEXT | no | primary key |
| `connection_id` | TEXT | yes | → `connections.id` on delete set null |
| `host` | TEXT | no |  |
| `port` | INTEGER | no |  |
| `username` | TEXT | no |  |
| `started_at` | INTEGER (date, s) | no |  |
| `ended_at` | INTEGER (date, s) | yes |  |
| `outcome` | TEXT | no |  |
| `error_message` | TEXT | yes |  |
| `latency_ms` | INTEGER | yes |  |

Indexes: `idx_history_connection` (connection_id, started_at), `idx_history_started` (started_at)

### `port_forwards` (v1)

| Column | Type | Null | Notes |
| --- | --- | --- | --- |
| `id` | TEXT | no | primary key |
| `connection_id` | TEXT | no | → `connections.id` on delete cascade |
| `name` | TEXT | no | default `''` |
| `type` | TEXT | no |  |
| `bind_host` | TEXT | no |  |
| `bind_port` | INTEGER | no |  |
| `target_host` | TEXT | no | default `''` |
| `target_port` | INTEGER | no | default `0` |
| `auto_start` | INTEGER (bool) | no | default `0` |
| `created_at` | INTEGER (date, s) | no |  |

Indexes: `idx_forwards_connection` (connection_id)

### `snippets` (v1)

| Column | Type | Null | Notes |
| --- | --- | --- | --- |
| `id` | TEXT | no | primary key |
| `name` | TEXT | no | length 1–200 |
| `command` | TEXT | no |  |
| `description` | TEXT | no | default `''` |
| `folder` | TEXT | no | default `''` |
| `tags` | TEXT | no | default `'[]'` |
| `always_confirm` | INTEGER (bool) | no | default `0` |
| `created_at` | INTEGER (date, s) | no |  |
| `updated_at` | INTEGER (date, s) | no |  |
| `use_count` | INTEGER | no | default `0` |

Indexes: `idx_snippets_folder` (folder)

### `app_settings` (v1)

| Column | Type | Null | Notes |
| --- | --- | --- | --- |
| `key` | TEXT | no | primary key |
| `value` | TEXT | no |  |

### `activity_events` (v2)

| Column | Type | Null | Notes |
| --- | --- | --- | --- |
| `id` | INTEGER | no | primary key, auto-increment |
| `at` | INTEGER (date, s) | no |  |
| `category` | TEXT | no |  |
| `action` | TEXT | no |  |
| `outcome` | TEXT | no |  |
| `connection_id` | TEXT | yes | → `connections.id` on delete set null |
| `target` | TEXT | no | default `''` |
| `summary` | TEXT | no |  |
| `details` | TEXT | no | default `'{}'` |
| `duration_ms` | INTEGER | yes |  |
| `job_id` | TEXT | yes |  |

Indexes: `idx_activity_at` (at), `idx_activity_category` (category, at), `idx_activity_connection` (connection_id, at)

### `jobs` (v2)

| Column | Type | Null | Notes |
| --- | --- | --- | --- |
| `id` | TEXT | no | primary key |
| `kind` | TEXT | no |  |
| `title` | TEXT | no |  |
| `state` | TEXT | no |  |
| `execution_mode` | TEXT | no |  |
| `connection_id` | TEXT | yes | → `connections.id` on delete set null |
| `params` | TEXT | no | default `'{}'` |
| `result` | TEXT | yes |  |
| `progress` | REAL | yes |  |
| `progress_label` | TEXT | no | default `''` |
| `attempts` | INTEGER | no | default `0` |
| `max_attempts` | INTEGER | no | default `1` |
| `timeout_seconds` | INTEGER | yes |  |
| `idempotent` | INTEGER (bool) | no | default `0` |
| `error_message` | TEXT | yes |  |
| `created_at` | INTEGER (date, s) | no |  |
| `updated_at` | INTEGER (date, s) | no |  |
| `started_at` | INTEGER (date, s) | yes |  |
| `finished_at` | INTEGER (date, s) | yes |  |

Indexes: `idx_jobs_state` (state), `idx_jobs_created` (created_at)

### `job_logs` (v2)

| Column | Type | Null | Notes |
| --- | --- | --- | --- |
| `id` | INTEGER | no | primary key, auto-increment |
| `job_id` | TEXT | no | → `jobs.id` on delete cascade |
| `at` | INTEGER (date, s) | no |  |
| `level` | TEXT | no |  |
| `message` | TEXT | no |  |

Indexes: `idx_job_logs_job` (job_id, id), `idx_job_logs_at` (at)

### `metric_samples` (v2)

| Column | Type | Null | Notes |
| --- | --- | --- | --- |
| `id` | INTEGER | no | primary key, auto-increment |
| `connection_id` | TEXT | no | → `connections.id` on delete cascade |
| `at` | INTEGER (date, s) | no |  |
| `cpu_percent` | REAL | yes |  |
| `memory_used` | INTEGER | yes |  |
| `memory_total` | INTEGER | yes |  |
| `swap_used` | INTEGER | yes |  |
| `swap_total` | INTEGER | yes |  |
| `load1` | REAL | yes |  |
| `load5` | REAL | yes |  |
| `load15` | REAL | yes |  |
| `network_rx` | REAL | yes |  |
| `network_tx` | REAL | yes |  |
| `extra` | TEXT | no | default `'{}'` |

Indexes: `idx_metrics_connection` (connection_id, at), `idx_metrics_at` (at)

### `endpoints` (v2)

| Column | Type | Null | Notes |
| --- | --- | --- | --- |
| `id` | TEXT | no | primary key |
| `name` | TEXT | no | length 1–200 |
| `protocol` | TEXT | no |  |
| `host` | TEXT | no | default `''` |
| `port` | INTEGER | yes |  |
| `username` | TEXT | no | default `''` |
| `credential_id` | TEXT | yes | → `credentials.id` on delete set null |
| `via_connection_id` | TEXT | yes | → `connections.id` on delete set null |
| `group_id` | TEXT | yes | → `connection_groups.id` on delete set null |
| `tags` | TEXT | no | default `'[]'` |
| `options` | TEXT | no | default `'{}'` |
| `description` | TEXT | no | default `''` |
| `favorite` | INTEGER (bool) | no | default `0` |
| `created_at` | INTEGER (date, s) | no |  |
| `updated_at` | INTEGER (date, s) | no |  |
| `last_used_at` | INTEGER (date, s) | yes |  |

Indexes: `idx_endpoints_group` (group_id)

`protocol` is a protocol id from `ProtocolRegistry` (`https`, `http`, and from
v4 `telnet` and `serial`; older versions skip those on import). `port`
is null for the protocol's default. `options` is JSON without secrets; for
HTTP and HTTPS it holds `path` (path and query, starting with `/`) and, when
the user trusted a certificate, `pinnedCertificate` (SHA-256 of the
certificate, lowercase hex; a fingerprint is public, not a secret). Addresses
with a user name, password or token are refused when typed and when imported.
For `telnet`, `options` holds `encoding`, `enterKey` and `localEcho`, and
`via_connection_id` may name an SSH connection to reach the device through; a
Telnet endpoint never has a saved password. For `serial`, `host` is the port
name (`COM3`, `/dev/ttyUSB0`) and `options` holds `baudRate`, `dataBits`,
`parity`, `stopBits`, `flowControl`, `dtr`, `rts`, `enterKey` and `localEcho`.
`credential_id`, `username` and `tags` are not used by any protocol yet.

### `sftp_connections` (v3)

Saved SFTP servers. They are separate from `connections`: saving, changing or
deleting one never changes the other. Opening one records its own
`last_connected_at` and `connect_count`; it writes no `session_history` row,
whose `connection_id` refers to `connections`.

| Column | Type | Null | Notes |
| --- | --- | --- | --- |
| `id` | TEXT | no | primary key |
| `name` | TEXT | no | length 1–200 |
| `host` | TEXT | no | length 1–255 |
| `port` | INTEGER | no | default `22` |
| `username` | TEXT | no | default `''` (the default user name from Settings) |
| `description` | TEXT | no | default `''` |
| `group_id` | TEXT | yes | → `connection_groups.id` on delete set null |
| `tags` | TEXT | no | default `'[]'` |
| `auth_method` | TEXT | no | `password`, `publicKey`, `keyboardInteractive` or `agent` |
| `credential_id` | TEXT | yes | → `credentials.id` on delete set null |
| `key_id` | TEXT | yes | → `ssh_keys.id` on delete set null |
| `connect_timeout_seconds` | INTEGER | no | default `15` |
| `keep_alive_seconds` | INTEGER | no | default `30`; `0` turns keep-alive off |
| `jump_host_id` | TEXT | yes | → `connections.id` on delete set null. An SSH connection to reach the server through |
| `options` | TEXT | no | default `'{}'` |
| `favorite` | INTEGER (bool) | no | default `0` |
| `created_at` | INTEGER (date, s) | no |  |
| `updated_at` | INTEGER (date, s) | no |  |
| `last_connected_at` | INTEGER (date, s) | yes |  |
| `connect_count` | INTEGER | no | default `0` |
| `proxy_id` | TEXT | yes | v4. → `network_proxies.id` on delete restrict |
| `agent_key_fingerprint` | TEXT | yes | v4. With the agent login, offer only this key |

Indexes: `idx_sftp_connections_group` (group_id)

`options` is JSON without secrets: `remotePath` and `localPath` (start
folders; empty means home), `conflictPolicy` (`ask`, `overwrite`, `skip` or
`rename`), `preserveTimestamps` and `showHiddenFiles`. A password typed in the
SFTP form is stored in the credential store and referenced by `credential_id`,
like any saved password.

### `network_proxies` (v4)

Saved SOCKS5 and HTTP CONNECT proxies that connections and SFTP servers reach
their server (or first jump host) through.

| Column | Type | Null | Notes |
| --- | --- | --- | --- |
| `id` | TEXT | no | primary key |
| `name` | TEXT | no | length 1–200 |
| `type` | TEXT | no | `socks5` or `http`; unknown values read as `socks5` |
| `host` | TEXT | no | length 1–255 |
| `port` | INTEGER | no |  |
| `username` | TEXT | no | default `''` |
| `credential_id` | TEXT | yes | → `credentials.id` on delete set null. The proxy password, an ordinary saved password |
| `remote_dns` | INTEGER (bool) | no | default `1`. SOCKS5: the proxy looks up the server's name |
| `created_at` | INTEGER (date, s) | no |  |
| `updated_at` | INTEGER (date, s) | no |  |

### `connection_group_settings` (v4)

What a group gives the connections in it (and in its subgroups) that inherit
it: one row per group that sets anything. Every column but `group_id` is
nullable, and null means "not set here". SFTP servers never use group
settings.

| Column | Type | Null | Notes |
| --- | --- | --- | --- |
| `group_id` | TEXT | no | primary key; → `connection_groups.id` on delete cascade |
| `username` | TEXT | yes |  |
| `port` | INTEGER | yes |  |
| `auth_method` | TEXT | yes | with `credential_id` and `key_id`, one login bundle |
| `credential_id` | TEXT | yes | → `credentials.id` on delete set null |
| `key_id` | TEXT | yes | → `ssh_keys.id` on delete set null |
| `jump_host_id` | TEXT | yes | → `connections.id` on delete set null; with `proxy_jump`, one jump bundle |
| `proxy_jump` | TEXT | yes |  |
| `proxy_id` | TEXT | yes | → `network_proxies.id` on delete restrict |
| `connect_timeout_seconds` | INTEGER | yes |  |
| `keep_alive_seconds` | INTEGER | yes |  |
| `compression` | INTEGER (bool) | yes |  |
| `terminal_profile_id` | TEXT | yes | → `terminal_profiles.id` on delete set null |
| `startup_command` | TEXT | yes |  |
| `execution_policy` | TEXT | yes |  |
| `environment` | TEXT | yes |  |
| `agent_forwarding` | TEXT | yes | `off`, `ask` or `on` |
| `env_vars` | TEXT | yes | JSON list as in `connections.env_vars`; merged with the connection's, whose names win |

### `command_history` (v4)

Commands typed on servers where the user turned command history on (off by
default). Nothing here can be read without the key in the credential store.

| Column | Type | Null | Notes |
| --- | --- | --- | --- |
| `id` | INTEGER | no | primary key, auto-increment |
| `connection_id` | TEXT | no | → `connections.id` on delete cascade |
| `digest` | TEXT | no | keyed HMAC of the command, to find repeats |
| `sealed` | BLOB | no | the command, AES-256-GCM with the connection id as associated data |
| `use_count` | INTEGER | no | default `1` |
| `first_used_at` | INTEGER (date, s) | no |  |
| `last_used_at` | INTEGER (date, s) | no |  |

Unique: (`connection_id`, `digest`). Indexes: `idx_command_history_connection` (connection_id, last_used_at)

Never included in exports. "Clear all" deletes the rows and the key.
