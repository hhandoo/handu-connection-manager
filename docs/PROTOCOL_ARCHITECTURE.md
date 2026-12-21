# Protocol architecture

How the app describes the protocols it speaks, how it checks servers and web
services, and how it reconnects. Status words follow
[FEATURE_MATRIX.md](project/FEATURE_MATRIX.md).

## What exists

| Part | Where | Status |
| --- | --- | --- |
| Protocol registry | `lib/domain/protocols/protocol.dart` | Implemented: SSH, HTTPS, HTTP, Telnet, serial |
| Reconnect policy | `lib/domain/protocols/reconnect_policy.dart` | Implemented; used by terminal sessions |
| Check results | `lib/domain/protocols/check_result.dart` | Implemented |
| SSH reachability check | `lib/features/protocols/ssh_check.dart`, `connection_check.dart` | Implemented ("Check reachability" in a connection's menu) |
| HTTP(S) check with certificate pinning | `lib/features/protocols/http_check.dart` | Implemented (Endpoints page) |
| Saved endpoints | `endpoints` table, `lib/features/endpoints` | Implemented for HTTP, HTTPS, Telnet and serial |
| Terminal backends | `lib/features/terminal/backends` | Implemented: SSH shell, Telnet, serial (Windows, macOS, Linux) |
| Telnet check | `lib/features/protocols/telnet_check.dart` | Implemented ("Check" on a Telnet card) |
| Reaching a Telnet endpoint through an SSH connection | `endpoints.via_connection_id` and the `throughSsh` option | Implemented |
| Proxies for SSH and SFTP | `lib/features/ssh/proxy_connector.dart`, `proxies` table | Implemented: SOCKS5, HTTP CONNECT |
| Session lifecycle states (`LinkState`) | — | Planned |

SSH sessions, SFTP and port forwarding keep using the existing stack
(`features/ssh`, `features/sftp`, `features/port_forwarding`). The registry
describes them; it does not wrap or replace them.

## Registry

A `ProtocolDescriptor` is data: an id stored in the database, a label, the
default port, whether traffic is encrypted, a security note for unencrypted
protocols, where connections of that protocol are saved, and what the app
does over it.

| Id | Label | Port | Encrypted | Saved in | Features |
| --- | --- | --- | --- | --- | --- |
| `ssh` | SSH | 22 | yes | `connections` | terminal, files (SFTP), port forwarding, check |
| `https` | HTTPS | 443 | yes | `endpoints` | check, open in the browser |
| `http` | HTTP | 80 | no (warning shown) | `endpoints` | check, open in the browser |
| `telnet` | Telnet | 23 | no (warning shown) | `endpoints` | terminal, check |
| `serial` | Serial | — | no (a local cable) | `endpoints` | terminal |

Ids never change once released: rows and backups store them. An id this
version does not know (from a newer backup) is skipped at import with a
warning.

### Adding a protocol

1. Add a descriptor to `ProtocolRegistry` with a new id. An unencrypted
   protocol must have a `securityNote`; a unit test checks this.
2. Put the code that speaks it in `lib/features/<protocol>` or
   `lib/features/protocols`. Map its errors to `AppException` kinds.
3. List every new network call in
   [NETWORK_OPERATIONS.md](NETWORK_OPERATIONS.md); the inventory test fails
   until the table matches the code.
4. Keep verification on: host keys, certificates. Offer pinning for
   self-signed certificates, never a switch that turns checking off.
5. Add unit tests, integration tests against a local server, and widget
   tests for its screens.
6. Update this page and the feature matrix.

## Terminal backends

A terminal tab holds a `TerminalSession` (screen, clipboard, keys,
reconnecting, status) and one `TerminalBackend` per connection attempt. A
backend only moves text: `open` with the screen size, `output`, `write`,
`resize`, and `done`, which ends with `Exited` (a program's exit code or
signal, or a line's reason) or `Lost` (worth reconnecting). Where a session
goes is its `SessionOrigin`: `SshOrigin` for a saved or quick SSH target,
`EndpointOrigin` for a Telnet or serial endpoint.

| Backend | Speaks | Notes |
| --- | --- | --- |
| `SshShellBackend` | An SSH shell channel with a PTY | Environment variables and agent forwarding are requested on this channel only; refusals become a `SessionSetupNotice` banner |
| `TelnetBackend` | RFC 854 through `TelnetCodec` | Negotiates binary, echo, suppress-go-ahead, NAWS (window size) and terminal type (`XTERM-256COLOR` only). Never NEW-ENVIRON, TERMINAL-SPEED or X-DISPLAY-LOCATION. Character set UTF-8, Latin-1 or ASCII; Enter as CR, LF or CR LF; local echo automatic, on or off. The route is a `DirectTelnetRoute` (a socket from this computer) or an `SshTelnetRoute` (a direct-tcpip channel opened by a saved SSH connection, like `ssh -L`); a route set to go through SSH whose connection is gone becomes `MissingSshTelnetRoute` and refuses |
| `SerialBackend` | A local serial port through `SerialDriver` | `PosixSerialDriver` (termios through `dart:ffi`; exclusive open with TIOCEXCL; standard rates by their Bxxx code, others by termios2 BOTHER on Linux or IOSSIOSPEED on macOS; only `/dev` paths, and a non-tty is refused) or `WindowsSerialDriver` (Win32 COM ports, overlapped I/O, no sharing). Send break and DTR/RTS through `SerialControls`. No driver on Android. One session per port: a serial pane does not split |

Command history attaches only to saved SSH connections; Telnet and serial
sessions are never recorded.

## Proxies

`ProxyConnector` opens the first hop's TCP connection (the server, or its
first jump host) through a saved proxy and hands the SSH layer a socket, so
the SSH handshake and the host-key check run end to end as usual:

- **SOCKS5** (RFC 1928): no authentication, or username and password
  (RFC 1929). By default the host name is sent to the proxy, so this
  computer never looks it up (as Tor needs).
- **HTTP CONNECT**: optional basic authentication, sent in the clear to the
  proxy.

A proxy that cannot be reached, refuses or answers wrongly is an error; the
app never falls back to a direct connection. Ansible leaves proxied servers
out, and "Check reachability" does not check a proxied server at all,
because a direct probe would reveal this computer's address to it.

## Checks

Checks run only when the user asks: a button on the Endpoints page ("Check",
"Check all"), the check after trusting a certificate, or "Check reachability"
in a connection's menu. A Telnet check opens the line (directly or through
its SSH connection), reads the device's first bytes, answers nothing and
closes. Nothing is checked at startup or in the background.
Each check is recorded in the activity history (`endpoint_check`,
`reachability_check`), with its outcome and time.

