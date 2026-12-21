import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/core/utilities/cancellation.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/domain/protocols/check_result.dart';
import 'package:handu_link/domain/protocols/protocol.dart';
import 'package:handu_link/features/endpoints/endpoint_service.dart';
import 'package:handu_link/features/protocols/check_support.dart';
import 'package:handu_link/features/protocols/connection_check.dart';
import 'package:handu_link/features/protocols/http_check.dart';
import 'package:handu_link/features/protocols/ssh_check.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';

import '../support/test_env.dart';

/// Answers with a prepared result and remembers what it was asked.
class _FakeHttp extends HttpCheck {
  _FakeHttp(this.result);
  CheckResult result;
  final calls = <(Uri, String?)>[];

  @override
  Future<CheckResult> run(Uri uri, {String? pinned, CancellationToken? cancel}) async {
    calls.add((uri, pinned));
    return result;
  }
}

class _FakeSsh extends SshCheck {
  final calls = <(String, int, List<String>)>[];

  @override
  Future<CheckResult> run(String host, int port, {CancellationToken? cancel, List<String> notes = const []}) async {
    calls.add((host, port, notes));
    return CheckResult(
      at: DateTime(2026),
      target: '$host:$port',
      outcome: CheckOutcome.ok,
      summary: 'SSH-2.0-Test',
      banner: 'SSH-2.0-Test',
      notes: notes,
    );
  }
}

