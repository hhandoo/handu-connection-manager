@Tags(['integration'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/core/utilities/cancellation.dart';
import 'package:handu_link/domain/protocols/check_result.dart';
import 'package:handu_link/features/protocols/http_check.dart';
import 'package:handu_link/features/protocols/ssh_check.dart';

import '../support/test_sshd.dart';

/// Checks against servers on this machine: plain and TLS HTTP servers with
/// self-signed and CA-signed certificates made by openssl, raw sockets that
/// misbehave, and a real sshd.
void main() {
  final hasOpenssl = Process.runSync('sh', ['-c', 'command -v openssl']).exitCode == 0;
  late Directory dir;

  setUpAll(() async {
    dir = await Directory.systemTemp.createTemp('endpoint_checks');
    if (!hasOpenssl) return;
    Future<void> run(String script) async {
      final r = await Process.run('sh', ['-c', script], workingDirectory: dir.path);
      if (r.exitCode != 0) throw StateError('openssl failed: ${r.stderr}');
    }

    await File(p.join(dir.path, 'san.ext')).writeAsString('subjectAltName=DNS:localhost,IP:127.0.0.1\n');
    // A self-signed certificate, as an appliance or a home server has.
    await run(
      'openssl req -x509 -newkey rsa:2048 -nodes -keyout self.key -out self.pem -days 30 '
      '-subj /CN=localhost -addext subjectAltName=DNS:localhost,IP:127.0.0.1 2>/dev/null',
    );
    // A private authority and a certificate it issued.
    await run(
      'openssl req -x509 -newkey rsa:2048 -nodes -keyout ca.key -out ca.pem -days 30 -subj "/CN=Test CA" 2>/dev/null',
    );
    await run('openssl req -newkey rsa:2048 -nodes -keyout leaf.key -out leaf.csr -subj /CN=localhost 2>/dev/null');
    await run(
      'openssl x509 -req -in leaf.csr -CA ca.pem -CAkey ca.key -CAcreateserial -out leaf.pem -days 30 '
      '-extfile san.ext 2>/dev/null',
    );
    await run('cat leaf.pem ca.pem > chain.pem');
    // Issued by the same authority, for another name.
    await File(p.join(dir.path, 'other.ext')).writeAsString('subjectAltName=DNS:other.example\n');
    await run(
      'openssl req -newkey rsa:2048 -nodes -keyout other.key -out other.csr -subj /CN=other.example 2>/dev/null',
    );
    await run(
      'openssl x509 -req -in other.csr -CA ca.pem -CAkey ca.key -CAcreateserial -out other.pem -days 30 '
      '-extfile other.ext 2>/dev/null',
    );
  });

  tearDownAll(() async => dir.delete(recursive: true));

  String fingerprintOf(String pem) {
    final r = Process.runSync('openssl', ['x509', '-in', p.join(dir.path, pem), '-noout', '-fingerprint', '-sha256']);
    return CertificateInfo.normalizeFingerprint((r.stdout as String).split('=').last)!;
  }

  /// A small web server; [requests] counts what reached it.
  Future<({HttpServer server, List<HttpRequest> requests})> serve({SecurityContext? tls}) async {
    final server = tls == null
        ? await HttpServer.bind(InternetAddress.loopbackIPv4, 0)
        : await HttpServer.bindSecure(InternetAddress.loopbackIPv4, 0, tls);
    server.serverHeader = 'test-server/1.0';
    final requests = <HttpRequest>[];
    server.listen((request) async {
      requests.add(request);
      final response = request.response;
      switch (request.uri.path) {
        case '/redirect':
          response
            ..statusCode = HttpStatus.found
            ..headers.set(HttpHeaders.locationHeader, 'http://localhost/plain');
        case '/login-redirect':
          response
            ..statusCode = HttpStatus.seeOther
            ..headers.set(HttpHeaders.locationHeader, '/sso/callback?code=s3cr3t-code&state=xyz#frag');
        case '/missing':
          response.statusCode = HttpStatus.notFound;
        case '/boom':
          response.statusCode = HttpStatus.serviceUnavailable;
        case '/login':
          response.statusCode = HttpStatus.unauthorized;
        default:
          response.write('a body that is never read' * 1000);
      }
      await response.close();
    });
    addTearDown(() => server.close(force: true));
    return (server: server, requests: requests);
  }

  SecurityContext tlsContext(String chain, String key) => SecurityContext()
    ..useCertificateChain(p.join(dir.path, chain))
    ..usePrivateKey(p.join(dir.path, key));

  /// A raw TCP server that runs [onConnect] for each connection. It keeps
  /// the accepted sockets: the VM closes a socket nothing refers to once it
  /// is garbage collected, which made a silent server hang up mid-test.
  Future<ServerSocket> rawServer(void Function(Socket socket) onConnect) async {
    final server = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final accepted = <Socket>[];
    server.listen((socket) {
      accepted.add(socket);
      onConnect(socket);
    });
    addTearDown(() async {
      for (final socket in accepted) {
        socket.destroy();
      }
      await server.close();
    });
    return server;
  }

  Future<int> closedPort() async {
    final s = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = s.port;
    await s.close();
    return port;
  }

  group('HTTP check', () {
    test('reports status, latency and server, sends nothing personal', () async {
      final web = await serve();
      final result = await HttpCheck().run(Uri.parse('http://127.0.0.1:${web.server.port}/'));
      expect(result.outcome, CheckOutcome.ok);
      expect(result.statusCode, 200);
      expect(result.summary, '200 OK');
      expect(result.server, 'test-server/1.0');
      expect(result.latency, isNotNull);
      expect(result.certificate, isNull);
      expect(web.requests, hasLength(1));
      final request = web.requests.single;
      expect(request.method, 'GET');
      expect(request.headers.value(HttpHeaders.userAgentHeader), HttpCheck.userAgent);
      expect(request.headers.value(HttpHeaders.cookieHeader), isNull);
      expect(request.headers.value(HttpHeaders.authorizationHeader), isNull);
    });

    test('reports redirects without following them', () async {
      final web = await serve();
      final result = await HttpCheck().run(Uri.parse('http://127.0.0.1:${web.server.port}/redirect'));
      expect(result.statusCode, 302);
      expect(result.location, 'http://localhost/plain');
      expect(result.summary, '302 Found → http://localhost/plain');
      expect(web.requests, hasLength(1));
    });

    test('a redirect target is shown without its query', () async {
      final web = await serve();
      final result = await HttpCheck().run(Uri.parse('http://127.0.0.1:${web.server.port}/login-redirect'));
      expect(result.location, 'http://127.0.0.1:${web.server.port}/sso/callback?…');
      expect(result.summary, isNot(contains('s3cr3t')));
    });

    test('repeated headers do not break the check', () async {
      final raw = await rawServer((s) {
        s.listen((_) {
          s.add(
            utf8.encode(
              'HTTP/1.1 301 Moved\r\nServer: first\r\nServer: second\r\n'
              'Location: /a\r\nLocation: /b\r\nContent-Length: 0\r\nConnection: close\r\n\r\n',
            ),
          );
          unawaited(s.flush().then((_) => s.close()));
        });
      });
      final result = await HttpCheck().run(Uri.parse('http://127.0.0.1:${raw.port}/'));
      expect(result.statusCode, 301);
      expect(result.server, 'first');
      expect(result.location, 'http://127.0.0.1:${raw.port}/a');
    });

    test('classifies error statuses', () async {
      final web = await serve();
      final base = 'http://127.0.0.1:${web.server.port}';
      final missing = await HttpCheck().run(Uri.parse('$base/missing'));
      expect(missing.outcome, CheckOutcome.warning);
      final boom = await HttpCheck().run(Uri.parse('$base/boom'));
      expect(boom.outcome, CheckOutcome.failed);
      expect(boom.summary, '503 Service Unavailable');
      final login = await HttpCheck().run(Uri.parse('$base/login'));
      expect(login.outcome, CheckOutcome.ok);
      expect(login.notes.single, contains('sign-in'));
    });

    test('a closed port is a network failure', () async {
      final result = await HttpCheck().run(Uri.parse('http://127.0.0.1:${await closedPort()}/'));
      expect(result.outcome, CheckOutcome.failed);
      expect(result.failure!.kind, FailureKind.network);
      expect(result.summary, startsWith('Could not connect to 127.0.0.1:'));
    });

    test('a server that never answers times out', () async {
      final silent = await rawServer((_) {});
      final result = await HttpCheck(timeout: const Duration(milliseconds: 300))
          .run(Uri.parse('http://127.0.0.1:${silent.port}/'));
      expect(result.failure!.kind, FailureKind.timeout, reason: result.summary);
    });

    test('a server that hangs up without answering is reported as such', () async {
      final hangUp = await rawServer((s) => s.listen((_) => unawaited(s.close())));
      final result = await HttpCheck().run(Uri.parse('http://127.0.0.1:${hangUp.port}/'));
      expect(result.outcome, CheckOutcome.failed);
      expect(result.failure!.kind, FailureKind.network);
      expect(result.summary, '127.0.0.1:${hangUp.port} closed the connection without answering.');
      expect(result.failure!.hint, contains('https://'));
    });

    test('an answer that is not HTTP is reported as such', () async {
      final ssh = await rawServer((s) {
        s.add(utf8.encode('SSH-2.0-OpenSSH_9.9\r\n'));
        unawaited(s.flush().then((_) => s.close()));
      });
      final result = await HttpCheck().run(Uri.parse('http://127.0.0.1:${ssh.port}/'));
      expect(result.outcome, CheckOutcome.failed);
      expect(result.summary, contains('was not HTTP'));
    });

    test('cancelling stops a check at once', () async {
      final silent = await rawServer((_) {});
      final token = CancellationToken();
      final started = DateTime.now();
      final pending = HttpCheck(timeout: const Duration(seconds: 30))
          .run(Uri.parse('http://127.0.0.1:${silent.port}/'), cancel: token);
      await Future<void>.delayed(const Duration(milliseconds: 100));
      token.cancel();
      final result = await pending;
      expect(result.failure!.kind, FailureKind.cancelled);
      expect(DateTime.now().difference(started), lessThan(const Duration(seconds: 5)));
    });
  });

  group('HTTPS check', () {
    final skip = hasOpenssl ? null : 'openssl not found';

    test('a self-signed certificate is refused and nothing is sent', () async {
      final web = await serve(tls: tlsContext('self.pem', 'self.key'));
      final result = await HttpCheck().run(Uri.parse('https://localhost:${web.server.port}/'));
      expect(result.outcome, CheckOutcome.failed);
      expect(result.failure!.kind, FailureKind.certificate);
      expect(result.summary, 'Certificate not trusted');
      final cert = result.certificate!;
      expect(cert.trust, CertificateTrust.untrusted);
      expect(cert.sha256, fingerprintOf('self.pem'));
      expect(cert.selfSigned, isTrue);
      expect(cert.subject, contains('localhost'));
      expect(web.requests, isEmpty, reason: 'the request must not reach an untrusted server');
    }, skip: skip);

    test('the pinned certificate is accepted', () async {
      final web = await serve(tls: tlsContext('self.pem', 'self.key'));
      final result = await HttpCheck().run(
        Uri.parse('https://localhost:${web.server.port}/'),
        pinned: fingerprintOf('self.pem'),
      );
      expect(result.outcome, CheckOutcome.ok);
      expect(result.statusCode, 200);
      expect(result.certificate!.trust, CertificateTrust.pinned);
      expect(web.requests, hasLength(1));
    }, skip: skip);

    test('a different certificate from the pinned one is refused', () async {
      final web = await serve(tls: tlsContext('self.pem', 'self.key'));
      final result = await HttpCheck().run(
        Uri.parse('https://localhost:${web.server.port}/'),
        pinned: fingerprintOf('ca.pem'),
      );
      expect(result.failure!.kind, FailureKind.certificate);
      expect(result.summary, 'Certificate changed');
      expect(result.certificate!.trust, CertificateTrust.changed);
      expect(result.certificate!.sha256, fingerprintOf('self.pem'));
      expect(web.requests, isEmpty);
    }, skip: skip);

    test('pinning the authority does not accept the server certificate', () async {
      // The pin is compared with the server's own certificate, not with
      // whichever certificate of the chain failed verification.
      final web = await serve(tls: tlsContext('chain.pem', 'leaf.key'));
      final result = await HttpCheck().run(
        Uri.parse('https://localhost:${web.server.port}/'),
        pinned: fingerprintOf('ca.pem'),
      );
      expect(result.failure!.kind, FailureKind.certificate);
      expect(result.certificate!.sha256, fingerprintOf('leaf.pem'));
      expect(web.requests, isEmpty);
    }, skip: skip);

    test('a certificate from a trusted authority needs no pin', () async {
      final web = await serve(tls: tlsContext('chain.pem', 'leaf.key'));
      final trusted = SecurityContext()..setTrustedCertificates(p.join(dir.path, 'ca.pem'));
      final result = await HttpCheck(context: trusted).run(Uri.parse('https://localhost:${web.server.port}/redirect'));
      expect(result.statusCode, 302);
      expect(result.certificate!.trust, CertificateTrust.system);
      expect(result.certificate!.issuer, contains('Test CA'));
      // https → http is a downgrade worth pointing out.
      expect(result.outcome, CheckOutcome.warning);
      expect(result.notes, contains(contains('unencrypted')));
    }, skip: skip);

    test('a pin is a constraint: a different certificate is refused even when the system trusts it', () async {
      final web = await serve(tls: tlsContext('chain.pem', 'leaf.key'));
      final trusted = SecurityContext()..setTrustedCertificates(p.join(dir.path, 'ca.pem'));
      final result = await HttpCheck(context: trusted)
          .run(Uri.parse('https://localhost:${web.server.port}/'), pinned: fingerprintOf('self.pem'));
      expect(result.outcome, CheckOutcome.failed);
      expect(result.failure!.kind, FailureKind.certificate);
      expect(result.summary, 'Certificate changed');
      expect(result.certificate!.trust, CertificateTrust.changed);
      expect(result.certificate!.sha256, fingerprintOf('leaf.pem'));
      expect(web.requests, isEmpty, reason: 'nothing is sent before the pin is checked');

      final same = await HttpCheck(context: trusted)
          .run(Uri.parse('https://localhost:${web.server.port}/'), pinned: fingerprintOf('leaf.pem'));
      expect(same.outcome, CheckOutcome.ok);
      expect(same.certificate!.trust, CertificateTrust.pinned);
      expect(web.requests, hasLength(1));
    }, skip: skip);

    test('a trusted authority\'s certificate for another name is refused', () async {
      final web = await serve(tls: tlsContext('other.pem', 'other.key'));
      final trusted = SecurityContext()..setTrustedCertificates(p.join(dir.path, 'ca.pem'));
      final result = await HttpCheck(context: trusted).run(Uri.parse('https://localhost:${web.server.port}/'));
      expect(result.failure!.kind, FailureKind.certificate);
      expect(result.certificate!.subject, contains('other.example'));
      expect(result.certificate!.problems(DateTime.now(), 'localhost').single, contains('not issued for "localhost"'));
      expect(web.requests, isEmpty);
    }, skip: skip);

    test('TLS to a plain HTTP port fails clearly', () async {
      final web = await serve();
      final result = await HttpCheck().run(Uri.parse('https://127.0.0.1:${web.server.port}/'));
      expect(result.outcome, CheckOutcome.failed);
      expect(result.summary, contains('secure connection'));
    });
  });

  group('SSH check', () {
    test('reads the identification line and answers with its own', () async {
      final received = Completer<String>();
      final server = await rawServer((s) {
        s.add(utf8.encode('Welcome, unrelated text first\r\nSSH-2.0-OpenSSH_9.9 Test\r\n'));
        s.listen((data) {
          if (!received.isCompleted) received.complete(utf8.decode(data));
        });
      });
      final result = await SshCheck().run('127.0.0.1', server.port, notes: const ['a note']);
      expect(result.outcome, CheckOutcome.ok);
      expect(result.banner, 'SSH-2.0-OpenSSH_9.9 Test');
      expect(result.summary, 'SSH-2.0-OpenSSH_9.9 Test');
      expect(result.notes, ['a note']);
      expect(result.latency, isNotNull);
      expect(await received.future.timeout(const Duration(seconds: 5)), '${SshCheck.identification}\r\n');
    });

    test('a port that speaks another protocol is not an SSH server', () async {
      final server = await rawServer((s) => s.add(utf8.encode('220 mail.example ESMTP\r\n')));
      final result = await SshCheck(timeout: const Duration(milliseconds: 500)).run('127.0.0.1', server.port);
      expect(result.outcome, CheckOutcome.warning);
      expect(result.summary, contains('not an SSH server'));
      expect(result.notes.single, contains('220 mail.example ESMTP'));
    });

    test('a silent port is open but not answering', () async {
      final server = await rawServer((_) {});
      final result = await SshCheck(timeout: const Duration(milliseconds: 300)).run('127.0.0.1', server.port);
      expect(result.outcome, CheckOutcome.warning);
      expect(result.summary, contains('no SSH server answered'));
    });

    test('an SSH-1 only server is a warning', () async {
      final server = await rawServer((s) => s.add(utf8.encode('SSH-1.5-old\r\n')));
      final result = await SshCheck().run('127.0.0.1', server.port);
      expect(result.outcome, CheckOutcome.warning);
      expect(result.notes.single, contains('version 1'));
    });

    test('a closed port fails', () async {
      final result = await SshCheck().run('127.0.0.1', await closedPort());
      expect(result.outcome, CheckOutcome.failed);
      expect(result.failure!.kind, FailureKind.network);
    });

    test('control characters in the banner are not shown', () async {
      final server = await rawServer((s) => s.add(utf8.encode('SSH-2.0-evil\x1b[31mred\x07\r\n')));
      final result = await SshCheck().run('127.0.0.1', server.port);
      expect(result.banner, 'SSH-2.0-evil [31mred');
    });

    test('a real OpenSSH server answers', () async {
      final sshd = await TestSshd.start();
      addTearDown(sshd.dispose);
      final result = await SshCheck().run('127.0.0.1', sshd.port);
      expect(result.outcome, CheckOutcome.ok);
      expect(result.banner, startsWith('SSH-2.0-OpenSSH'));
    }, skip: TestSshd.available ? null : 'OpenSSH server binaries not found');
  });
}
