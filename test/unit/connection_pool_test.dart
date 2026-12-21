import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/domain/entities/connection_settings.dart';
import 'package:handu_link/domain/entities/network_proxy.dart';
import 'package:handu_link/domain/interfaces/repositories.dart';
import 'package:handu_link/features/credentials/credential_vault.dart';
import 'package:handu_link/features/ssh/connection_manager.dart';
import 'package:handu_link/features/ssh/ssh_connection.dart';
import 'package:handu_link/features/ssh/ssh_connector.dart';
import 'package:handu_link/features/ssh/ssh_interaction.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';

import '../support/test_env.dart';

class _FakeConnection extends Fake implements SshConnection {
  _FakeConnection(this.id, this.target);

  @override
  final String id;
  @override
  final SshTarget target;
  @override
  final DateTime connectedAt = DateTime.now();
  final _closed = Completer<AppException?>();

  @override
  bool get isConnected => !_closed.isCompleted;
  @override
  bool get closedByUser => true;
  @override
  String? get historyId => null;
  @override
  Future<AppException?> get closed => _closed.future;
  @override
  Future<void> close() async {
    if (!_closed.isCompleted) _closed.complete(null);
  }
}

/// Records what it was asked to connect to; [gate] holds connections open.
class _RecordingConnector extends Fake implements SshConnector {
  final targets = <SshTarget>[];
  Completer<void>? gate;

  @override
  Future<SshConnection> connect(
    SshTarget target,
    SshInteraction interaction, {
    ConnectCancellation? cancellation,
    ConnectProgress? onProgress,
  }) async {
    targets.add(target);
    await gate?.future;
    return _FakeConnection('c${targets.length}', target);
  }
}

class _NoHistory extends Fake implements SessionHistoryRepository {
  @override
  Future<void> finish(String id, DateTime endedAt) async {}
}

class _NoConnections extends Fake implements ConnectionRepository {
  @override
  Future<void> recordConnected(String id, DateTime at) async {}
}

/// The pool: a connection is shared only with targets that go the same way
/// with the same security settings, and never when it forwards the agent.
void main() {
  late _RecordingConnector connector;
  late ConnectionManager manager;
  final ui = ScriptedInteraction();
  final now = DateTime(2026);
  final tor = NetworkProxy(id: 'tor', name: 'Tor', host: '127.0.0.1', port: 9050, createdAt: now, updatedAt: now);

  setUp(() {
    connector = _RecordingConnector();
    manager = ConnectionManager(connector: connector, history: _NoHistory(), connections: _NoConnections());
  });
  tearDown(() => manager.dispose());

  const direct = SshTarget(profileId: 'p', label: 'web', host: 'web.example.com', username: 'u');

  test('the same route is shared', () async {
    final a = await manager.shared(direct, ui);
    final b = await manager.shared(direct, ui);
    expect(identical(a, b), isTrue);
    expect(connector.targets, hasLength(1));
  });

  test('a proxy chosen since the connection opened gets a connection of its own', () async {
    final first = await manager.shared(direct, ui);
    final proxied = await manager.shared(direct.copyWith(proxy: () => tor), ui);
    expect(identical(first, proxied), isFalse);
    expect(connector.targets.last.proxy?.id, 'tor');
    expect(manager.existingFor(direct.copyWith(proxy: () => tor)), same(proxied));
    expect(manager.existingFor(direct), same(first));
  });

  test('a different proxy, jump host proxy or agent key is a different route', () async {
    await manager.shared(direct.copyWith(proxy: () => tor), ui);
    await manager.shared(direct.copyWith(proxy: () => tor.copyWith(port: 9150)), ui);
    await manager.shared(direct.copyWith(agentKeyFingerprint: () => 'SHA256:a'), ui);
    final jump = const SshTarget(label: 'j', host: 'j.example.com', username: 'u');
    await manager.shared(direct.copyWith(jumpChain: [jump]), ui);
    await manager.shared(direct.copyWith(jumpChain: [jump.copyWith(proxy: () => tor)]), ui);
    expect(connector.targets, hasLength(5));
  });

  test('concurrent callers share one attempt only for the same route', () async {
    connector.gate = Completer<void>();
    final a = manager.shared(direct, ui);
    final b = manager.shared(direct, ui);
    final c = manager.shared(direct.copyWith(proxy: () => tor), ui);
    connector.gate!.complete();
    final (ca, cb, cc) = await (a, b, c).wait;
    expect(identical(ca, cb), isTrue);
    expect(identical(ca, cc), isFalse);
    expect(connector.targets, hasLength(2));
  });

  test('a terminal with agent forwarding is never shared', () async {
    final forwarding = direct.copyWith(agentForwarding: AgentForwarding.on);
    final terminal = await manager.connect(forwarding, ui);
    expect(connector.targets.single.agentForwarding, AgentForwarding.on);

    // SFTP, forwards and the monitor connect without forwarding, on a
    // connection of their own.
    final sftp = await manager.shared(forwarding, ui);
    expect(identical(sftp, terminal), isFalse);
    expect(connector.targets.last.agentForwarding, AgentForwarding.off);
    expect(manager.existingFor(forwarding), isNull);

    // And those shared connections are reused among themselves.
    expect(identical(await manager.shared(forwarding, ui), sftp), isTrue);
    expect(connector.targets, hasLength(2));
  });

  test('environment variables stay with the terminal that sends them', () async {
    final withEnv = direct.copyWith(
      envVars: [SshEnvVar(const ConnectionEnvVar(id: 'v', name: 'LANG', value: 'C'), SecretScope.connection('p'))],
    );
    final terminal = await manager.connect(withEnv, ui);
    final shared = await manager.shared(withEnv, ui);
    expect(identical(shared, terminal), isFalse);
    expect(connector.targets.last.envVars, isEmpty);
    // A plain terminal's connection is reused for SFTP as before.
    final plain = await manager.connect(direct, ui);
    expect(identical(await manager.shared(withEnv, ui), shared), isTrue);
    expect(manager.existingFor(direct), anyOf(same(plain), same(shared)));
  });
}
