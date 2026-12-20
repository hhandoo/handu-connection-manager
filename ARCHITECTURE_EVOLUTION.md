# Architecture evolution

How the SSH manager described in [ARCHITECTURE.md](ARCHITECTURE.md) grows into
the workstation described in [PRODUCT_VISION.md](PRODUCT_VISION.md). The
current architecture is the baseline: layers, Riverpod injection, the SSH
stack and the testing approach stay. This document records what is added and
why. [TECHNICAL_GAPS.md](TECHNICAL_GAPS.md) has the assessment it is based on.

## Target shape

```
Handu Connection Manager (one local process, no server-side component)
│
├── Presentation        shared/ shell, design-system widgets; features/*/ui
├── Domain              domain/ entities, interfaces, protocols, parsers (pure Dart)
├── Local services      features/*
│   ├── SQLite / Drift          data/ (schema v2+, migrations, repositories)
│   ├── OS credential vault     data/secure, features/credentials
│   ├── Job engine              features/jobs
│   ├── Activity history        features/activity_history
│   ├── Remote execution        features/remote
│   ├── Monitoring history      features/server_monitoring
│   ├── Automation              features/automation
│   ├── Local AI connector      features/ai_assistant   (optional, localhost/private only)
│   └── Local MCP host          features/mcp + bin/handu_mcp.dart (optional, stdio bridge)
└── Infrastructure adapters
    ├── SSH / SFTP              features/ssh, features/sftp (dartssh2)
    ├── Telnet, HTTP, VNC, RDP, serial, Mosh   features/protocols
    ├── Docker, Kubernetes      features/docker, features/kubernetes
    ├── Databases               features/databases
    └── Network tools           features/network_tools
```

Folder names follow the existing convention (`features/<module>/` with logic
at the top and widgets in `ui/`). New module folders use the names from the
product brief: `server_monitoring`, `process_manager`, `service_manager`,
`log_explorer`, `storage_manager`, `activity_history`, and so on. The
existing folders (`ssh`, `sftp`, `terminal`, …) keep their names.

## Rules that do not change

- Dependencies point inwards. `domain` imports no Flutter widgets, SQLite or
  sockets. Parsers for command output (`ps`, `systemctl`, `/proc`, `lsblk`,
  Docker JSON) live in `domain/services` so they are unit tested without a
  server.
- Widgets never talk to a protocol library. They call module services, which
  are injected with Riverpod and replaced in tests.
- No secret in a Drift table. Secrets go to the OS credential store; tables
  keep references. The table-dump test is extended to every new table.
- Every module ships with tests: parsers and policies as unit tests, services
  against a real local server where one can be started (OpenSSH, PostgreSQL,
  Redis), pages through the existing every-page widget tests on desktop and
  phone sizes.

## Local-only enforcement

| Mechanism | What it guarantees |
| --- | --- |
| [docs/NETWORK_OPERATIONS.md](docs/NETWORK_OPERATIONS.md) | Lists every place in `lib/` that opens a connection, resolves a name, binds a port, starts a process or opens a URL, with its trigger and destination |
| `test/unit/network_inventory_test.dart` | Scans `lib/` and fails when a call site is added, moved or removed without updating that list |
| `test/widget/offline_startup_test.dart` | Starts the app with every socket, HTTP client and lookup trapped, visits every page, and fails on any attempt |
| `core/security/network_policy.dart` | AI endpoints must resolve to loopback, private, link-local or CGNAT addresses; checked before every request, after name resolution |
| No telemetry or remote configuration; the update check is the one request the app makes on its own, and the user can turn it off | Nothing in `lib/` contacts a fixed host except GitHub for updates (`features/updates`); verified by the inventory |

Build-time downloads (pub packages, the `sqlite3` build hook's prebuilt
library, Gradle) happen on the developer's or CI's machine only.

## Remote execution layer (`features/remote`)

Every administration feature runs commands; they share one layer instead of
each calling `SSHClient.run`.

```dart
abstract interface class CommandRunner {
  String get label;
  Future<CommandResult> run(String command,
      {Duration timeout, CancellationToken? cancel, Elevation elevation, String? input, int maxOutputBytes});
  Future<RunningCommand> stream(String command, {Elevation elevation});   // journalctl -f, docker logs -f
}
```

