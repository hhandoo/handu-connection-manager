@Tags(['integration'])
library;

import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/domain/protocols/check_result.dart';
import 'package:handu_link/features/endpoints/endpoint_service.dart';
import 'package:handu_link/features/protocols/http_check.dart';
import 'package:handu_link/features/protocols/telnet_check.dart';
import 'package:handu_link/features/ssh/ssh_connector.dart' show ConnectCancellation, ConnectProgress;
import 'package:handu_link/features/ssh/ssh_target.dart';
import 'package:handu_link/features/terminal/backends/endpoint_backends.dart';
import 'package:handu_link/features/terminal/backends/telnet/telnet_backend.dart';
import 'package:handu_link/features/terminal/backends/telnet/telnet_route.dart';
import 'package:handu_link/features/terminal/backends/terminal_backend.dart';

import '../support/fake_telnet_server.dart';
import '../support/test_env.dart';
import '../support/test_sshd.dart';

/// Collects a backend's output and waits for text in it.
class _Screen {
  _Screen(TerminalBackend backend) {
    _sub = backend.output.listen((t) {
      text.write(t);
      _changed.add(null);
    });
  }
  final text = StringBuffer();
  final _changed = StreamController<void>.broadcast();
  late final StreamSubscription<String> _sub;

  Future<void> waitFor(String s, {Duration timeout = const Duration(seconds: 10)}) async {
    final deadline = DateTime.now().add(timeout);
    while (!text.toString().contains(s)) {
      final left = deadline.difference(DateTime.now());
      if (left.isNegative) fail('"$s" did not appear; the screen has: ${text.toString()}');
      await _changed.stream.first.timeout(left, onTimeout: () {});
    }
  }

  Future<void> cancel() => _sub.cancel();
}