void main() {
  group('protocol registry', () {
    test('ids are unique and stable', () {
      final ids = ProtocolRegistry.all.map((p) => p.id).toList();
      expect(ids.toSet(), hasLength(ids.length));
      expect(ids, containsAll(['ssh', 'https', 'http', 'telnet', 'serial']));
      expect(ids, isNot(contains('local')), reason: 'the local terminal is not in this release');
      expect(ProtocolRegistry.byId('https'), same(ProtocolRegistry.https));
      expect(ProtocolRegistry.byId('gopher'), isNull);
    });

    test('SSH is saved as a connection, web services as endpoints', () {
      expect(ProtocolRegistry.ssh.store, ProtocolStore.connections);
      expect(ProtocolRegistry.endpointProtocols, [
        ProtocolRegistry.https,
        ProtocolRegistry.http,
        ProtocolRegistry.telnet,
        ProtocolRegistry.serial,
      ]);
      expect(ProtocolRegistry.ssh.supports(ProtocolFeature.files), isTrue);
      expect(ProtocolRegistry.https.supports(ProtocolFeature.terminal), isFalse);
    });

    test('every unencrypted protocol carries a warning', () {
      for (final p in ProtocolRegistry.all.where((p) => !p.encrypted)) {
        expect(p.securityNote, isNotNull, reason: p.id);
      }
    });
  });

  group('HttpAddress', () {
    HttpAddress parse(String s) => HttpAddress.parse(s);
    Matcher refused(String text) =>
        throwsA(isA<AppException>().having((e) => '${e.message} ${e.hint}', 'message', contains(text)));

    test('takes an address without a scheme as HTTPS', () {
      final a = parse('  grafana.lan:3000/d/abc  ');
      expect((a.protocol, a.host, a.port, a.path), ('https', 'grafana.lan', 3000, '/d/abc'));
    });

    test('drops the default port and keeps the query', () {
      final a = parse('http://router.lan:80/status?x=1&y=two');
      expect((a.protocol, a.port, a.path), ('http', null, '/status?x=1&y=two'));
      expect(parse('HTTPS://Example.org').path, '/');
      expect(parse('https://example.org:443/').port, isNull);
    });

    test('accepts addresses', () {
      expect(parse('https://192.168.1.1:8006').host, '192.168.1.1');
      expect(parse('https://[fd00::1]:8443/').host, 'fd00::1');
    });

    test('refuses what is not a saved web service', () {
      expect(() => parse(''), refused('Enter an address'));
      expect(() => parse('ftp://files.lan'), refused('Only http:// and https://'));
      expect(() => parse('https://bad_host.lan'), refused('not a valid host name'));
      expect(() => parse('https://host.lan:70000'), throwsA(isA<AppException>()));
      expect(() => parse('https://host.lan/#section'), refused('after "#"'));
    });

    test('refuses secrets in the address', () {
      expect(() => parse('https://admin:hunter2@nas.lan'), refused('user name and password'));
      for (final name in ['token', 'access_token', 'api_key', 'apiKey', 'password', 'key', 'sig', 'X-Amz-Signature']) {
        expect(() => parse('https://h.lan/?$name=abc'), refused('"$name" parameter'), reason: name);
      }
      expect(
        () => parse('https://h.lan/hook/eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0In0.c2lnbmF0dXJl'),
        refused('token or password'),
      );
    });

    test('rebuilds the address it parsed', () {
      for (final input in [
        'https://grafana.lan:3000/d/abc?orgId=1',
        'http://192.168.1.1/',
        'https://[fd00::1]:8443/ui',
      ]) {
        final a = parse(input);
        final e = Endpoint(
          id: 'x',
          name: 'x',
          protocol: a.protocol,
          host: a.host,
          port: a.port,
          options: HttpEndpointOptions(path: a.path).toJson(),
          createdAt: DateTime(2026),
          updatedAt: DateTime(2026),
        );
        expect(e.uri.toString(), input);
      }
    });
  });

  group('certificates', () {
    CertificateInfo cert({
      String subject = '/CN=nas.lan',
      String issuer = '/CN=Some CA',
      int from = -10,
      int to = 300,
    }) {
      final now = DateTime.now();
      return CertificateInfo(
        subject: subject,
        issuer: issuer,
        notBefore: now.add(Duration(days: from)),
        notAfter: now.add(Duration(days: to)),
        sha256: 'ab' * 32,
        trust: CertificateTrust.untrusted,
      );
    }

    test('fingerprints are shown in pairs and read back from common formats', () {
      expect(CertificateInfo.formatFingerprint('0a1b2c'), '0A:1B:2C');
      final hex = '0a' * 32;
      expect(CertificateInfo.normalizeFingerprint('sha256 Fingerprint=${CertificateInfo.formatFingerprint(hex)}'), hex);
      expect(CertificateInfo.normalizeFingerprint('0A 0A ${'0a' * 30}'), hex);
      expect(CertificateInfo.normalizeFingerprint('0a' * 20), isNull, reason: 'SHA-1 is not accepted');
    });

    test('explains what it can see', () {
      final now = DateTime.now();
      expect(cert(to: -1).problems(now, 'nas.lan').single, startsWith('It expired on'));
      expect(cert(from: 2).problems(now, 'nas.lan').single, startsWith('It is not valid before'));
      expect(cert(issuer: '/CN=nas.lan').problems(now, 'nas.lan').single, contains('self-signed'));
      expect(cert().problems(now, 'nas.lan').single, contains('not issued for "nas.lan"'));
      expect(cert(to: 3).expiresSoon(now), isTrue);
      expect(cert().expiresSoon(now), isFalse);
      expect(CertificateTrust.pinned.accepted, isTrue);
      expect(CertificateTrust.changed.accepted, isFalse);
    });

    test('SHA-256 matches the reference implementation', () {
      expect(sha256Hex('abc'.codeUnits), 'ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad');
    });
  });

  test('connection failures are explained in words', () {
    final dns = describeConnectFailure(
      const SocketException("Failed host lookup: 'nas.lan'"),
      host: 'nas.lan',
      port: 443,
      timeout: const Duration(seconds: 10),
    );
    expect(dns.message, 'The name "nas.lan" could not be found.');
    final refused = describeConnectFailure(
      const SocketException('Connection refused', osError: OSError('Connection refused', 111)),
      host: 'fd00::1',
      port: 22,
      timeout: const Duration(seconds: 10),
    );
    expect(refused.message, 'Could not connect to [fd00::1]:22: Connection refused');
  });

  group('endpoint service', () {
    late TestEnv env;
    late _FakeHttp http;
    late EndpointService service;
    setUp(() {
      env = TestEnv();
      http = _FakeHttp(
        CheckResult(
          at: DateTime(2026),
          target: 'https://nas.lan/',
          outcome: CheckOutcome.ok,
          summary: '200 OK',
          statusCode: 200,
          latency: const Duration(milliseconds: 12),
        ),
      );
      service = EndpointService(repository: env.endpoints, http: http, activity: env.recorder);
    });
    tearDown(() => env.dispose());

    Endpoint nas({String name = 'NAS', String protocol = 'https'}) => Endpoint(
      id: 'nas',
      name: name,
      protocol: protocol,
      host: 'nas.lan',
      options: const HttpEndpointOptions().toJson(),
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

    Future<List<ActivityEvent>> events() => env.activity.query(const ActivityFilter());

    test('refuses an endpoint without a name or with an unknown protocol', () async {
      await expectLater(service.save(nas(name: ' ')), throwsA(isA<AppException>()));
      await expectLater(service.save(nas(protocol: 'ssh')), throwsA(isA<AppException>()));
      expect(await env.endpoints.getAll(), isEmpty);
    });

    test('records adding, changing and deleting', () async {
      await service.save(nas());
      await service.save(nas(name: 'NAS 2'));
      await service.delete(nas(name: 'NAS 2'));
      final actions = (await events()).map((e) => e.action).toList();
      expect(actions, containsAll(['endpoint_added', 'endpoint_updated', 'endpoint_deleted']));
      expect(await env.endpoints.getAll(), isEmpty);
    });

    test('checks with the pinned certificate and records the result', () async {
      final saved = await service.save(nas());
      final pinned = await service.trust(
        saved,
        CertificateInfo(
          subject: '/CN=nas.lan',
          issuer: '/CN=nas.lan',
          notBefore: DateTime(2026),
          notAfter: DateTime(2027),
          sha256: 'ef' * 32,
          trust: CertificateTrust.untrusted,
        ),
      );
      expect(pinned.http.pinnedCertificate, 'ef' * 32);
      expect((await env.endpoints.getById('nas'))!.http.pinnedCertificate, 'ef' * 32);

      final result = await service.check(pinned);
      expect(result.summary, '200 OK');
      expect(http.calls.single, (Uri.parse('https://nas.lan/'), 'ef' * 32));
      expect((await env.endpoints.getById('nas'))!.lastUsedAt, isNotNull);

      final all = await events();
      final trusted = all.firstWhere((e) => e.action == 'certificate_trusted');
      expect(trusted.category, ActivityCategory.security);
      expect(trusted.details['fingerprint'], CertificateInfo.formatFingerprint('ef' * 32));
      final check = all.firstWhere((e) => e.action == 'endpoint_check');
      expect((check.outcome, check.summary), (ActivityOutcome.success, 'Checked "NAS": 200 OK'));

      final forgotten = await service.forgetTrust(pinned);
      expect(forgotten.http.pinnedCertificate, isNull);
      expect(forgotten.options.containsKey('pinnedCertificate'), isFalse);
      expect((await events()).map((e) => e.action), contains('certificate_trust_removed'));
    });

    test('failed and cancelled checks are recorded as such', () async {
      final saved = await service.save(nas());
      http.result = CheckResult(
        at: DateTime(2026),
        target: 'https://nas.lan/',
        outcome: CheckOutcome.failed,
        summary: 'Certificate not trusted',
        failure: AppException(FailureKind.certificate, 'not trusted'),
      );
      await service.check(saved);
      http.result = CheckResult(
        at: DateTime(2026),
        target: 'https://nas.lan/',
        outcome: CheckOutcome.failed,
        summary: 'Check cancelled.',
        failure: AppException(FailureKind.cancelled, 'Check cancelled.'),
      );
      await service.check(saved);
      final outcomes = (await events()).where((e) => e.action == 'endpoint_check').map((e) => e.outcome);
      expect(outcomes, containsAll([ActivityOutcome.failure, ActivityOutcome.cancelled]));
    });
  });

  group('connection checker', () {
    ConnectionProfile profile(String id) => ConnectionProfile(
      id: id,
      name: id,
      host: '$id.lan',
      port: 2222,
      username: 'me',
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );

    test('checks the server directly when there is no jump host', () async {
      final env = TestEnv();
      addTearDown(env.dispose);
      final ssh = _FakeSsh();
      final checker = ConnectionChecker(
        resolveTarget: (p) async => SshTarget(label: p.name, host: p.host, port: p.port, username: p.username),
        activity: env.recorder,
        sshCheck: (_) => ssh,
      );
      await env.connections.upsert(profile('web'));
      final result = await checker.check(profile('web'));
      expect(ssh.calls.single.$1, 'web.lan');
      expect(ssh.calls.single.$2, 2222);
      expect(result.notes, isEmpty);
      final event = (await env.activity.query(const ActivityFilter())).single;
      expect((event.action, event.connectionId, event.outcome), ('reachability_check', 'web', ActivityOutcome.success));
    });

    test('checks the first jump host and says so', () async {
      final ssh = _FakeSsh();
      final checker = ConnectionChecker(
        resolveTarget: (p) async => SshTarget(
          label: p.name,
          host: p.host,
          username: p.username,
          jumpChain: const [
            SshTarget(label: 'bastion', host: 'bastion.example', port: 22, username: 'me'),
            SshTarget(label: 'inner', host: 'inner.lan', username: 'me'),
          ],
        ),
        sshCheck: (_) => ssh,
      );
      final result = await checker.check(profile('db'));
      expect(ssh.calls.single.$1, 'bastion.example');
      expect(result.notes.single, contains('first jump host, bastion (bastion.example:22)'));
      expect(result.notes.single, contains('"db" is reached through it'));
    });

    test('a proxied connection is never checked directly', () async {
      final ssh = _FakeSsh();
      final proxy = NetworkProxy(
        id: 'tor',
        name: 'Tor',
        host: '127.0.0.1',
        port: 9050,
        createdAt: DateTime(2026),
        updatedAt: DateTime(2026),
      );
      for (final target in [
        SshTarget(label: 'hidden', host: 'hidden.example', username: 'me', proxy: proxy),
        SshTarget(
          label: 'hidden',
          host: 'hidden.example',
          username: 'me',
          jumpChain: [SshTarget(label: 'bastion', host: 'bastion.example', username: 'me', proxy: proxy)],
        ),
      ]) {
        final checker = ConnectionChecker(resolveTarget: (_) async => target, sshCheck: (_) => ssh);
        final result = await checker.check(profile('hidden'));
        expect(result.outcome, CheckOutcome.warning);
        expect(result.summary, contains('proxy "Tor"'));
      }
      expect(ssh.calls, isEmpty);
    });

    test('a broken jump chain is reported, not thrown', () async {
      final checker = ConnectionChecker(
        resolveTarget: (_) async => throw AppException(FailureKind.validation, 'Jump host configuration loops back.'),
        sshCheck: (_) => _FakeSsh(),
      );
      final result = await checker.check(profile('loop'));
      expect(result.outcome, CheckOutcome.failed);
      expect(result.summary, contains('loops back'));
    });
  });
}