Built in Phase 1 (step 1.4):

- `SshCommandRunner` (`ssh_command_runner.dart`) opens one exec channel per
  command on a shared `SshConnection`, so commands can run in parallel on
  one connection. Every command runs through `sh -c`, whatever the login
  shell. stdout and stderr are collected separately up to a size cap, and the
  result carries the exit status or signal. A non-zero exit is not an
  exception; `CommandResult.orThrow` turns it into one.
- **Stopping** (timeout or `CancellationToken`): the wrapper's shell first
  reports its process id on stderr in a marker line, which `MarkerFilter`
  removes from the output. A stop sends TERM through the channel, which
  OpenSSH honours only for logins with privilege separation (not root, and
  Dropbear never). So the runner also sends TERM, then KILL two seconds
  later, to the command's process group from a second channel, through sudo
  when the command was elevated, and closes the channel. sshd starts every
  command in a session of its own, so the group holds only that command's
  processes.
- **Streaming** (`stream`) uses a PTY, so closing the channel hangs the
  command up (SIGHUP to its process group; sudo passes it on). Lines are
  stdout and stderr together.
- **Elevation**: `Elevation.sudo` first tries `sudo -n`. Only when sudo says a
  password is required is one asked for (through `SshInteraction`, the same
  dialog as login passwords). sudo is then started with `-S` and a unique
  random prompt; the password is written to its input only after that prompt
  appears on stderr, and a second prompt means a wrong password: the attempt
  is abandoned and the user asked again, three times at most. The password is
  never on a command line, never logged, removed from stderr, and kept in the
  memory-only session store for the life of the connection (`RemoteAccess`).
- `RemoteAccess` (`remote_access.dart`, `remoteAccessProvider`) gives a
  feature a lease on a saved server: it reuses a live connection, retains it
  while the feature needs it and releases it after, so many saved servers
  never mean many open connections.
- `LocalProcessRunner` runs local programs (`ping`, `git`,
  `ansible-playbook`) with an argument list, never through a shell, with the
  same timeout, cancellation and output cap.
- **Injection**: values from the user or a server reach a shell only through
  `core/security/shell.dart` (`shellQuote`, `powerShellQuote`) after
  validation (`Validators.pid`, `.unitName`, `.dockerName`, …).
- Tests: `test/integration/remote_exec_test.dart` against a disposable
  OpenSSH server with a stand-in `sudo` (no password, password, wrong
  password, denied, missing), and `test/unit/marker_filter_test.dart`.

## Protocol adapters (`domain/protocols`, `features/protocols`)

Built in step 1.8; [docs/PROTOCOL_ARCHITECTURE.md](docs/PROTOCOL_ARCHITECTURE.md)
describes it in full.

```
ProtocolRegistry          ssh, https, http
  └── ProtocolDescriptor  id (stored), label, default port, encrypted?,
                          security note, where it is saved, features
                          (terminal, files, tunnel, check, open externally)
ReconnectPolicy           backoff with jitter, retryable failures only
CheckResult               outcome, summary, latency, status, certificate
SshCheck / HttpCheck      on-demand checks (features/protocols)
```

- **SSH and SFTP use the existing stack** (`SshTargetResolver`,
  `ConnectionManager`, `SshConnection.sftp`). The registry describes SSH; the
  SSH code was not rewritten. "Check reachability" reads the server's
  greeting without logging in.
- **HTTP and HTTPS** are checked with `dart:io`: one direct `GET`, redirects
  reported, body not read. Certificates are verified; a self-signed one is
  trusted by pinning the SHA-256 of the server's own certificate, compared
  before the request is sent.
- **Saved non-SSH endpoints** live in the `endpoints` table (protocol, host,
  port, protocol options as JSON without secrets). The `connections` table,
  which is SSH-shaped, is unchanged, so existing data and exports stay
  valid.
- `ReconnectPolicy`: 2 s doubling to 1 minute with ±20 % jitter; reconnects
  only after failures that `AppException.isRetryable` accepts (network,
  timeout, disconnected), never after authentication or host-key failures.
  Terminal sessions use it.
- Errors are normalised into `AppException` with a `FailureKind`
  (`certificate` was added for refused certificates).

Still planned:

- `LinkState` (idle → connecting → connected ⇄ degraded → reconnecting →
  disconnected | failed) with a small state machine that rejects impossible
  transitions. It is added with the first adapter that keeps a session open
  (Telnet or VNC); the checks above have no session to track.
- **Terminal backends**: Telnet, serial and local shells need a terminal
  without an SSH channel. `TerminalSession` gets a backend seam when the first
  of them lands; the SSH path keeps its current behaviour and tests.
- Reaching an endpoint through an SSH connection (`via_connection_id`).

Per protocol:

| Protocol | Implementation | Notes |
| --- | --- | --- |
| SSH, SFTP | dartssh2 (existing) | |
| Telnet | Pure Dart client (RFC 854 negotiation: ECHO, SGA, NAWS, TTYPE) | Always shown with an "unencrypted" warning |
| HTTP/HTTPS | `dart:io` HttpClient | Certificate verification on; a self-signed internal service is trusted by pinning its SHA-256 fingerprint, never by turning verification off |
| VNC | Pure Dart RFB 3.8 client (None and VNC authentication, Raw and CopyRect) | Unencrypted unless tunnelled; the editor offers an SSH tunnel |
| RDP | The system client (`mstsc`, `xfreerdp`/`wlfreerdp`, Microsoft Remote Desktop) launched with a generated `.rdp` file or arguments | A pure Dart RDP stack is not realistic; this is stated in the app |
| Serial | Linux/macOS: the device file configured with `stty`; Windows and Android unsupported for now | |
| Mosh | Needs `mosh-client` and a local terminal | Depends on local terminals |

## Background jobs (`features/jobs`, removed)

Built in step 1.7 and removed after 0.3.0, with the Jobs page and "Run in the
background" for snippets. The `jobs` and `job_logs` tables and
`JobRepository` stay so that no saved data is dropped; retention still prunes
them. The rest of this section describes the design as it was.

- `JobEngine` keeps each job in the `jobs` table (states queued, running,
  completed, failed, cancelled, interrupted) and its log in `job_logs`. At
  most three jobs run at once; the rest wait in order.
- A `JobHandler` does one kind of work and gets a `JobContext`: a
  cancellation token to pass on to command runners, `log`/`output` for the
  log and `progress`. The only handler so far is `RunCommandJob`
  (`command.run`): one command on one saved server through the remote
  execution layer, with an optional sudo and a time limit, output kept in the
  log (stdout up to 1 MiB).
- Retry happens only for retryable errors (network, timeout, dropped
  connection) of a job marked idempotent, with exponential backoff up to a
  minute. `command.run` jobs are never marked idempotent: a command is not
  known to be safe to run twice.
- A time limit or a cancel stops the work: the runner kills the command's
  process group on the server (see the remote execution layer).
- Log lines are redacted, cut at 4,000 characters, capped at 20,000 per job
  and written in batches every 250 ms. The Jobs page shows the newest 2,000
  lines; Copy and Save take the whole log.
- Each finished job writes an activity event (`job_completed`, `job_failed`,
  …) that links back to it.

Recovery depends on where the work runs, because a closed app cannot keep a
remote operation going:

| Execution mode | Example | After the app closes or crashes | After the network drops |
| --- | --- | --- | --- |
| `local` | Local checksum, report export | Marked interrupted | Not affected |
| `sshSession` | A command over an exec channel (`command.run`) | Marked interrupted, with a message that the outcome on the server is not known | Fails; retried only when the job is marked idempotent |
| `external` | A program run by the app, such as `ansible-playbook` | Marked interrupted (the program stops with the app) | Depends on the tool |

A job that was running when the app last stopped is marked interrupted by
`recover()` before anything else runs. A job that was still queued is left
queued and **not started**: the Jobs page shows it as waiting for the user,
who starts or cancels it. This keeps the rule that the app does nothing on
servers at start-up on its own. Running an interrupted or destructive command
again asks for confirmation first.

When the app is asked to exit (closing the desktop window, Quit), an
`AppLifecycleListener` stops running jobs, which are recorded as
interrupted, and closes connections, for at most a few seconds; the exit is
never refused. A hard kill skips this and is handled by `recover()` at the
next start.

