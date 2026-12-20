# Implementation roadmap

The order in which [FEATURE_MATRIX.md](FEATURE_MATRIX.md) is built. Phases
follow dependencies: later modules use the execution layer, activity
history and UI components built first. A phase being "done" means its rows in
the matrix are Implemented with tests, or explicitly Blocked or Unsupported.

Every step ends with the same checks:

1. `dart format --set-exit-if-changed lib test tool integration_test` (CI's check)
2. `flutter analyze` with no issues
3. The unit, widget and integration tests of the step, then the whole suite
4. A Linux release build; Android, Windows and macOS are built by CI
5. A security review of the step (secrets, injection, network, destructive actions)
6. FEATURE_MATRIX.md, DEVELOPMENT_STATUS.md and this file updated

Nothing is committed or pushed without the maintainer's approval.

## Phase 0: audit and plan

| Step | Output | Status |
| --- | --- | --- |
| 0.1 | Audit of the code, tests and builds | Done ([TECHNICAL_GAPS.md](TECHNICAL_GAPS.md)) |
| 0.2 | Vision, feature matrix, architecture, roadmap | Done |
| 0.3 | Test environment: OpenSSH server, tools for integration tests | Done (one test fix: the prompt check accepts `#` for root) |

## Phase 1: foundations

| Step | Output | Matrix rows | Status |
| --- | --- | --- | --- |
| 1.1 | Security primitives: shell quoting, validators, command risk classification, path guard | CORE-08, CORE-09, CORE-11, SEC-04 | Done |
| 1.2 | Local-only enforcement: docs/NETWORK_OPERATIONS.md, network inventory test, offline startup test, local endpoint policy | LO-01, LO-05..LO-08, M-02 | Done |
| 1.3 | Platform capability registry and Settings → Platform support | CORE-07 | Done |
| 1.4 | Remote execution layer (SSH and local) | CORE-02, CORE-03 | Done |
| 1.5 | Schema v2: activity history, jobs, job logs, metric samples, endpoints; pre-upgrade copy; retention | CORE-05, CORE-06 | Done ([docs/DATABASE_SCHEMA.md](docs/DATABASE_SCHEMA.md)) |
| 1.6 | Activity history service and page; existing operations recorded | W-01..W-04 | Done (W-01 grows with each module) |
| 1.7 | Job engine and Jobs page; snippets run in the background on a chosen server | CORE-04, REL-03, REL-04 | Done; removed after 0.3.0 |
| 1.8 | Protocol architecture: registry, lifecycle, reconnect policy; SSH, SFTP and HTTP adapters; saved endpoints | CORE-01, A-07, A-20..A-23, SEC-02 | Done ([docs/PROTOCOL_ARCHITECTURE.md](docs/PROTOCOL_ARCHITECTURE.md); session lifecycle states wait for the first adapter that keeps a session) |
| 1.9 | Grouped sidebar; charts, usage bars, data table, skeletons | CORE-13, CORE-14, UX-07 | Done (palette checked for colour-blind separation and contrast against the app's own card colours) |
| 1.10 | Persistent local error log | CORE-12, LO-11 | Done |
| 1.11 | Per-server execution policy | CORE-10 | Done (a column added to schema v2, which is not released yet) |

## Phase 2: server administration (Linux over SSH)

| Step | Output | Matrix rows | Status |
| --- | --- | --- | --- |
| 2.1 | Collectors and parsers: one read-only script per poll reads /proc, /sys, df, uname and os-release | B-01..B-08, B-15, B-16 | Done |
| 2.2 | Server Monitor page: live view, history, several servers, comparison, export | B-01..B-12, B-14, B-16 | Done (alerts, B-13, come with the alert rules in step 6.1) |
| 2.3 | Process manager | C-01..C-05 | Next |
| 2.4 | Service manager | D-01..D-07 | Planned |
| 2.5 | Log explorer | E-01..E-08 | Planned |
| 2.6 | Storage | F-01..F-08 | Planned |
| 2.7 | File manager: history, checksums, resume, preview and editor, filters, comparison, synchronisation | J-06..J-14 | Planned |
| 2.8 | Overview dashboard with monitoring and resource summaries | UX-02 | Planned |

## Phase 3: DevOps

| Step | Output | Matrix rows |
| --- | --- | --- |
| 3.1 | Docker over SSH: containers, images, volumes, networks | G-01..G-09 |
| 3.2 | Docker Compose | G-10, G-11 |
| 3.3 | Network toolkit; tunnel groups, health, history | K-01..K-12, K-14..K-16 |
| 3.4 | Multi-server execution | L-01..L-04 |
| 3.5 | Script library and scheduler | L-05..L-08 |
| 3.6 | Databases: PostgreSQL, Redis, SQLite, MySQL/MariaDB; query editor, results, export | I-01..I-07, I-10..I-15, S-06 |
| 3.7 | Ansible | L-11 |

## Phase 4: extended connectivity

| Step | Output | Matrix rows |
| --- | --- | --- |
| 4.1 | Terminal backend seam (SSH unchanged) | — |
| 4.2 | Telnet | A-24 |
| 4.3 | Serial | A-27 |
| 4.4 | RDP through the system client | A-26 |
| 4.5 | VNC client | A-25 |
| 4.6 | Windows management over PowerShell/SSH | O-01, O-03..O-08 |
| 4.7 | Kubernetes | H-01..H-11 |
| 4.8 | Local terminals and Mosh | Q-01, Q-02, A-28 |

## Phase 5: local AI and MCP

| Step | Output | Matrix rows |
| --- | --- | --- |
| 5.1 | Local engine connector and settings | M-01, M-02, M-09 |
| 5.2 | Assistant page: chat, investigation, log analysis, safety | M-03..M-06, M-08 |
| 5.3 | MCP host in the app, stdio bridge, tools, approvals, audit | N-01..N-06 |
| 5.4 | AI documentation | M-07 |

## Phase 6: extended ecosystem

| Step | Output | Matrix rows |
| --- | --- | --- |
| 6.1 | Alerts and notification channels | T-01..T-05, B-13 |
| 6.2 | Inventory and reports | U-01..U-04 |
| 6.3 | Topology | V-01..V-03 |
| 6.4 | Credential vault enhancements | S-07..S-11 |
| 6.5 | Git | R-01..R-06 |
| 6.6 | Workflow builder | L-09, L-10 |
| 6.7 | Remaining items: three panes, scheduled sync, rsync, explain plans, transactions, formatting, comparison, MongoDB, dashboard widgets, command history | J-15..J-17, I-08, I-16..I-20, UX-03, UX-10 |

## Not planned

| Item | Reason |
| --- | --- |
| Cloud provider management (Module P) | Local-only requirement |
| Hosted AI providers | Local-only requirement |
| Telegram notifications | Hosted third-party service |
| SSH certificates, FIDO keys, agent forwarding, compression, X11 | Blocked by dartssh2; revisit if the engine gains them or a native engine is adopted |
| SQL Server | Blocked: no maintained pure-Dart driver |
