# Feature matrix

Every feature requested for Handu Connection Manager, with its priority,
dependencies, status, platform support and test requirements. This is the
progress tracker: a row changes when the code changes, never before.

[IMPLEMENTATION_ROADMAP.md](IMPLEMENTATION_ROADMAP.md) orders the work;
[ARCHITECTURE_EVOLUTION.md](ARCHITECTURE_EVOLUTION.md) explains the design;
[DEVELOPMENT_STATUS.md](DEVELOPMENT_STATUS.md) has the details of what works
today.

## Legend

**Status**

| Status | Meaning |
| --- | --- |
| Implemented | Works and is covered by the tests listed |
| Partially implemented | Works for part of the scope; the row says which part |
| Prototype | Code exists but is not ready for everyday use |
| Planned | Designed; not started |
| Blocked | Cannot be done with the current dependencies or platform; the row says why |
| Unsupported | Will not work on the platform named |
| Removed | Out of scope by the local-only requirement |

**Priority**: P0 foundation that other work needs (phases 0–1); P1 core
administration and DevOps (phases 2–3); P2 extended connectivity and local AI
(phases 4–5); P3 extended ecosystem (phase 6).

**Platforms**: L Linux, M macOS, W Windows, A Android. "All" means all four.
A platform in brackets is supported with limits explained in the row or in
[docs/PLATFORM_SUPPORT.md](docs/PLATFORM_SUPPORT.md).

**Tests**: U unit tests; I integration tests against a real local service
(OpenSSH, PostgreSQL, Redis, SQLite, a fake protocol server in the test);
W widget tests (every page is rendered at desktop and phone sizes, light and
dark, and checked for overflow); M manual check (needs a GUI client,
hardware, or a platform CI does not run).

## Core infrastructure (phases 0–1)

