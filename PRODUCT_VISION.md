# Product vision

Handu Connection Manager is a local desktop workstation for people who run
their own infrastructure: physical servers, virtual machines, home labs,
Raspberry Pis, NAS devices, self-hosted Docker and Kubernetes, on-premises
databases and VPS instances reached over SSH.

It started as an SSH and SFTP manager. It grows into one place to connect to
those machines, look after them, and automate the routine work, without
handing any of it to a cloud service.

## Principles

1. **Local only.** No account, no Handu backend, no cloud database, no hosted
   AI, no telemetry, no remote configuration and no automatic updates (the app checks GitHub for a new version once a day, and installs it only when the user says so). All data
   stays on the user's computer. The app starts and works offline; it reaches
   the network only when the user connects to their own infrastructure or opens
   something they asked for. Every such operation is listed in
   [docs/NETWORK_OPERATIONS.md](docs/NETWORK_OPERATIONS.md), and a test fails
   when code adds an unlisted one.
2. **Security by design.** Secrets live only in the operating system's
   credential store. Host keys and TLS certificates are always verified.
   Nothing destructive happens without an explicit confirmation, and nothing an
   AI suggests runs without the user's approval.
3. **Honest status.** A feature that is not finished says so, in the app and in
   [FEATURE_MATRIX.md](FEATURE_MATRIX.md). A platform that cannot support a
   feature shows it as unsupported instead of failing silently.
4. **Cross-platform.** Linux, macOS, Windows and Android share one code base.
   Where a platform lacks something (an SSH agent on Android, a serial port on
   a phone), the platform capability registry decides what is shown.
5. **Modular.** Each area (monitoring, containers, databases, automation, …) is
   its own module with its own tests, on top of shared services: connections,
   remote execution, jobs, activity history and the credential vault.
6. **Fast with many servers.** Hundreds of saved servers must not slow the app.
   Nothing connects until it is needed; lists are virtualised; polling is
   bounded and stops when nobody looks.
7. **Keep what works.** Existing SSH, SFTP, forwarding, snippets, backups and
   the Android app keep working, keep their data and keep their tests.

## Who it is for

- **Home-lab and small-team administrators** with a handful to a few hundred
  machines, who want a capable client instead of a hosted platform.
- **Developers and DevOps engineers** who move between terminals, files,
  containers and databases on servers they control.
- **People in restricted networks** (air-gapped labs, regulated environments)
  where a tool must not phone home.

## Product areas

| Area | What it offers |
| --- | --- |
| Connections | SSH and SFTP today; Telnet, HTTP endpoints, VNC, RDP (through the system client), serial lines and Mosh through one protocol architecture |
| Terminals | Tabs, splits, search, profiles; remote shells today, local shells later |
| Files | Two-pane SFTP with a transfer queue; checksums, resume and synchronisation |
| Server administration | Monitoring with history, processes, systemd services, logs, storage |
| Containers | Docker and Docker Compose over SSH; Kubernetes through the user's kubeconfig |
| Databases | PostgreSQL, MySQL/MariaDB, SQLite and Redis, optionally through SSH tunnels |
| Network tools | Ping, traceroute, DNS, TCP and HTTP checks, TLS certificates, tunnels |
| Automation | Commands on many servers, a script library, schedules, workflows, Ansible |
| Local AI (optional) | Troubleshooting help from a model running on the user's own machine or network (Ollama or a local OpenAI-compatible server) |
| Local MCP (optional) | Lets the user's own AI tools use approved, audited actions through a local stdio bridge |
| Management | Credentials, keys, known hosts, alerts, inventory, topology, activity history |

## Out of scope

- **Cloud provider management** (AWS, Azure, Google Cloud consoles and APIs).
  Machines in those clouds are still reachable like any other server, over SSH.
- **Hosted AI services.** The AI module talks only to engines on the user's
  computer or private network.
- **Accounts, sync and SaaS features.** Moving data between computers is done
  with the encrypted export file.
- **Hosted notification services** such as Telegram. Alerts use desktop
  notifications, and optionally the user's own mail server or a webhook on
  their own network.

## Experience

A calm, dense, keyboard-first professional tool in the existing dark-first
design: one accent colour, small radii, monospace where data is technical. The
sidebar groups areas so it stays short; pages share the same header, tables,
charts, empty states and confirmation dialogs. The command palette reaches
every page and action.
