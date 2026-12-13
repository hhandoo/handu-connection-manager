# Protocol architecture

How the app describes the protocols it speaks, how it checks servers and web
services, and how it reconnects. Status words follow
[FEATURE_MATRIX.md](../FEATURE_MATRIX.md).

## What exists

| Part | Where | Status |
| --- | --- | --- |
| Protocol registry | `lib/domain/protocols/protocol.dart` | Implemented: SSH, HTTPS, HTTP |
| Reconnect policy | `lib/domain/protocols/reconnect_policy.dart` | Implemented; used by terminal sessions |
| Check results | `lib/domain/protocols/check_result.dart` | Implemented |
| SSH reachability check | `lib/features/protocols/ssh_check.dart`, `connection_check.dart` | Implemented ("Check reachability" in a connection's menu) |
| HTTP(S) check with certificate pinning | `lib/features/protocols/http_check.dart` | Implemented (Endpoints page) |
| Saved endpoints | `endpoints` table, `lib/features/endpoints` | Implemented for HTTP and HTTPS |
| Session lifecycle states (`LinkState`) | — | Planned: comes with the first adapter that keeps a session open (Telnet or VNC) |
| Reaching an endpoint through an SSH connection | `endpoints.via_connection_id` | Planned |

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

## Checks

Checks run only when the user asks: a button on the Endpoints page ("Check",
"Check all"), the check after trusting a certificate, or "Check reachability"
in a connection's menu. Nothing is checked at startup or in the background.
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
of its own, `SSH-2.0-HanduConnectionManager_Check`, so the server logs an
ordinary closed connection, and closes. No key exchange, no user name, no
credential. It reports the connect time and the server's version string,
with control characters removed.

A connection through jump hosts cannot be checked without logging in to
them. `ConnectionChecker` checks the first jump host, the only one this
device connects to, and the result says so.

### HTTP and HTTPS

`HttpCheck` sends one `GET` to the saved address:

- directly, without environment proxy settings;
- with `Host`, `Accept: */*` and `User-Agent: HanduConnectionManager-Check`,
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
options are `path` (path and query) and `pinnedCertificate`.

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
- the number of attempts comes from Settings → Terminal ("Reconnect
  attempts");
- only failures that `AppException.isRetryable` accepts are retried:
  network errors, timeouts and dropped connections. A rejected login, a
  rejected or changed host key and a cancel are never retried.

Terminal sessions use it when a connection drops. Background jobs have their
own retry settings per job.
