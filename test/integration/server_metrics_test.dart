@Tags(['integration'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_connection_manager/core/errors/app_exception.dart';
import 'package:handu_connection_manager/domain/entities/entities.dart';
import 'package:handu_connection_manager/domain/services/server_readings.dart';
import 'package:handu_connection_manager/features/remote/ssh_command_runner.dart';
import 'package:handu_connection_manager/features/server_monitoring/metrics_collector.dart';
import 'package:handu_connection_manager/features/ssh/ssh_connection.dart';
import 'package:handu_connection_manager/features/ssh/ssh_target.dart';

import '../support/test_env.dart';
import '../support/test_sshd.dart';

void main() {
  if (!TestSshd.available) {
    test(
      'server metrics tests',
      () {},
      skip: 'OpenSSH server binaries not found (set SSHD_ROOT or run tool/setup_test_sshd.sh)',
    );
    return;
  }

  late TestSshd sshd;
  late TestEnv env;
  late SshConnection conn;

  setUpAll(() async => sshd = await TestSshd.start());
  tearDownAll(() async => sshd.dispose());

  setUp(() async {
    env = TestEnv();
    final pem = await sshd.createClientKey('client_${DateTime.now().microsecondsSinceEpoch}');
    final keyId = (await env.vault.importKey(label: 'test key', privatePem: pem)).id;
    conn = await env.connector.connect(
      SshTarget(
        label: 'test',
        host: '127.0.0.1',
        port: sshd.port,
        username: sshd.user,
        authMethod: AuthMethod.publicKey,
        keyId: keyId,
        connectTimeout: const Duration(seconds: 10),
        keepAlive: null,
      ),
      ScriptedInteraction(),
    );
  });

  tearDown(() async {
    await conn.close();
    await env.dispose();
  });

  ShellMetricsCollector collector({ExecutionPolicy policy = ExecutionPolicy.readOnly}) =>
      ShellMetricsCollector(runner: SshCommandRunner(conn), server: 'test', policy: () async => policy);

  test('reads what the server is over SSH', () async {
    final facts = await collector().facts();
    ensureSupported(facts, 'test');
    expect(facts.isLinux, isTrue);
    expect(facts.hostname, isNotEmpty);
    expect(facts.cpuCount, greaterThan(0));
    expect(facts.pageSize, greaterThan(0));
    expect(facts.clockTicks, greaterThan(0));
    expect(facts.users.values, contains(sshd.user));
    expect(facts.systemLabel, isNotEmpty);
  });

  test('two snapshots over SSH give usage and rates, with nothing missing', () async {
    final c = collector();
    final facts = await c.facts();
    final all = ProbeSection.values.toSet();
    final first = await c.snapshot(all);
    expect(first.problems, isEmpty);
    expect(first.uptime, greaterThan(Duration.zero));
    expect(first.memory!.total, greaterThan(0));
    expect(first.load, isNotNull);
    expect(first.filesystems.map((f) => f.mountPoint), contains('/'));
    expect(first.network.map((n) => n.name), contains('lo'));
    expect(first.processes!.map((p) => p.name), contains('sshd'));

    final second = await c.snapshot(all);
    final reading = ServerReadings.between(first, second, facts);
    expect(reading.restarted, isFalse);
    expect(reading.cpuPercent, inInclusiveRange(0, 100));
    expect(reading.rxPerSecond, isNotNull);
    expect(reading.processes!.where((p) => p.cpuPercent != null), isNotEmpty);
    expect(reading.processes!.where((p) => p.user == sshd.user), isNotEmpty);
  });

  test('a snapshot of a few sections reads only those', () async {
    final s = await collector().snapshot({ProbeSection.memory, ProbeSection.load});
    expect(s.problems, isEmpty);
    expect((s.memory != null, s.load != null), (true, true));
    expect((s.cpu, s.processes), (null, null));
    expect(s.filesystems, isEmpty);
    expect(s.network, isEmpty);
  });

  test('nothing runs when commands from the app are off for the server', () async {
    await expectLater(
      collector(policy: ExecutionPolicy.off).snapshot(ProbeSection.values.toSet()),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.notAllowed)),
    );
  });
}