Not built: a `remoteDelegated` mode, where a long script is started with
`nohup` on the server and reattached after a restart, was designed but is not
implemented; it needs a job folder on the server and is planned with the
automation module (L-07). Jobs run only while the app is open; there is no
scheduler yet (L-08).

## Execution policy (`domain/services/execution_gate.dart`)

Built in step 1.11.

Each saved connection has an `ExecutionPolicy`: what the app may run there
without a terminal. What the user types or pastes into a terminal is theirs
and is not covered.

| Policy | Read-only command | Command that may change the system | Destructive command |
| --- | --- | --- | --- |
| Ask before changes (default) | Runs | Runs after "Approve and run" | Runs after "Approve and run" and the destructive-command confirmation |
| Read-only | Runs | Refused | Refused |
| Off | Refused | Refused | Refused |

- "Read-only" comes from `CommandPolicy.assess` (step 1.1), which calls a
  command read-only only when every part of it is known to be. A mistake
  therefore asks or refuses more often, never less.
- `ExecutionGate.decide` is the one place the table above is applied. It is
  asked twice: when the user starts the work (the run dialog and "Run
  again"), where the user sees what the command can do and approves it, and
  again in `RunCommandJob` just before the command is sent, with the policy
  as saved at that moment. The second check cannot ask anyone: it honours
  only an approval given at the first, stored as `approved` in the job's
  parameters.
- An approval covers one run. "Run again" removes the earlier one and asks
  again; a job waiting at start-up is not started on its own (step 1.7).
- Nothing that runs on its own may approve. When schedules (L-08), the local
  assistant (M-08) and MCP clients (N-05) are built, an approval for them
  comes only from a person in the app, and they run nothing on a server set
  to Off. The job log records the policy and whether the command was
  approved.
- A missing policy (rows from before v2, exports from 0.1.0) reads as "Ask
  before changes"; a name the app does not know reads as Off. An import never
  loosens a server's policy: if the local one is stricter, it is kept and the
  import says so.
- `RemoteAccess` does not judge commands; each feature that runs one through
  it asks the gate first. Today these are background commands
  (`RunCommandJob`) and the monitoring collector (`ShellMetricsCollector`,
  below), which runs only read-only scripts and so runs unless the server is
  set to Off.

## Server monitoring (`features/server_monitoring`)

Step 2.1 built the data and step 2.2 the Server Monitor page that shows it.

| Part | Where | Does |
| --- | --- | --- |
| `LinuxProbe` | `domain/services/linux_probe.dart` | The read-only scripts and the parsers for what they print. No I/O |
| `ServerReadings` | `domain/services/server_readings.dart` | Usage and rates between two snapshots. No I/O |
| `MetricsCollector` | `features/server_monitoring/metrics_collector.dart` | `facts()` once per server, `snapshot(sections)` per poll |
| `ShellMetricsCollector` | same file | Runs the scripts through a `CommandRunner` (SSH today) |
| `ServerMonitor` | `features/server_monitoring/server_monitor.dart` | Polls one server: connects, reads its facts, polls, reconnects, saves a sample a minute. Its state (`MonitorState`) is a stream; no Flutter |
| `MonitorSource`, `SshMonitorSource` | same file | Opens a collector for a saved server: a lease from `RemoteAccess`, released when the monitor stops |
| `serverMonitorProvider` | `features/server_monitoring/monitor_providers.dart` | One `ServerMonitor` per server shown, created when a widget watches it and disposed when none does; applies the interval setting and whether the app is hidden |
| `MonitorExport` | `features/server_monitoring/monitor_export.dart` | CSV, JSON and Markdown from live readings or saved samples. No I/O |
| Pages | `features/server_monitoring/ui/` | Overview of watched servers, a server's page, comparison, export and watch dialogs |

- **One round trip per poll.** One script prints every part asked for
  (`ProbeSection`: CPU, memory, load, network, filesystems, temperatures,
  processes), each after a marker line that carries a random value chosen
  for that poll. Text on the server, a process name for one, cannot pose as
  a part because it cannot know the value. The process list is the
  expensive part and is asked for only when it is shown.
- **Read-only, and the server's policy is asked first.** The scripts use only
  commands that `CommandPolicy` knows to be read-only (a test checks it), and
  the collector asks `ExecutionGate` before every run with the policy as
  saved then: a server set to Off is not polled. They read process names,
  not command lines or environments, which can hold passwords; from
  /etc/passwd, only user names and ids.
- **Bounded.** Facts: 20 s and 512 KB. A snapshot: 15 s, and 1 MB, or 8 MB
  with the process list. `df` runs under `timeout 5`, so a hung network
  mount costs the disk table for that poll, not the poll.
- **Rates use the server's clock.** The time between two snapshots is the
  difference in the server's uptime, not in when the answers arrived, so a
  slow network does not lower the rates. Uptime going back means a restart:
  that poll has no rates. A counter that went back is skipped.
- **CPU** is the busy share of all processors, also per processor; steal
  counts as busy, I/O wait as idle, and both are given on their own. A
  process's share is of one processor, as in `top`. A process id reused by a
  new process (another start time) is not compared with the old one.
- **Network totals count each packet once.** Where the server lists the
  interfaces backed by a device (`/sys/class/net/*/device`), only those
  count; otherwise loopback, bridges, container, tunnel, VPN and bond
  interfaces are left out. Every interface keeps its own rates.
- **Names that other people on the server choose** cannot pass for other
  entries. Any program can rename itself, line breaks included, and FUSE
  lets users name mount points and devices: a process line is complete only
  with more numbers than a name can hold, and df rows are checked against
  /proc/mounts, which writes every name on one line. All text the probe
  returns goes through `printable` (`core/utilities/format.dart`): no control
  characters and no characters that reorder text.
- **Linux only for now.** `ensureSupported` names the system a server runs
  (`uname -s`) and says it is not supported, rather than showing empty or
  wrong numbers. A small agent on the server could implement
  `MetricsCollector` later without changes above it.

Polling (`ServerMonitor`, step 2.2):

- **Only while someone looks.** A monitor exists while the overview shows
  the server's card or the server's own page is open (Riverpod
  `autoDispose`); leaving the page disposes it, which saves the minute in
  progress and releases the connection. While the app is hidden or
  minimised (`AppLifecycleListener`) or the user pauses, nothing is polled;
  the connection is kept so that resuming is quick. Nothing polls at
  startup: the overview is a page the user opens.
- **One poll at a time.** The next poll starts an interval after the last
  one started, and at least half a second after it ended, so a slow server
  is polled less often instead of being queued up. Intervals are 2 to 60
  seconds (setting, default 5); at most 8 servers are watched.
- **Failures.** A network failure, time-out or dropped connection drops the
  link and retries after 5 s, doubling to a minute (`ReconnectPolicy`). A
  refused login, a refused host key, a server set to Off, a deleted server
  and a system that is not Linux stop the monitor until the user presses
  Retry, so a server is never asked again and again for a password or a
  host key decision. The host key is checked as for terminals.
- **History.** Readings of one minute are averaged into one `MetricSample`
  (CPU, steal and I/O wait, received and sent; the rest from the last
  reading, with filesystems, hottest sensor and uptime in `extra`) and saved
  in `metric_samples` when the next minute starts or the monitor pauses or
  stops. `RetentionService` deletes samples older than the setting (7 days by
  default). Charts of a past range and the comparison read these samples and
  never connect.
- **Export** writes a file where the user chooses, with the server's saved
  name, figures and (in JSON) mount points only: no host names, addresses,
  user names or process lists.

## Activity history (`features/activity`)

Built in step 1.6.

- `ActivityRecorder.record` writes one `activity_events` row: category,
  action, outcome, summary, server, target, details, duration and an
  optional job link. Text is redacted (known formats plus the literal secrets
  of the operation, such as the password just saved) and shortened. It never
  throws: a failure is logged and the event dropped; an event about a server
  that was deleted meanwhile is kept without the link.
- Services take an optional recorder: `SshConnector` (connects, failed
  connections, failed logins), `ConnectionManager` (disconnections and
  dropped connections), `HostKeyVerifier` (every decision except a match
  with a trusted key), `TransferQueue`, `ForwardingService`,
  `CredentialVault` (credentials and keys added, changed, removed; never
  their values), `BackupService` (export, import) and the job engine. The
  connection editor, quick connect, delete and database backup record
  configuration changes.
- Interactive terminal input is never recorded: it can contain passwords
  typed at prompts.
- The Activity page searches and filters by text, time range, category,
  outcome and server, shows details, links to the job, and exports CSV
  (cells that a spreadsheet would run as formulas are escaped) or JSON to a
  file the user picks.
- Recording can be turned off, and `RetentionService` prunes events, finished
  jobs and samples on a schedule (Settings → Backup & data → History).

## Local error log (`core/logging`)

Built in step 1.10.

- `AppLogging` redacts every record (message, error, context, the first 40
  stack frames) and cuts long text, then keeps it in a 2,000-record memory
  buffer and hands it to the attached `LogFile`, if any.
- `LogFile` appends one JSON object per line to
  `logs/handu-connection-manager.log` in the data folder. Before a write
  would take the file past 1 MB it is renamed to `.1` (and `.1` to `.2`), so
  at most three files exist. Writes go through one queue, run in the zone
  the file was made in, and never throw: the first failure closes the file
  and is logged in memory and shown in Diagnostics.
- At startup the file is attached once the settings are read, with the
  records logged before then, so a database that fails to open is still in
  the file. If the settings cannot be read, the file is kept, since that is
  the default. The "Keep a log file" switch attaches or detaches it at once.
- Reading back takes only the newest part of the files (256 KB for the
  screen, 512 KB for a report); damaged lines, such as one cut by a crash,
  are counted and left out. Records from before this session are shown as
  "Earlier sessions" and are redacted again when shown or exported, in case
  the rules improved since they were written.
- Nothing here uses the network. A report reaches the clipboard or a file
  only when the user asks.

## Data and migrations

- One schema version per release at most. Version 2 adds `activity_events`,
  `jobs`, `job_logs`, `metric_samples` and `endpoints`, and the column
  `connections.execution_policy`. A version that has been merged is never
  edited; a change gets a new version.
- Migrations only add tables, columns and indexes; v1 tables and rows are not
  rewritten. Each step runs inside the transaction Drift opens for the
  upgrade. `test/data/database_test.dart` upgrades every earlier schema with
  Drift's migration verifier and checks that every row of a filled v1
  database is still readable.
- **Rollback**: before upgrading, `DatabaseOpener` saves a copy of the old
  database next to it with `VACUUM INTO` (`…sqlite.pre-v2-<time>` before the
  upgrade to v2) and keeps
  the three newest. SQLite schema changes are forward-only; going back means
  restoring that copy, which Settings → Backup & data can do and points to
  after an upgrade.
- Retention keeps local history bounded: activity events 90 days, finished
  jobs and their logs 30 days, raw metric samples 7 days by default, pruned
  30 seconds after start-up and daily with indexed deletes.
- Tables of later modules (scripts, schedules, alert rules and events,
  inventory facts, database connections, transfer history) come in later
  versions. See [docs/DATABASE_SCHEMA.md](docs/DATABASE_SCHEMA.md).

## Platform capability registry (`core/platform/capabilities.dart`)

One table answers "does this work here, and if not, why": SSH agent, local
terminal, serial ports, RDP client, VNC, Mosh, desktop notifications, the MCP
bridge, Ansible, Git, ping and traceroute binaries, background sessions.
Static facts per platform are combined with a runtime probe for external
tools. Pages use it to hide or disable what cannot work; Settings → Platform
shows the whole table.

## Local AI (`features/ai_assistant`)

- Engines: Ollama (`/api/chat`) and OpenAI-compatible servers on the user's
  machine or network (llama.cpp server, LM Studio, vLLM, LocalAI). The
  default endpoint is `http://127.0.0.1:11434`. There is no code for hosted
  providers.
- The endpoint policy rejects public addresses after DNS resolution.
- Diagnostics the model may use are read-only collectors from the
  administration modules (CPU, memory, disks, processes, services, logs,
  network). Their output is redacted before it is sent.
- Commands the model suggests are shown with a risk classification. Running
  one needs the user's approval, a per-server policy that allows it (off by
  default), and is written to the activity history with the actor "AI".
