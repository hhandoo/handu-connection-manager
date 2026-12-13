@Tags(['integration'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_connection_manager/core/errors/app_exception.dart';
import 'package:handu_connection_manager/domain/entities/entities.dart';
import 'package:handu_connection_manager/features/remote/remote_access.dart';
import 'package:handu_connection_manager/features/server_monitoring/server_monitor.dart';
import 'package:handu_connection_manager/features/ssh/ssh_target.dart';

import '../support/test_env.dart';
import '../support/test_sshd.dart';

void main() {
  if (!TestSshd.available) {
    test(
      'server monitor tests',
      () {},
      skip: 'OpenSSH server binaries not found (set SSHD_ROOT or run tool/setup_test_sshd.sh)',
    );
    return;
  }

  late TestSshd sshd;
  setUpAll(() async => sshd = await TestSshd.start());
  tearDownAll(() async => sshd.dispose());

  Future<void> until(bool Function() condition, String what) async {
    final deadline = DateTime.now().add(const Duration(seconds: 40));
    while (!condition()) {
      if (DateTime.now().isAfter(deadline)) fail('Timed out waiting for $what');
      await Future<void>.delayed(const Duration(milliseconds: 100));
    }
  }

  test('monitors a real server, stops when its policy is turned off, and saves its history', () async {
    final env = TestEnv();
    addTearDown(env.dispose);
    final pem = await sshd.createClientKey('monitor_${DateTime.now().microsecondsSinceEpoch}');
    final keyId = (await env.vault.importKey(label: 'monitor key', privatePem: pem)).id;
    final now = DateTime.now();
    final profile = ConnectionProfile(
      id: 'srv',
      name: 'Local sshd',
      host: '127.0.0.1',
      port: sshd.port,
      username: sshd.user,
      authMethod: AuthMethod.publicKey,
      keyId: keyId,
      executionPolicy: ExecutionPolicy.readOnly,
      createdAt: now,
      updatedAt: now,
    );
    await env.connections.upsert(profile);
    final access = RemoteAccess(
      manager: env.manager,
      resolveTarget: (p) async => SshTarget(
        profileId: p.id,
        label: p.name,
        host: p.host,
        port: p.port,
        username: p.username,
        authMethod: AuthMethod.publicKey,
        keyId: keyId,
        connectTimeout: const Duration(seconds: 10),
        keepAlive: null,
      ),
      interaction: ScriptedInteraction(),
      sessionSecrets: env.session,
    );
    final monitor = ServerMonitor(
      connectionId: profile.id,
      loadProfile: () => env.connections.getById(profile.id),
      source: SshMonitorSource(access: access, connections: env.connections),
      history: env.metrics,
      interval: const Duration(seconds: 2),
    );
    addTearDown(monitor.dispose);
    monitor
      ..processes = true
      ..start();

    await until(() => monitor.state.latest?.cpuPercent != null, 'a second reading with rates');
    final s = monitor.state;
    expect(s.phase, MonitorPhase.live);
    expect(s.facts!.isLinux, isTrue);
    expect(s.latest!.memory!.total, greaterThan(0));
    expect(s.latest!.filesystems, isNotEmpty);
    expect(s.latest!.processes!.map((p) => p.process.name), contains('sshd'));
    expect(s.recent.length, greaterThanOrEqualTo(2));
    expect(env.manager.active, hasLength(1), reason: 'one connection for all polls');

    // Turned off while running: the next poll is refused and the
    // connection let go.
    await env.connections.upsert(profile.copyWith(executionPolicy: ExecutionPolicy.off));
    await until(() => monitor.state.phase == MonitorPhase.notAllowed, 'the monitor to stop');
    expect(monitor.state.error?.kind, FailureKind.notAllowed);
    await until(() => env.manager.active.isEmpty, 'the connection to close');

    // The minute in progress was saved when it stopped.
    final saved = await env.metrics.range(profile.id, now.subtract(const Duration(minutes: 1)), DateTime.now());
    expect(saved, isNotEmpty);
    expect(saved.last.memoryTotal, s.latest!.memory!.total);
    expect(saved.last.extra['filesystems'], isNotEmpty);
  });
}