Future<void> _until(bool Function() ok, {Duration timeout = const Duration(seconds: 10)}) async {
  final deadline = DateTime.now().add(timeout);
  while (!ok()) {
    if (DateTime.now().isAfter(deadline)) fail('timed out');
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

/// A route whose line opens only when the test says so.
class _SlowRoute implements TelnetRoute {
  _SlowRoute(this.inner);
  final DirectTelnetRoute inner;
  final release = Completer<void>();
  bool aborted = false;
  bool closed = false;

  @override
  String get address => inner.address;
  @override
  String? get notice => null;
  @override
  void abort() => aborted = true;
  @override
  Future<TelnetLink> open({ConnectProgress? onProgress, ConnectCancellation? cancel}) async {
    await release.future;
    return _Tracked(await inner.open(), this);
  }
}

class _Tracked implements TelnetLink {
  _Tracked(this.inner, this.route);
  final TelnetLink inner;
  final _SlowRoute route;
  @override
  Stream<Uint8List> get input => inner.input;
  @override
  void add(List<int> bytes) => inner.add(bytes);
  @override
  Future<bool> wasLost() => inner.wasLost();
  @override
  Future<void> close() {
    route.closed = true;
    return inner.close();
  }
}

Endpoint _endpoint(int port, {TelnetEndpointOptions options = const TelnetEndpointOptions(), String? via}) => Endpoint(
  id: 'tn',
  name: 'Switch',
  protocol: 'telnet',
  host: '127.0.0.1',
  port: port,
  viaConnectionId: via,
  options: options.toJson(),
  createdAt: DateTime(2026),
  updatedAt: DateTime(2026),
);

void main() {
  late FakeTelnetServer server;

  setUp(() async => server = await FakeTelnetServer.start());
  tearDown(() => server.close());

  test('negotiates, reports the window size and type, logs in by hand and ends when the server closes', () async {
    final backend = TelnetBackend(
      route: DirectTelnetRoute('127.0.0.1', server.port),
      options: const TelnetEndpointOptions(),
    );
    expect([backend.encrypted, backend.supportsSplit, backend.supportsFiles], [false, true, false]);
    await backend.open(size: () => (100, 30));
    final screen = _Screen(backend);
    await screen.waitFor('login: ');
    await _until(() => server.windowSizes.isNotEmpty && server.terminalTypes.isNotEmpty);
    expect(server.windowSizes.first, (100, 30));
    expect(server.terminalTypes.first, 'XTERM-256COLOR');
    // The server echoes, so nothing is echoed here.
    await _until(() => backend.codec.serverEchoes);
    expect(backend.echoesLocally, isFalse);
    expect(server.negotiations, containsAll([(Telnet.will, Telnet.terminalType), (Telnet.will, Telnet.naws)]));
    expect(server.negotiations, contains((Telnet.doo, Telnet.echo)));

    backend.write('admin\r');
    await screen.waitFor('Password: ');
    backend.write('pa\u00ffss\r');
    await screen.waitFor(r'$ ');
    expect(server.user, 'admin');
    expect(server.password, 'paÿss', reason: 'a 0xFF in UTF-8 never appears; the text arrives whole');

    backend.resize(120, 40, 0, 0);
    await _until(() => server.windowSizes.contains((120, 40)));

    backend.write('echo hello\r');
    await screen.waitFor('hello\r\n');
    backend.write('exit\r');
    final end = await backend.done.timeout(const Duration(seconds: 10));
    expect(end, isA<Exited>().having((e) => e.detail, 'detail', 'closed by the other end'));
    await screen.cancel();
    await backend.close();
  });

  test('local echo on shows typed text; the Enter key setting is what the server gets', () async {
    final backend = TelnetBackend(
      route: DirectTelnetRoute('127.0.0.1', server.port),
      options: const TelnetEndpointOptions(localEcho: LocalEcho.on, enterKey: EnterKey.lf),
    );
    await backend.open(size: () => (80, 24));
    final screen = _Screen(backend);
    await screen.waitFor('login: ');
    backend.write('root\r');
    await screen.waitFor('root\r\n');
    await screen.waitFor('Password: ');
    expect(server.user, 'root');
    await screen.cancel();
    await backend.close();
  });

  test('a refused port fails with a message; close while connecting cancels', () async {
    final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final closedPort = probe.port;
    await probe.close();
    final backend = TelnetBackend(
      route: DirectTelnetRoute('127.0.0.1', closedPort),
      options: const TelnetEndpointOptions(),
    );
    await expectLater(
      backend.open(size: () => (80, 24)),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.network)),
    );

    // Aborted before it starts: cancelled, nothing is contacted.
    final aborted = DirectTelnetRoute('127.0.0.1', server.port)..abort();
    await expectLater(
      aborted.open(),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.cancelled)),
    );

    // Closed while the line opens: the line that arrives is closed at once.
    final route = _SlowRoute(DirectTelnetRoute('127.0.0.1', server.port));
    final slow = TelnetBackend(route: route, options: const TelnetEndpointOptions());
    final opening = slow.open(size: () => (80, 24));
    await slow.close();
    expect(route.aborted, isTrue);
    route.release.complete();
    await opening;
    await _until(() => route.closed);
    expect(() => slow.write('x'), returnsNormally);
  });

  test('a line whose SSH connection was deleted is refused, never opened directly', () async {
    final backends = EndpointBackends(
      serial: null,
      sshName: (_) => null,
      sshConnect: (_, _, _) => throw StateError('not called'),
    );
    final orphan = _endpoint(server.port, options: const TelnetEndpointOptions(throughSsh: true));
    final route = backends.telnetRoute(orphan);
    expect(route, isA<MissingSshTelnetRoute>());
    final backend = backends(orphan)!;
    await expectLater(
      backend.open(size: () => (80, 24)),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.notFound)),
    );
    expect(server.negotiations, isEmpty, reason: 'the device was never contacted');
    expect(backends.telnetRoute(_endpoint(server.port)), isA<DirectTelnetRoute>());
    expect(backends(_endpoint(1).copyWith(protocol: 'https')), isNull);
  });

  test('the check reads the first bytes without answering them, and fails clearly', () async {
    final result = await TelnetCheck().run('127.0.0.1', server.port);
    expect(result.outcome, CheckOutcome.ok);
    expect(result.summary, 'login:');
    expect(result.notes, contains('It asked to negotiate Telnet options.'));
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect(server.negotiations, isEmpty, reason: 'nothing is agreed by a check');

    final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final closedPort = probe.port;
    await probe.close();
    final failed = await TelnetCheck().run('127.0.0.1', closedPort);
    expect(failed.outcome, CheckOutcome.failed);
    expect(failed.failure?.kind, FailureKind.network);
  });

  test('the endpoint service checks Telnet directly, but not a line through SSH', () async {
    final env = TestEnv();
    addTearDown(env.dispose);
    final service = EndpointService(repository: env.endpoints, http: HttpCheck(), activity: env.recorder);
    final direct = await service.save(_endpoint(server.port));
    final result = await service.check(direct);
    expect(result.outcome, CheckOutcome.ok);
    final through = _endpoint(
      server.port,
      options: const TelnetEndpointOptions(throughSsh: true),
    ).copyWith(viaConnectionId: () => null);
    final skipped = await service.check(through);
    expect(skipped.outcome, CheckOutcome.warning);
    expect(skipped.summary, contains('Not checked'));
    expect(EndpointService.validate(through), contains('Choose the SSH connection to go through.'));
    expect(EndpointService.validate(direct.copyWith(host: 'bad host')), isNotEmpty);
    expect(EndpointService.validate(direct.copyWith(port: () => 70000)), contains(contains('between 1 and 65535')));
  });

  group('through SSH', () {
    if (!TestSshd.available) {
      test('Telnet through SSH', () {}, skip: 'OpenSSH server binaries not found');
      return;
    }
    late TestSshd sshd;
    late TestEnv env;
    late String keyId;

    setUpAll(() async => sshd = await TestSshd.start());
    tearDownAll(() => sshd.dispose());
    setUp(() async {
      env = TestEnv();
      final pem = await sshd.createClientKey('telnet_${DateTime.now().microsecondsSinceEpoch}');
      keyId = (await env.vault.importKey(label: 'k', privatePem: pem)).id;
    });
    tearDown(() async {
      await env.manager.disconnectAll();
      await env.dispose();
    });

    test('the SSH server opens the line; the connection is let go of at the end', () async {
      final target = SshTarget(
        profileId: 'p',
        label: 'bastion',
        host: '127.0.0.1',
        port: sshd.port,
        username: sshd.user,
        authMethod: AuthMethod.publicKey,
        keyId: keyId,
        keepAlive: null,
      );
      final backends = EndpointBackends(
        serial: null,
        sshName: (id) => id == 'p' ? 'bastion' : null,
        sshConnect: (id, onProgress, cancel) =>
            env.manager.connect(target, ScriptedInteraction(), cancellation: cancel, onProgress: onProgress),
      );
      final endpoint = _endpoint(server.port, via: 'p', options: const TelnetEndpointOptions(throughSsh: true));
      expect(backends.telnetRoute(endpoint), isA<SshTelnetRoute>());
      final backend = backends(endpoint)!;
      final notices = <String>[];
      await backend.open(size: () => (90, 25), onNotice: notices.add);
      expect(notices.single, contains('"bastion"'));
      final screen = _Screen(backend);
      await screen.waitFor('login: ');
      await _until(() => server.windowSizes.contains((90, 25)));
      backend.write('ops\r');
      await screen.waitFor('Password: ');
      expect(server.user, 'ops');
      final conn = env.manager.active.single;
      expect(conn.users, 1);
      await screen.cancel();
      await backend.close();
      expect(conn.users, 0);
    });

    test('a device the SSH server cannot reach fails with a hint', () async {
      final target = SshTarget(
        label: 'bastion',
        host: '127.0.0.1',
        port: sshd.port,
        username: sshd.user,
        authMethod: AuthMethod.publicKey,
        keyId: keyId,
        keepAlive: null,
      );
      final probe = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
      final closedPort = probe.port;
      await probe.close();
      final route = SshTelnetRoute(
        host: '127.0.0.1',
        port: closedPort,
        viaName: 'bastion',
        connect: (onProgress, cancel) => env.manager.connect(target, ScriptedInteraction()),
      );
      await expectLater(
        route.open(),
        throwsA(isA<AppException>().having((e) => e.hint, 'hint', contains('TCP forwarding'))),
      );
      expect(env.manager.active.single.users, 0, reason: 'the failed line let go of its share');
    });
  });
}