- If no engine is reachable, the module says so and nothing else is affected.

## Local MCP (`features/mcp`, `bin/handu_mcp.dart`)

- MCP clients (Claude Desktop, Claude Code, Cursor and others) start a small
  bundled program, `handu-mcp`, which speaks MCP over **stdio** and relays
  every message to the running app through a user-private local socket (a
  Unix socket in the app's data folder, mode 0600; loopback TCP on Windows).
- The bridge authenticates with a random token that the app writes to a
  user-only file when MCP is enabled; revoking rotates it and drops sessions.
- The app implements the MCP server (initialize, tools/list, tools/call) and
  exposes only tools the user enabled, on connections the user authorised.
  Modifying tools ask for approval in the app. Every call is recorded.
- MCP is off by default.

## Navigation

The sidebar is data-driven (built in step 1.9): `NavSection` in
`lib/app/router.dart` lists the sections and their pages in order, and a
test checks that every page is in exactly one section. A section folds from
its heading and the folded set is saved with the settings. A folded section
still shows the page that is open, and the number of live transfers,
forwards or terminals it hides. With icons only, every page stays visible.

Today's sections are Connections, Security, Tools, Infrastructure and
Operations; Endpoints sits under Connections, the Server monitor under
Infrastructure, Activity under Operations. As phase 2 and
later add pages, the sections become the planned groups (Overview,
Connections, Workspaces, Infrastructure, Automation, Assistant, Management),
so the sidebar stays short. Every page remains reachable from the command
palette. Phone navigation keeps its five tabs plus the full menu, which is
the same sidebar.

## Shared UI for data

Built in step 1.9 for the server modules of phase 2:

| Widget | File | Notes |
| --- | --- | --- |
| `TimeSeriesChart`, `ChartCard`, `ChartTable` | `lib/shared/viz/time_series_chart.dart` | One value axis; crosshair and tooltip with every series; arrow keys; gaps where samples are missing; dense series thinned per pixel column, keeping peaks; the card shows the same samples as a table |
| `Sparkline`, `StatTile` | `lib/shared/viz/` | A figure with an optional trend; the dashboard's tiles use it |
| `UsageBar` | `lib/shared/viz/usage_bar.dart` | Share of a limit; warning and danger colours come with an icon and a word |
| `ChartColors`, `NiceScale`, `TimeTicks` | `lib/shared/viz/` | Series colours in a fixed order, tied to what a series measures; round ticks, in units of 1024 for bytes |
| `DataTableView` | `lib/shared/widgets/data_table.dart` | Sorting, selection, keyboard, row menu; builds only the rows in view; scrolls sideways rather than squeezing columns |
| `SkeletonList`, `SkeletonBox` | `lib/shared/widgets/skeleton.dart` | First load only, after 200 ms; never animated |

The series palette was checked against this app's card colours (white and
`#111114`) for lightness, chroma, colour-blind and normal separation of
neighbouring series, and contrast. In light mode, series 2 to 5 have less
than 3:1 contrast with the card, which is why every chart has its table
view. Status colours are kept for states and never used for an ordinary
series.