| Outcome | Meaning |
| --- | --- |
| Answered | The service answered as expected |
| Needs attention | It answered, but: a 4xx status other than 401/403, a redirect from HTTPS to HTTP, a certificate that expires within 14 days or has expired (pinned), a port that does not speak SSH, an SSH-1-only server |
| Failed | Not reached (refused, timed out, name not found), closed without answering, an answer that is not HTTP, a 5xx status, a TLS failure, or a certificate that was refused |

401 and 403 count as answered: the service is up and asks for a sign-in.

### SSH reachability

`SshCheck` connects to the port, reads the server's identification line
(RFC 4253, section 4.2; other lines before it are allowed), sends one line
of its own, `SSH-2.0-handuLINK_Check`, so the server logs an
ordinary closed connection, and closes. No key exchange, no user name, no
credential. It reports the connect time and the server's version string,
with control characters removed.

A connection through jump hosts cannot be checked without logging in to
them. `ConnectionChecker` checks the first jump host, the only one this
device connects to, and the result says so.

### HTTP and HTTPS

`HttpCheck` sends one `GET` to the saved address:

- directly, without environment proxy settings;
- with `Host`, `Accept: */*` and `User-Agent: handuLINK-Check`,
  and no cookies or credentials;
- without following redirects (the target is reported);
- without downloading the body (the connection is closed after the
  headers);
- with a 10-second limit on connecting and on the answer.

It reports the status, the time to the response headers, the `Server`
header and the redirect target. Text from the server is cleaned of control
characters and shortened before it is shown or stored.

### Certificates

Certificates are verified against the authorities the device trusts, with
the host name checked. Verification cannot be turned off.

A service with a self-signed or private certificate can be trusted by
pinning: the user reviews the certificate (subject, issuer, validity, SHA-256
fingerprint and what is wrong with it as far as it shows) and confirms. The
SHA-256 of the certificate is saved in the endpoint's options. From then on:

- the TLS handshake completes even when the system refuses the certificate,
  so the server's own (leaf) certificate can be read;
- that certificate's SHA-256 is compared with the pin **before any byte of
  the request is sent**; a mismatch closes the connection, and the server
  receives nothing but the handshake;
- the comparison uses the server's own certificate, not whichever
  certificate of the chain failed verification: pinning a private authority
  does not accept another certificate that names it as issuer (an
  integration test covers this);
- a certificate the system trusts is accepted without looking at the pin.

When the certificate changes, the check fails with "Certificate changed",
shows both fingerprints, and trusting the new one needs a second, explicit
confirmation. Trusting, replacing and forgetting a certificate are recorded
in the activity history under Security with the fingerprints.

## Saved endpoints

The `endpoints` table ([DATABASE_SCHEMA.md](DATABASE_SCHEMA.md)) keeps the
protocol, host, optional port and JSON options. For HTTP and HTTPS the
options are `path` (path and query) and `pinnedCertificate`. A Telnet
endpoint keeps its character set, Enter key, local echo and `throughSsh`
(with `via_connection_id`); a serial endpoint keeps the port in `host` and
its line settings (baud rate, data bits, parity, stop bits, flow control,
DTR/RTS on open, Enter key, local echo) in its options. No Telnet password
is stored.

Addresses are parsed by `HttpAddress.parse`. An address without a scheme is
taken as HTTPS. These are refused, when typed and when imported from a
backup, because endpoints are stored unencrypted:

- a user name or password (`https://user:pass@host`);
- query parameters that usually carry a secret (`token`, `api_key`,
  `password`, `key`, `sig`, `X-Amz-Signature` and similar);
- anything the redaction patterns recognise as a token (for example a JSON
  Web Token in the path);
- a fragment (`#…`), which is never sent to the server.

Changing the protocol, host or port of an endpoint forgets its pinned
certificate: a pin belongs to one server.

Endpoints are included in backups. Older backups have none and import as
before.

## Reconnect policy

`ReconnectPolicy` decides whether and when to try again:

- the wait starts at 2 s and doubles with each attempt, up to 1 minute;
- each wait moves by up to ±20 % at random, so sessions that dropped
  together do not reconnect at the same moment;
- the number of attempts comes from Settings → General ("Reconnect
  attempts");
- only failures that `AppException.isRetryable` accepts are retried:
  network errors, timeouts and dropped connections. A rejected login, a
  rejected or changed host key and a cancel are never retried.

Terminal sessions use it when a connection drops.
