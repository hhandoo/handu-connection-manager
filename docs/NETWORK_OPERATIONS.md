# Network operations

handuLINK is a local application. It has no backend, no
account, no telemetry, no crash reporting, no remote configuration and no
automatic download. It reaches the network only to connect to infrastructure
the user configured, when the user asks for something that needs the network,
and for the daily update check, which the user can turn off.

This page lists every place in `lib/` that opens or accepts a network
connection, resolves a name, opens a URL or starts another program. The test
`test/unit/network_inventory_test.dart` scans the code and fails when a call
is added, removed or moved without updating the inventory below, so this page
stays complete.

## Rules

1. **No automatic traffic, except the update check.** Starting the app opens no connection. The only request the app makes on its own is the update check below, at least a minute after start, at most once a day, and only while the user leaves it on. The test
   `test/widget/offline_startup_test.dart` starts the app with saved
   connections and visits every page while all sockets and HTTP clients are
   trapped; any attempt fails the test.
2. **User-initiated or user-configured only.** Every operation below is
   started by a user action, or by an option the user turned on (for example
   "restore the workspace at startup" or a port forward marked "start
   automatically").
3. **Destinations come from the user.** Hosts, ports, URLs and endpoints are
   those the user typed or saved. The app's only built-in destinations are
   the project links on the About page, which open in the system browser
   only when clicked, and GitHub for the update check.
4. **Verification stays on.** SSH host keys are always verified; TLS
   certificates are always verified (a self-signed certificate is trusted by
   pinning its fingerprint, never by turning verification off).
5. **Errors stay local.** Errors go to the redacted log in memory and, unless
   the user turns it off, to rotating files under `logs/` in the data folder
   (`core/logging/log_file.dart`, no network code). A diagnostic report
   leaves the computer only when the user copies or saves it.

Build-time downloads (Dart and Flutter packages, the prebuilt SQLite library
fetched by the `sqlite3` build hook, Gradle dependencies) happen on the
machine that builds the app, never at run time.

## Inventory

`Calls` is the number of call sites of that API in the file. The test
compares this table with the code.

| File | API | Calls | Started by | Reaches |
| --- | --- | --- | --- | --- |
| `lib/features/ssh/ssh_connector.dart` | `SSHSocket.connect` | 1 | Connecting to a server: terminal, SFTP, forwards, "Test connection" in the SSH and SFTP editors; the Server Monitor while it shows a server (see "Monitoring" below); a snippet run on several servers, to the servers the user picked, after they confirm it; restoring the workspace when the user enabled it | The host and port of the user's connection or jump host |
| `lib/features/ssh/proxy_connector.dart` | `Socket.connect` | 1 | Connecting to a server (terminal, SFTP, forwards, "Test connection") whose route the user set to go through a saved proxy | Only the proxy the user saved in Settings → Network (never one from HTTPS_PROXY or ALL_PROXY). The app asks it, by SOCKS5 or HTTP CONNECT, for the first hop's host and port, with the proxy login from the credential store when one is set; the SSH session then runs through it with host-key checks on the real server |
| `lib/features/ssh/proxy_connector.dart` | `InternetAddress.lookup` | 1 | The same, only for a SOCKS5 proxy whose "Look up names on the proxy" option the user turned off | This computer's resolver, for the first hop's host name. With the option on (the default) the name goes to the proxy and is not looked up here |
| `lib/features/ssh/ssh_agent_client.dart` | `Socket.connect` | 1 | Authenticating with the SSH agent | The local agent socket (`SSH_AUTH_SOCK`); no network |
| `lib/features/port_forwarding/forwarding_service.dart` | `ServerSocket.bind` | 2 | Starting a local or SOCKS forward, or checking that its port is free | Listens on the address and port of the user's rule (loopback by default) |
| `lib/features/port_forwarding/forwarding_service.dart` | `Socket.connect` | 1 | A remote forward receiving a connection from the server | The target host and port of the user's rule |
| `lib/features/sftp/file_source.dart` | `Process.run` | 1 | Changing permissions of a local file in the file manager | Runs `chmod` on this computer; no network |
| `lib/data/secure/secure_secret_store.dart` | `Process.run` | 1 | Starting the app on Linux, before the credential store is first used | Runs `dbus-send` (or `gdbus` when it is missing) to ask the desktop session bus whether a keyring (Secret Service) is running or can be started; the libsecret store talks to the same bus. No network |
| `lib/core/security/private_files.dart` | `Process.run` | 1 | Opening the data folder at startup, and writing a log file, database backup or export, on Linux and macOS | Runs `chmod` on this computer so only the user can read the app's own files; no network |
| `lib/features/ansible/vault_agent_server.dart` | `ServerSocket.bind` | 1 | Running an Ansible playbook (Automation → Ansible), after the user confirms the run | Listens on a Unix socket in a new 0700 folder of this computer's temporary folder, for the run's lifetime only, and answers ssh-agent requests from the ssh programs Ansible starts: lists and signs with the keys the user confirmed for that run (passing requests for hosts that use the user's own agent to `SSH_AUTH_SOCK`). Never adds, removes or exports keys; no network |
| `lib/core/platform/local_process.dart` | `Process.start` | 1 | Only when a feature the user starts runs an installed program (cloud import through `aws`, `doctl` or `az`; Ansible, and `/bin/chmod` making the run's own host-key script executable). Also `taskkill` on Windows to stop such a program and the programs it started, after its timeout or when the user cancels | The program the user installed, by full path, with an argument list (never a shell) and this app's environment without AppImage variables. What the program reaches is the program's own doing, with the user's own sign-in; the app adds no credentials. Only the program's file name, exit code, duration and output sizes are logged |
| `lib/core/platform/local_process.dart` | `Process.run` | 1 | Stopping such a program on macOS after its timeout or a cancel | Runs `/bin/ps` to find the programs it started, so they are stopped too; no network |
| `lib/features/protocols/ssh_check.dart` | `Socket.connect` | 1 | "Check reachability" on a saved connection | The host and port of the connection, or of its first jump host. Reads the server's SSH greeting, sends one line naming the check and closes: no key exchange, no user name, no credential |
| `lib/features/protocols/http_check.dart` | `HttpClient` | 1 | "Check" or "Check all" on the Endpoints page, and the check that follows trusting a certificate | The user's saved endpoint, directly (environment proxy settings are not used). One `GET` with `Host`, `Accept` and a fixed `User-Agent`; no cookies, no credentials. Redirects are reported, not followed; the body is not downloaded |
| `lib/features/protocols/http_check.dart` | `Socket.startConnect` | 1 | The same checks, for `http://` endpoints | The endpoint's host and port |
| `lib/features/protocols/http_check.dart` | `SecureSocket.connect` | 1 | The same checks, for `https://` endpoints | The endpoint's host and port. The server's certificate is verified against the system's authorities, or compared with the one the user trusted for that endpoint, before the request is sent; a refused server receives nothing but the TLS handshake |
| `lib/features/terminal/backends/telnet/telnet_route.dart` | `Socket.startConnect` | 1 | Opening a saved Telnet endpoint in a terminal (from the Endpoints page, Quick connect `telnet host [port]`, a split of a Telnet pane, Reconnect, or restoring the workspace), and "Check" on a Telnet endpoint, which opens the line, waits up to two seconds for the device's first bytes and closes it | The Telnet endpoint's host and port, directly, unencrypted. Not used when the endpoint is reached through an SSH connection: the SSH server then opens the TCP connection (a `direct-tcpip` channel, like `ssh -L`), and the line is refused rather than opened directly if that SSH connection was deleted. The client offers only TERMINAL-TYPE (`XTERM-256COLOR`), window size and binary; it refuses NEW-ENVIRON, so nothing about this computer's environment is sent, and it never sends a user name or password by itself |
| `lib/features/endpoints/ui/endpoint_actions.dart` | `launchUrl` | 1 | "Open in the browser" on an endpoint | Opens the endpoint's address in the system browser |
| `lib/features/updates/update_service.dart` | `HttpClient` | 1 | The update check: about once a day, at least a minute after the app starts, while "Check for new versions" is on (Settings → About, on by default and can be turned off), or "Check now"; downloading an update only after the user presses "Update now" | `api.github.com` (the latest release of this app's repository) and `github.com` release downloads, over HTTPS with the system's certificate checks. Redirects are followed by the app itself, at most 5, each checked: HTTPS only, and only to `api.github.com`, `github.com`, `objects.githubusercontent.com` or `release-assets.githubusercontent.com`. The release answer and `SHA256SUMS` are read up to 1 MiB, a download up to the size the release gives. Only a `GET` with a fixed `User-Agent`; nothing in the request identifies the user, the computer or the installation. GitHub sees the request's IP address and time, as with any web request |
| `lib/features/updates/update_service.dart` | `Process.start` | 2 | "Update now", after the download matched the release checksum | Runs the downloaded Windows installer, or a shell script that waits for the app to close, puts the new version in place of the old (AppImage, archive folder or macOS app) and starts it; no network |
| `lib/features/updates/update_service.dart` | `Process.run` | 1 | "Update now" on Linux; elsewhere only if a new download folder is not already private (`mkdtemp` makes it so) | `chmod` on the new AppImage or the download folder, or `pkexec apt-get`/`dnf`/`zypper` installing the downloaded package, which asks for the administrator's password; no network beyond what the package manager does for dependencies |
| `lib/features/updates/update_ui.dart` | `launchUrl` | 1 | "What's new" or "Download" on an update | Opens the release page in the system browser |
| `lib/features/settings/ui/settings_page.dart` | `launchUrl` | 1 | Clicking a link on the About page | Opens the project page, issue tracker, releases or an email in the system browser or mail app |
| `lib/features/terminal/ui/terminal_workspace.dart` | `launchUrl` | 1 | "Open link" in a terminal's context menu, shown only when the selection is one web address | Opens the selected address in the system browser |

## Monitoring

The Server Monitor is the only page that keeps talking to servers on its
own while it is open, so its rules are written down here:

- It connects only to servers on screen in it: the servers the user chose to
  watch, while the monitor's overview is open, or the one server whose page
  is open. A server set to Off for commands from the app is never connected.
  The app always starts on the dashboard, so nothing is polled at startup.
- It sends one read-only script per poll, every 2 to 60 seconds (the user's
  setting), and stops polling while the app is hidden or minimised, while
  paused, and when the page is left; leaving releases the connection.
- After a network failure it tries again after 5 seconds, doubling to one
  minute. A refused login or host key stops it until the user presses Retry.
- Charts of past hours and days, the comparison of servers and the export
  read figures saved in the local database and never connect. An export is a
  file written where the user chooses; nothing is sent anywhere.

## Not used

Apart from the rows above, no code in `lib/` creates an `HttpClient`,
`WebSocket`, `SecureSocket`, `RawSocket` or `RawDatagramSocket`, binds an
`HttpServer`, or resolves names. Nothing is checked in the background: the
endpoint and reachability checks run only when the user asks for them. No dependency is an analytics, crash reporting,
feature flag or tracking package; the inventory test checks `pubspec.yaml`
for them.