## Decisions and alternatives

| Decision | Alternatives considered | Reason |
| --- | --- | --- |
| Keep dartssh2 as the SSH engine | libssh/libssh2 through FFI; the system `ssh` binary in a PTY | dartssh2 is integrated with the vault, host-key policy and tests and works on all four platforms. Certificates may be possible through its custom identities and will be tested; FIDO keys may work through ssh-agent. A "system OpenSSH" connection mode becomes possible once local terminals exist |
| Docker through the `docker` CLI over SSH | Docker Engine API over TCP | The daemon is never exposed; authentication is SSH's |
| Kubernetes through its API with the user's kubeconfig | `kubectl` over SSH | Works with any cluster the user can reach; kubeconfig stays where the user keeps it |
| Charts drawn with `CustomPainter` | Chart packages | Few needs (lines, sparklines, bars); no dependency |
| `postgres`, `mysql1`, `yaml`, `dart_mcp` packages | `mysql_client` (unmaintained since 2022) | Maintained, pure Dart, no native code |
| Redis through a small RESP client in the app | `redis` package | A few hundred lines, tested against a real server |
| SQL Server not supported | `mssql_connection` (native ODBC) | No maintained pure-Dart driver |
| RDP through the system client | FreeRDP through FFI | Native builds on four platforms for one feature; revisit later |
| No cloud provider modules | AWS/Azure/GCP SDKs or CLIs | Excluded by the local-only requirement |