| ID | Feature | Pri | Depends on | Status | Platforms | Tests |
| --- | --- | --- | --- | --- | --- | --- |
| CORE-01 | Protocol registry: descriptors, capabilities, lifecycle states, reconnect policy | P0 | — | Partially implemented (registry of SSH, HTTPS and HTTP with features, encryption and security notes; reconnect policy used by terminals; session lifecycle states come with the first adapter that keeps a session, see [docs/PROTOCOL_ARCHITECTURE.md](docs/PROTOCOL_ARCHITECTURE.md)) | All | U |
| CORE-02 | Remote execution: exit codes, stderr, timeouts, cancellation, streaming, sudo | P0 | SSH stack | Implemented (`features/remote`; a stopped command's process group is killed on the server) | All | U, I (sshd, fake sudo) |
| CORE-03 | Local process execution without a shell | P0 | — | Implemented (`LocalProcessRunner`) | L M W | U, I |
| CORE-04 | Background job engine: persistent state, queue, retry, timeout, cancel, progress, logs | P0 | CORE-05 | Implemented (`features/jobs`; jobs run while the app is open; one job kind so far: a command on one server) | All | U, W |
| CORE-05 | Schema v2 migration with a copy of the database taken before upgrading | P0 | — | Implemented (v2 adds activity, jobs, job logs, metric samples, endpoints; `VACUUM INTO` copy, three kept) | All | U (migration verifier, every v1 row kept, copies) |
| CORE-06 | Data retention for history tables | P0 | CORE-05 | Implemented (activity, finished jobs with logs, metric samples; periods in Settings → Backup & data) | All | U |
| CORE-07 | Platform capability registry and Settings → Platform | P0 | — | Implemented | All | U, W |
| CORE-08 | Shell quoting and input validators (PIDs, unit names, container references, paths) | P0 | — | Implemented | All | U (incl. round trip through /bin/sh) |
| CORE-09 | Command risk classification (read-only, modifying, destructive) | P0 | CORE-08 | Implemented (heuristic; see SECURITY.md) | All | U |
| CORE-10 | Per-server execution policy (disabled, read-only, with approval) | P0 | CORE-09 | Implemented ("Commands from the app" in the connection editor: Ask before changes, the default; Read-only; Off. Checked by `ExecutionGate` in the run dialog, in "Run again" and in the job just before the command is sent; an approval covers one run; an import never loosens a server's policy. Background commands are the only such path today; L-01, M-08 and N-05 will use it) | All | U, W, I (sshd) |
| CORE-11 | Path traversal guard for local and remote paths | P0 | — | Implemented; used by SFTP downloads | All | U |
| CORE-12 | Persistent local error log (rotating, redacted) | P0 | — | Implemented | All | U |
| CORE-13 | Shared UI: charts, sparklines, usage bars, data table, skeletons | P0 | — | Implemented (widgets and tests in `lib/shared/viz/` and `lib/shared/widgets/`; stat tiles on the dashboard and skeletons on list pages are in use; charts, sparklines, usage bars and the data table are used by the Server Monitor, step 2.2) | All | W |
| CORE-14 | Grouped, collapsible sidebar | P0 | — | Implemented (sections fold from their heading, stay folded across restarts, still show the open page and any live work; the phone menu folds the same way) | All | W |

## Local-only requirements

| ID | Requirement | Pri | Depends on | Status | Platforms | Tests |
| --- | --- | --- | --- | --- | --- | --- |
| LO-01 | Starts and works without internet access | P0 | — | Implemented | All | W (offline_startup_test) |
| LO-02 | No account, registration or external identity provider | P0 | — | Implemented | All | Code inspection |
| LO-03 | All data stored locally (SQLite, OS credential store) | P0 | — | Implemented | All | U |
| LO-04 | Secrets only in the OS credential store | P0 | — | Implemented | All | U (table dump) |
| LO-05 | No cloud services, hosted APIs or remote configuration | P0 | — | Implemented | All | Network inventory test |
| LO-06 | No telemetry, analytics or crash uploads | P0 | — | Implemented | All | Network inventory test (package deny list) |
| LO-07 | Every outbound network operation listed in docs/NETWORK_OPERATIONS.md and enforced by a test | P0 | — | Implemented | All | U (network_inventory_test) |
| LO-08 | No automatic downloads or network calls at startup; the daily update check (on by default at the owner's request, can be turned off) waits a minute after start and downloads nothing by itself | P0 | — | Implemented | All | W (offline_startup_test, update_banner_test), U |
| LO-12 | In-app updates: check GitHub's latest release, announce it, and on "Update now" download it, verify it against the release's SHA256SUMS and replace the installed version (Windows installer, macOS app, AppImage, .deb/.rpm with the administrator's password, Linux archive, Android installer) | P0 | LO-08 | Partially implemented: check, announcement, download and checksum tested; replacing the installed version is written for each package but not yet tried on a real installation of each system | All | U, W |
| LO-09 | Network operations report clearly when the network is unavailable | P0 | — | Implemented for SSH; each module adds its own | All | U, W |
| LO-10 | Encrypted local backup and restore (export file) | P0 | — | Implemented | All | U |
| LO-11 | Errors logged locally; diagnostics exported only by the user | P0 | CORE-12 | Implemented | All | U |

## Module A: Connection management

| ID | Feature | Pri | Depends on | Status | Platforms | Tests |
| --- | --- | --- | --- | --- | --- | --- |
| A-01 | Connection profiles: groups, tags, favourites, environments, notes, metadata | — | — | Implemented | All | U, W |
| A-02 | Password, private-key and keyboard-interactive authentication | — | — | Implemented (keyboard-interactive tested by hand) | All | I (sshd) |
| A-03 | SSH agent (Unix socket; Windows OpenSSH pipe) | — | — | Implemented; Pageant unsupported | L M W; A unsupported | I (ssh-agent) |
| A-04 | ProxyJump and multi-hop jump hosts, cycle detection | — | — | Implemented | All | U, I (sshd) |
| A-05 | Keepalive interval and connect timeout per connection | — | — | Implemented | All | U |
| A-06 | Connection health checks (reachability, latency, auth result) | P1 | CORE-01 | Implemented on demand ("Check reachability": connect time and SSH version without logging in; through jump hosts the first hop is checked and the result says so; login results come from the connection history). No background checks | All | U, W, I (sshd, fake servers) |
| A-07 | Reconnection policies (backoff, attempts, retryable errors only) | P0 | CORE-01 | Implemented for terminals (`ReconnectPolicy`: 2 s doubling to at most 1 min, ±20 % jitter, attempts from Settings; never after a rejected login or host key) and manual reconnect | All | U |
| A-08 | Multiple authentication identities per connection (fallback order) | P1 | — | Planned | All | U, I (sshd) |
| A-09 | Per-connection environment variables for shells | P1 | — | Planned (server must `AcceptEnv`; startup command works today) | All | I (sshd) |
| A-10 | ssh_config import, reporting unsupported directives | — | — | Implemented | All | U |
| A-11 | OpenSSH-compatible export (ssh_config) | — | — | Implemented | All | U |
| A-12 | Known-hosts management and import | — | — | Implemented | All | U, W |
| A-13 | Key generation (Ed25519, RSA) and inspection (fingerprint, type, bits) | — | — | Implemented | All | U |
| A-14 | SSH certificates | P2 | SSH engine | Blocked: dartssh2 has no certificate authentication | — | — |
| A-15 | FIDO2/security keys | P2 | SSH engine | Blocked: dartssh2 does not support `sk-*` keys | — | — |
| A-16 | Agent forwarding | P2 | SSH engine | Blocked: dartssh2 has no agent channel | — | — |
| A-17 | Compression, X11 forwarding | P3 | SSH engine | Blocked: not in dartssh2 | — | — |
| A-18 | Quick connect, connection history, favourites, recent | — | — | Implemented | All | W |

### Protocol adapters

| ID | Feature | Pri | Depends on | Status | Platforms | Tests |
| --- | --- | --- | --- | --- | --- | --- |
| A-20 | SSH adapter (wraps the existing stack) | P0 | CORE-01 | Implemented (SSH is a registry entry backed by the existing, unchanged stack; reachability check added) | All | U, I (sshd) |
| A-21 | SFTP adapter (wraps the existing stack) | P0 | CORE-01 | Implemented (SFTP connections are saved on their own in `sftp_connections`, over the existing stack; files can also be browsed over an SSH connection) | All | U, I (sshd) |
| A-22 | HTTP/HTTPS endpoint adapter: status, latency, certificate, pinned self-signed certificates | P0 | CORE-01 | Implemented (one direct GET; status, response time, server, redirect target; certificate details; a refused certificate can be trusted by its SHA-256 after confirmation, compared with the server's own certificate before the request is sent) | All | U, W, I (local HTTP and TLS servers, openssl certificates) |
| A-23 | Saved non-SSH endpoints (`endpoints` table) | P0 | CORE-05 | Implemented for HTTP and HTTPS (Endpoints page: add, edit, delete, check, check all, open in the browser; in backups; addresses with passwords or tokens are refused). Tags, groups and reaching an endpoint through an SSH connection are not in the editor yet | All | U, W |
| A-24 | Telnet adapter and terminal, with an unencrypted-connection warning | P2 | CORE-01, terminal backend seam | Planned | All | U, I (fake server) |
| A-25 | VNC client (RFB 3.8; None and VNC authentication; Raw, CopyRect) | P2 | CORE-01 | Planned | All | U, I (fake server), M |
| A-26 | RDP through the system client (generated `.rdp` file or `xfreerdp` arguments) | P2 | CORE-07 | Planned | L M W; A unsupported | U, M |
| A-27 | Serial connections (`stty` + device file) | P2 | CORE-07, terminal backend seam | Planned | L M; W A unsupported | U, M |
| A-28 | Mosh | P3 | Q-01 | Blocked: needs a local terminal (Q-01) and `mosh-client` | L M; W A unsupported | M |

## Module B: Server monitoring

| ID | Feature | Pri | Depends on | Status | Platforms | Tests |
| --- | --- | --- | --- | --- | --- | --- |
| B-01 | CPU utilisation, per-core usage, core count | P1 | CORE-02 | Implemented: busy share on the server card, tile and chart (steal and I/O wait drawn when the server has any); per-processor shares in the Processors card; processor model and count in the System card | All | U (parser), I (sshd), W |
| B-02 | Memory and swap | P1 | CORE-02 | Implemented: tiles with used share, memory chart, totals in the System card | All | U, I, W |
| B-03 | Disk utilisation, filesystems, inodes | P1 | CORE-02 | Implemented: Disks card with used and free space and the filesystem type, inode use shown from 80%, memory filesystems hidden until asked for; the fullest disk on the server card | All | U, I, W |
| B-04 | Network throughput and interface statistics | P1 | CORE-02 | Implemented: received and sent totals (tiles, chart, server card) that count each packet once; per-interface rates, with receive and send errors and drops since the interface came up; loopback hidden | All | U, I, W |
| B-05 | Uptime, load averages, host name, OS, kernel | P1 | CORE-02 | Implemented: uptime tile and start time, load tile and chart with the processor count marked, host name, OS and kernel in the System card and page header; a restart between readings is noted | All | U, I, W |
| B-06 | Temperatures where the kernel exposes them | P1 | CORE-02 | Implemented: Temperatures card (hwmon sensors, or thermal zones when there are none), hottest first, with a warning from 85 °C | All | U, W |
| B-07 | Hardware information (CPU model, memory, DMI where readable) | P1 | CORE-02 | Implemented: System card with processor model and count, memory and swap totals, vendor and product, and firmware version where readable without root | All | U, I, W |
| B-08 | Top processes | P1 | CORE-02 | Implemented: sortable process table on a server's page (CPU share, memory, owner, state, threads), read only while it is open; kernel threads hidden by default; a renamed process cannot pass for another; command lines are never read | All | U, I, W |
| B-09 | Live monitoring with configurable polling, paused when not visible | P1 | B-01..B-08 | Implemented: every 2 to 60 seconds (setting), one poll at a time per server; nothing is polled while the app is hidden, the page is left, or the user pauses; reconnects with back-off after network failures and stops on a refused login or host key | All | U (fake time), W, I (sshd) |
| B-10 | Local history and charts | P1 | CORE-05, CORE-13 | Implemented: one averaged sample a minute per polled server in the local database (kept 7 days by default, setting), charts for the last 15 minutes live and 1 hour to 7 days from history | All | U, W, I |
| B-11 | Several servers at once (bounded) | P1 | B-09 | Implemented: up to 8 watched servers on the overview, each polled only while the overview is shown; servers with commands off are never connected | All | U, W |
| B-12 | Server comparison | P1 | B-11 | Implemented: up to 4 servers on one chart (CPU, memory, load, received, sent) over 1 hour to 7 days, from saved history only, without connecting | All | W |
| B-13 | Monitoring alerts | P3 | T-01 | Planned | All | U |
| B-14 | Report export (CSV, JSON, Markdown) | P1 | B-10 | Implemented: the live window or a history range as CSV, JSON or a Markdown summary, saved where the user chooses; figures and the server name only | All | U |
| B-15 | Collector interface allowing a future lightweight agent | P1 | — | Implemented (`MetricsCollector`; today `ShellMetricsCollector` runs read-only scripts over SSH, and asks the server's execution policy first) | All | U, I |
| B-16 | Linux only for now; other systems reported as unsupported | P1 | — | Implemented: a server that is not Linux is shown as not supported, with the system it reported, and is not polled again until the user retries | All | U |

## Module C: Process manager

| ID | Feature | Pri | Depends on | Status | Platforms | Tests |
| --- | --- | --- | --- | --- | --- | --- |
| C-01 | List processes with PID, user, CPU, memory, command line | P1 | CORE-02 | Planned | All | U (parser), I |
| C-02 | Search, filter by user, sort by CPU, memory, PID, name | P1 | C-01 | Planned | All | U, W |
| C-03 | Process details (status, threads, start time, parent, cwd where readable) | P1 | C-01 | Planned | All | U, I |
| C-04 | Send signals (TERM, KILL, HUP, INT, STOP, CONT) with confirmation, optionally with sudo | P1 | CORE-08, CORE-10 | Planned | All | U, I |
| C-05 | Automatic refresh | P1 | C-01 | Planned | All | W |

## Module D: Service manager (systemd)

| ID | Feature | Pri | Depends on | Status | Platforms | Tests |
| --- | --- | --- | --- | --- | --- | --- |
| D-01 | List services with runtime state and startup (enablement) state shown separately | P1 | CORE-02 | Planned | All | U (parser), I |
| D-02 | Search and filter (failed, running, enabled) | P1 | D-01 | Planned | All | U, W |
| D-03 | Service details and dependencies | P1 | D-01 | Planned | All | U |
| D-04 | Start, stop, restart, reload with confirmation | P1 | CORE-08, CORE-10 | Planned | All | U, I (where systemd runs) |
| D-05 | Enable and disable | P1 | D-04 | Planned | All | U |
| D-06 | Failed services view | P1 | D-01 | Planned | All | U |
| D-07 | Service logs (journalctl -u) | P1 | E-02 | Planned | All | U |

## Module E: Log explorer

| ID | Feature | Pri | Depends on | Status | Platforms | Tests |
| --- | --- | --- | --- | --- | --- | --- |
| E-01 | Browse /var/log and other log folders | P1 | CORE-02 | Planned | All | I |
| E-02 | journalctl: system, per-unit, priority, time range | P1 | CORE-02 | Planned | All | U (parser), I |
| E-03 | Live streaming (`tail -F`, `journalctl -f`) with a bounded buffer | P1 | CORE-02 | Planned | All | U, I |
| E-04 | Search, regular expressions, severity and time filters, error highlighting | P1 | E-01 | Planned | All | U, W |
| E-05 | Large files read in windows (`tail -c`, `head -c`), never whole; virtualised list | P1 | E-01 | Planned | All | U, I |
| E-06 | Export the visible lines | P1 | E-04 | Planned | All | U |
| E-07 | Several servers side by side | P1 | E-03 | Planned | All | W |
| E-08 | Application logs at any path | P1 | E-01 | Planned | All | I |

## Module F: Storage

| ID | Feature | Pri | Depends on | Status | Platforms | Tests |
| --- | --- | --- | --- | --- | --- | --- |
| F-01 | Mounted filesystems: size, used, inodes, type, options | P1 | CORE-02 | Planned | All | U (parser), I |
| F-02 | Block devices and partitions (`lsblk`) | P1 | CORE-02 | Planned | All | U, I |
| F-03 | LVM (`pvs`, `vgs`, `lvs`; needs root on most systems) | P1 | CORE-02 | Planned | All | U |
| F-04 | Software RAID (`/proc/mdstat`) | P1 | CORE-02 | Planned | All | U |
| F-05 | Disk health (`smartctl`, when installed and permitted) | P1 | CORE-02 | Planned | All | U |
| F-06 | Usage charts | P1 | CORE-13 | Planned | All | W |
| F-07 | Filesystem browser | — | — | Implemented (SFTP page) | All | I, W |
| F-08 | No partitioning, formatting or filesystem changes (read-only module) | P1 | — | Planned | All | Code inspection |

## Module G: Docker

| ID | Feature | Pri | Depends on | Status | Platforms | Tests |
| --- | --- | --- | --- | --- | --- | --- |
| G-01 | Docker hosts reached over SSH (the `docker` CLI on the server; the daemon is never exposed) | P1 | CORE-02 | Planned | All | U, I (when Docker runs) |
| G-02 | Containers: list, start, stop, restart, pause, unpause, remove (confirmed) | P1 | G-01 | Planned | All | U (parser), I |
| G-03 | Inspect, configuration, resource statistics | P1 | G-01 | Planned | All | U |
| G-04 | Logs and live logs | P1 | G-01, CORE-02 streaming | Planned | All | U |
| G-05 | Shell in a container, run commands | P1 | G-01, terminal | Planned | All | M |
| G-06 | Images: list, pull, push, inspect, remove, layers | P1 | G-01 | Planned | All | U |
| G-07 | Registry search (`docker search`, run by the server) | P1 | G-01 | Planned | All | U |
| G-08 | Volumes: list, create, inspect, remove, usage | P1 | G-01 | Planned | All | U |
| G-09 | Networks: list, inspect, create, remove, connect, disconnect | P1 | G-01 | Planned | All | U |
| G-10 | Compose: projects, services, up, down, restart, logs, recreate | P1 | G-01 | Planned | All | U |
| G-11 | Compose: import, edit YAML, validate (`docker compose config`), environment variables | P1 | G-10 | Planned | All | U |

## Module H: Kubernetes

| ID | Feature | Pri | Depends on | Status | Platforms | Tests |
| --- | --- | --- | --- | --- | --- | --- |
| H-01 | Kubeconfig import (kept as a file reference; embedded credentials never copied into the database) | P2 | CORE-07 | Planned | All | U |
| H-02 | Clusters, context switching, namespaces | P2 | H-01 | Planned | All | U, I (fake API server) |
| H-03 | Pods, Deployments, ReplicaSets, StatefulSets, DaemonSets | P2 | H-02 | Planned | All | U, I |
| H-04 | Services, Ingress, ConfigMaps, PersistentVolumes, PersistentVolumeClaims, Events | P2 | H-02 | Planned | All | U, I |
| H-05 | Secrets: listed with values hidden; revealing one is explicit and never logged | P2 | H-02 | Planned | All | U |
| H-06 | Pod logs and live logs | P2 | H-03 | Planned | All | U, I |
| H-07 | Pod terminal (exec) | P2 | H-03 | Planned | All | M |
| H-08 | Resource usage (metrics API when installed) | P2 | H-02 | Planned | All | U |
| H-09 | YAML view, edit, apply; delete with confirmation | P2 | H-02 | Planned | All | U, I |
| H-10 | RBAC awareness (access reviews before actions) | P2 | H-02 | Planned | All | U |
| H-11 | Resource search and namespace filter | P2 | H-02 | Planned | All | W |

## Module I: Databases

| ID | Feature | Pri | Depends on | Status | Platforms | Tests |
| --- | --- | --- | --- | --- | --- | --- |
| I-01 | Saved database connections with credentials in the vault | P1 | CORE-05 | Planned | All | U, W |
| I-02 | Connection test | P1 | I-01 | Planned | All | I |
| I-03 | SSH tunnel through a saved connection | P1 | I-01, port forwarding | Planned | All | I (sshd + PostgreSQL) |
| I-04 | PostgreSQL (`postgres` package) | P1 | I-01 | Planned | All | I (local PostgreSQL) |
| I-05 | MySQL and MariaDB (`mysql1` package) | P1 | I-01 | Planned | All | I (when available), M |
| I-06 | SQLite files (local) | P1 | I-01 | Planned | All | I |
| I-07 | Redis (RESP client in the app) | P1 | I-01 | Planned | All | I (local Redis) |
| I-08 | MongoDB | P2 | I-01 | Planned (driver to be evaluated) | All | I |
| I-09 | Microsoft SQL Server | P3 | — | Blocked: no maintained pure-Dart driver | — | — |
| I-10 | Browse databases, schemas, tables, columns, indexes | P1 | I-04..I-07 | Planned | All | I |
| I-11 | Query editor with syntax highlighting and several tabs | P1 | I-10 | Planned | All | W |
| I-12 | Run and cancel queries | P1 | I-11 | Planned | All | I |
| I-13 | Query history and saved scripts | P1 | I-12, CORE-05 | Planned | All | U |
| I-14 | Results grid: paging, sorting, filtering | P1 | I-12 | Planned | All | W |
| I-15 | Export CSV, JSON, SQL inserts | P1 | I-14 | Planned | All | U |
| I-16 | Explain plans | P2 | I-12 | Planned | All | I |
| I-17 | Transactions (begin, commit, rollback) | P2 | I-12 | Planned | All | I |
| I-18 | Query formatting | P2 | I-11 | Planned | All | U |
| I-19 | Schema comparison | P3 | I-10 | Planned | All | U |
| I-20 | Backup and restore through `pg_dump`/`mysqldump` on the server | P2 | CORE-02 | Planned | All | I |

## Module J: File manager

| ID | Feature | Pri | Depends on | Status | Platforms | Tests |
| --- | --- | --- | --- | --- | --- | --- |
| J-01 | Local and remote browsers, two panes | — | — | Implemented | All | I, W |
| J-02 | Recursive transfers, transfer queue, bounded concurrency, cancel | — | — | Implemented | All | I (sshd) |
| J-03 | Permission editor, owner and group display | — | — | Implemented | All | I, W |
| J-04 | Confirmation before replacing existing files | — | — | Implemented | All | W |
| J-05 | Drag and drop | — | — | Implemented (desktop) | L M W | M |
| J-06 | Transfer history (persistent) | P1 | CORE-05 | Planned | All | U |
| J-07 | Checksum verification after transfer (SHA-256 on both sides) | P1 | CORE-02 | Planned | All | I (sshd) |
| J-08 | Resume interrupted transfers | P1 | J-06 | Planned | All | I (sshd) |
| J-09 | Bandwidth limit | P1 | — | Planned | All | U |
| J-10 | File preview and text editor | P1 | — | Planned | All | I, W |
| J-11 | Search, filters, exclusion patterns | P1 | — | Planned | All | U, W |
| J-12 | Directory comparison | P1 | J-07 | Planned | All | U, I |
| J-13 | Synchronisation: one-way and two-way, dry run first, conflicts shown, never silent overwrite | P1 | J-12 | Planned | All | U, I |
| J-14 | Remote-to-remote transfers (through the app) | P1 | J-02 | Planned | All | I |
| J-15 | Three-pane layout | P2 | J-01 | Planned | L M W | W |
| J-16 | Scheduled synchronisation | P2 | J-13, L-04 | Planned | All | U |
| J-17 | rsync when present on both ends | P2 | CORE-02 | Planned | L M | I |

## Module K: Network toolkit and tunnels

| ID | Feature | Pri | Depends on | Status | Platforms | Tests |
| --- | --- | --- | --- | --- | --- | --- |
| K-01 | Ping (system `ping`, from this computer or from a server) | P1 | CORE-03 | Planned | L M W; (A) from a server only | U (parser), I |
| K-02 | Traceroute | P1 | CORE-03 | Planned | L M W; (A) from a server only | U |
| K-03 | DNS lookup (A, AAAA, MX, TXT, NS, CNAME, PTR) | P1 | — | Planned | All | U, I |
| K-04 | TCP connectivity and port checks | P1 | — | Planned | All | I (local listener) |
| K-05 | HTTP/HTTPS test (status, headers, timing, redirects) | P1 | A-22 | Partially implemented (saved endpoints: status, `Server` header, time to response, redirect target; an ad-hoc test and all headers are not done) | All | I (local server) |
| K-06 | TLS certificate inspection | P1 | A-22 | Partially implemented (subject, issuer, validity, SHA-256 and trust of the server's certificate for saved HTTPS endpoints; the chain and other TLS services are not shown) | All | I (local server) |
| K-07 | IP address information (class, scope, reverse DNS; no external lookup services) | P1 | — | Planned | All | U |
| K-08 | Network interfaces (this computer and servers) | P1 | CORE-02 | Planned | All | U, I |
| K-09 | Routing table (servers) | P1 | CORE-02 | Planned | All | U |
| K-10 | DNS configuration (servers) | P1 | CORE-02 | Planned | All | U |
| K-11 | Socket statistics (`ss`) | P1 | CORE-02 | Planned | All | U |
| K-12 | Bandwidth measurement between this computer and a server over SSH | P2 | CORE-02 | Planned | All | I |
| K-13 | Local, remote and dynamic (SOCKS5) forwarding, start/stop, auto-start | — | — | Implemented | All | I (sshd) |
| K-14 | Tunnel groups | P1 | K-13 | Planned | All | U, W |
| K-15 | Tunnel health and auto-reconnect | P1 | K-13, A-07 | Planned | All | U, I |
| K-16 | Tunnel history | P1 | W-01 | Planned | All | U |

## Module L: Automation

| ID | Feature | Pri | Depends on | Status | Platforms | Tests |
| --- | --- | --- | --- | --- | --- | --- |
| L-01 | Run a command on selected servers (never all by default), bounded concurrency | P1 | CORE-02, CORE-10 | Planned | All | U, I (sshd) |
| L-02 | Per-server output, aggregated results, live status | P1 | L-01 | Planned | All | W |
| L-03 | Retry failed servers, cancel, per-run timeout | P1 | L-01 | Planned | All | U |
| L-04 | Export execution reports | P1 | L-01 | Planned | All | U |
| L-05 | Script library: Bash, Python, PowerShell, SQL | P1 | CORE-05 | Planned | All | U, W |
| L-06 | Script versions, parameters, environment variables | P1 | L-05 | Planned | All | U |
| L-07 | Execution profiles, server targeting, execution history, output capture | P1 | L-05, CORE-04 | Planned | All | U, I |
| L-08 | Scheduler (cron expressions) for scripts, commands, health checks, syncs, backups | P1 | CORE-04 | Planned (runs while the app is open) | All; (A) while in foreground | U |
| L-09 | Workflow builder with nodes (connect, command, health, file read/upload/download, connectivity, disk, condition, delay, retry, notify, report) | P2 | L-01, L-05 | Planned | L M W; (A) view only | U, W |
| L-10 | Workflow validation, dry run, history, retry, cancel | P2 | L-09 | Planned | All | U |
| L-11 | Ansible: inventories, playbooks, run, output, status (installed `ansible-playbook`) | P2 | CORE-03 | Planned | L M; W through WSL; A unsupported | U, I (when installed) |
| L-12 | Snippets with placeholders and destructive-command confirmation | — | — | Implemented | All | U, W |

## Module M: Local AI assistant (optional)

| ID | Feature | Pri | Depends on | Status | Platforms | Tests |
| --- | --- | --- | --- | --- | --- | --- |
| M-01 | Local engine connector: Ollama and OpenAI-compatible servers on this computer or private network; default 127.0.0.1 | P2 | — | Planned | All | U, I (fake engine) |
| M-02 | Endpoint policy: refuses public addresses after DNS resolution | P2 | — | Implemented (`LocalNetworkPolicy`) | All | U |
| M-03 | Chat: explain errors and commands, generate troubleshooting scripts | P2 | M-01 | Planned | All | U, W |
| M-04 | Server investigation with read-only collectors (CPU, memory, disk, processes, services, logs, network) | P2 | M-01, B, C, D, E | Planned | All | U |
| M-05 | Findings, evidence, causes, next steps, suggested commands | P2 | M-04 | Planned | All | U |
| M-06 | Log analysis: summaries, repeated errors, stack traces, patterns, correlation | P2 | M-01, E | Planned | All | U |
| M-07 | Documentation: inventory, software, services, configuration reports | P3 | M-01, U-01 | Planned | All | U |
| M-08 | Safety: read-only by default, command preview, approval, risk classification, allowlist, per-server permission, audit, redaction, no credentials | P2 | CORE-09, CORE-10, W-01 | Planned | All | U |
| M-09 | Works normally when no engine is available | P2 | M-01 | Planned | All | W |
| M-10 | Hosted AI providers (OpenAI, Anthropic, Gemini) | — | — | Removed | — | Network inventory test |

## Module N: Local MCP server (optional)

| ID | Feature | Pri | Depends on | Status | Platforms | Tests |
| --- | --- | --- | --- | --- | --- | --- |
| N-01 | Off by default; enabled in Settings | P2 | — | Planned | L M W; A unsupported | W |
| N-02 | stdio bridge program (`handu-mcp`) relaying to the running app over a user-private local socket | P2 | N-01 | Planned | L M W | I |
| N-03 | Token authentication, revocation, shutdown | P2 | N-02 | Planned | L M W | U, I |
| N-04 | Tools: connections, server info, CPU/memory, disks, services, approved logs, directory listing, download, upload, approved commands, Docker containers, monitoring | P2 | N-02, B–G | Planned | L M W | U, I |
| N-05 | Per-tool and per-connection authorisation, approval in the app for modifying tools, audit history | P2 | CORE-10, W-01 | Planned | L M W | U |
| N-06 | Clients: Claude Desktop, Claude Code, Cursor and other stdio MCP clients | P2 | N-02 | Planned | L M W | M |
| N-07 | Clients that only connect to hosted MCP servers (such as ChatGPT connectors) | — | — | Unsupported: needs a public endpoint | — | — |

## Module O: Windows management

| ID | Feature | Pri | Depends on | Status | Platforms | Tests |
| --- | --- | --- | --- | --- | --- | --- |
| O-01 | Transport: PowerShell over SSH (Windows OpenSSH server) | P2 | CORE-02 | Planned | All | U, M |
| O-02 | WinRM | P3 | — | Planned (to be evaluated; SSH preferred) | — | — |
| O-03 | Services | P2 | O-01 | Planned | All | U (parser) |
| O-04 | Event logs | P2 | O-01 | Planned | All | U |
| O-05 | Processes | P2 | O-01 | Planned | All | U |
| O-06 | Scheduled tasks | P2 | O-01 | Planned | All | U |
| O-07 | Disks, network interfaces, system information | P2 | O-01 | Planned | All | U |
| O-08 | Installed software | P2 | O-01 | Planned | All | U |

## Module P: Cloud management

| ID | Feature | Status |
| --- | --- | --- |
| P-01 | AWS, Azure and Google Cloud accounts, inventory, VM discovery, console shortcuts | Removed by the local-only requirement. Cloud VMs are managed like any server, over SSH |

## Module Q: Local terminals

| ID | Feature | Pri | Depends on | Status | Platforms | Tests |
| --- | --- | --- | --- | --- | --- | --- |
| Q-01 | Local shells (Bash, Zsh, Fish, PowerShell, CMD, WSL) in a pseudo-terminal | P2 | terminal backend seam, PTY package | Planned | L M W; A unsupported | I, M |
| Q-02 | Shell detection and profiles (working directory, environment variables) | P2 | Q-01, CORE-07 | Planned | L M W | U |
| Q-03 | Tabs, split panes, search, copy and paste, shortcuts (shared with SSH terminals) | — | — | Implemented for SSH | All | W |

## Module R: Git

| ID | Feature | Pri | Depends on | Status | Platforms | Tests |
| --- | --- | --- | --- | --- | --- | --- |
| R-01 | Repository discovery in chosen folders | P3 | CORE-03 | Planned | L M W | I (temporary repositories) |
| R-02 | Status, branches, history, diff | P3 | R-01 | Planned | L M W | U (parser), I |
| R-03 | Stage, commit, switch branches (refused when it would discard changes) | P3 | R-02 | Planned | L M W | I |
| R-04 | Fetch, pull, push, remotes (started by the user) | P3 | R-02 | Planned | L M W | I (local bare repository) |
| R-05 | Conflict inspection | P3 | R-02 | Planned | L M W | I |
| R-06 | Repositories on servers (read-only, over SSH) | P3 | CORE-02 | Planned | All | I (sshd) |

## Module S: Credential vault

| ID | Feature | Pri | Depends on | Status | Platforms | Tests |
| --- | --- | --- | --- | --- | --- | --- |
| S-01 | Passwords and private keys in the OS credential store | — | — | Implemented | All | U |
| S-02 | Credential references from connections | — | — | Implemented | All | U |
| S-03 | Encrypted export and import | — | — | Implemented | All | U |
| S-04 | App lock | — | — | Implemented | All | U, W |
| S-05 | No secrets in logs (redaction) | — | — | Implemented | All | U |
| S-06 | Database credentials | P1 | I-01 | Planned | All | U |
| S-07 | API tokens and other secrets (generic secret type) | P1 | — | Planned | All | U |
| S-08 | Certificates (X.509 client certificates, CA bundles) | P2 | — | Planned | All | U |
| S-09 | Rotation support: last-changed date, rotation reminder, replace flow | P2 | — | Planned | All | U |
| S-10 | Access control: confirm with the app lock before revealing or copying a secret | P2 | S-04 | Planned | All | W |
| S-11 | Clipboard cleared after copying a secret | P2 | — | Planned | All | U |
| S-12 | Cloud profiles | — | — | Removed | — | — |

## Module T: Alerts

| ID | Feature | Pri | Depends on | Status | Platforms | Tests |
| --- | --- | --- | --- | --- | --- | --- |
| T-01 | Rules for CPU, memory, disk, network, availability, failed services, container health, failed jobs | P3 | B, CORE-04 | Planned | All | U |
| T-02 | Severity, cooldown, flood protection, history, acknowledgement | P3 | T-01, CORE-05 | Planned | All | U, W |
| T-03 | Desktop and in-app notifications | P3 | T-01 | Planned | All | U, M |
| T-04 | Email through the user's SMTP server | P3 | T-01, S-07 | Planned | All | I (local SMTP stub) |
| T-05 | Webhook to a self-hosted service | P3 | T-01 | Planned | All | I (local server) |
| T-06 | Telegram | — | — | Removed: hosted third-party service | — | — |

## Module U: Inventory

| ID | Feature | Pri | Depends on | Status | Platforms | Tests |
| --- | --- | --- | --- | --- | --- | --- |
| U-01 | Facts per server: host name, addresses, OS, hardware, packages, services, Docker, databases, interfaces | P3 | CORE-02, CORE-05 | Planned | All | U (parsers), I |
| U-02 | Tags, groups, metadata (from connections) | — | — | Implemented (connections) | All | U |
| U-03 | Collection on demand, stored locally with the collection date | P3 | U-01 | Planned | All | U |
| U-04 | Reports (Markdown, CSV, JSON) | P3 | U-01 | Planned | All | U |

## Module V: Topology

| ID | Feature | Pri | Depends on | Status | Platforms | Tests |
| --- | --- | --- | --- | --- | --- | --- |
| V-01 | Graph of servers, jump-host chains, tunnels, database connections, Docker hosts, clusters | P3 | — | Planned | All | U, W |
| V-02 | Relationships marked verified (from configuration or observation) or manual | P3 | V-01 | Planned | All | U |
| V-03 | Logical groups | P3 | V-01 | Planned | All | W |
| V-04 | Cloud resources | — | — | Removed | — | — |

## Module W: Activity history

| ID | Feature | Pri | Depends on | Status | Platforms | Tests |
| --- | --- | --- | --- | --- | --- | --- |
| W-01 | Recording: connections, authentication failures, transfers, commands, service, container and database operations, automation, credential and configuration changes | P0 | CORE-05 | Partially implemented (connections, disconnections and drops, authentication failures, host key decisions, transfers, forwards, jobs and the commands they run, credential and key changes, connection changes, export, import, database backup; service, container, database and automation operations are recorded as those modules land; commands typed in a terminal are deliberately not recorded) | All | U, I (sshd) |
| W-02 | Search, filters, time ranges, details, export | P0 | W-01 | Implemented (Activity page; CSV and JSON export guarded against spreadsheet formulas) | All | U, W |
| W-03 | Redaction of secrets before recording | P0 | W-01 | Implemented (known formats plus the literal secrets of the operation; length caps) | All | U, I |
| W-04 | Retention | P0 | CORE-06 | Implemented (90 days by default; recording can be turned off) | All | U |

## Experience

| ID | Feature | Pri | Depends on | Status | Platforms | Tests |
| --- | --- | --- | --- | --- | --- | --- |
| UX-01 | Grouped sidebar (see CORE-14) | P0 | — | Implemented | All | W |
| UX-02 | Overview dashboard: connections, active sessions, unreachable servers, monitored servers, resource summaries, containers, transfers, jobs, activity, alerts | P1 | B, CORE-04, W | Partially implemented (connections, sessions, transfers, forwards) | All | W |
| UX-03 | Customisable dashboard widgets | P2 | UX-02 | Planned | All | W |
| UX-04 | Command palette reaching every page and action | — | — | Implemented; extended with each page | All | W |
| UX-05 | Keyboard shortcuts | — | — | Implemented | L M W | W |
| UX-06 | Dark and light themes | — | — | Implemented | All | W |
| UX-07 | Data tables, empty states, loading skeletons, context menus | P0 | CORE-13 | Implemented (sortable, keyboard-driven table that builds only visible rows; skeletons on first load) | All | W |
| UX-08 | Accessibility: labels, focus order, contrast | P1 | — | Partially implemented | All | W, M |
| UX-09 | Terminal: sessions, splits, search, scrollback, shortcuts, context menu, copy and paste | — | — | Implemented | All | W |
| UX-10 | Terminal command history (per connection) | P2 | — | Planned | All | U |

## Reliability and security

| ID | Feature | Pri | Depends on | Status | Platforms | Tests |
| --- | --- | --- | --- | --- | --- | --- |
| REL-01 | Many saved servers without connecting them; virtualised lists | — | — | Implemented | All | W |
| REL-02 | Timeouts, exponential backoff, retry only for retryable errors | P0 | CORE-01 | Implemented for SSH (connect timeouts, terminal reconnect policy, job retries of retryable failures) and checks (10 s) | All | U |
| REL-03 | Crash recovery: interrupted jobs reported; database integrity check and recovery | P0 | CORE-04 | Implemented (database integrity check and recovery; jobs left running are marked interrupted at the next start and say whether the server-side outcome is known; waiting jobs are not started without the user) | All | U, W |
| REL-04 | Graceful shutdown: sessions closed, jobs marked | P0 | CORE-04 | Implemented (on an exit request: running jobs stopped and marked interrupted, connections closed, at most a few seconds, exit never refused; a hard kill is handled by REL-03) | Desktop (exit request); All (recovery) | U, W |
| SEC-01 | Host-key verification always on | — | — | Implemented | All | I |
| SEC-02 | TLS certificate verification always on (HTTP, databases, Kubernetes); pinning instead of bypass | P0 | A-22 | Implemented for HTTP(S) endpoints (verification cannot be turned off; pins are per endpoint, shown with their fingerprint before they are saved, recorded in the activity history). Databases and Kubernetes follow with their modules | All | U, I |
| SEC-03 | Secure temporary files (private directory, removed after use) | P1 | — | Planned | All | U |
| SEC-04 | Protection against command injection and path traversal | P0 | CORE-08, CORE-11 | Implemented (quoting, validators, path guard) | All | U |
| SEC-05 | Typed parsing of imported files (no code execution, size limits) | — | — | Implemented for exports and ssh_config | All | U |
| SEC-06 | Dependency review process (licences, maintenance, advisories) in SECURITY.md | P0 | — | Planned | — | — |
