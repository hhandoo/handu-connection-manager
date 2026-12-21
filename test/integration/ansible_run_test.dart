@TestOn('!windows')
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/platform/external_tool.dart';
import 'package:handu_link/core/platform/local_process.dart';
import 'package:handu_link/core/utilities/cancellation.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/ansible/ansible_plan.dart';
import 'package:handu_link/features/ansible/ansible_runner.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';
import 'package:path/path.dart' as p;

import '../support/test_env.dart';
import '../support/test_sshd.dart';

/// ansible-playbook on PATH (CI installs ansible-core with pip).
String? _ansible() {
  for (final dir in (Platform.environment['PATH'] ?? '').split(':')) {
    final f = File(p.join(dir, 'ansible-playbook'));
    if (dir.isNotEmpty && f.existsSync()) return f.path;
  }
  return null;
}

void main() {
  final ansible = _ansible();
  final skip = !TestSshd.available
      ? 'OpenSSH server binaries not found'
      : ansible == null
      ? 'ansible-playbook is not installed (pip install ansible-core)'
      : null;

  late TestSshd sshd;
  late TestEnv env;
  late Directory temp;
  late AnsibleRunner runner;
  late ConnectionProfile profile;
  final at = DateTime(2026);

  setUp(() async {
    if (skip != null) return;
    sshd = await TestSshd.start();
    env = TestEnv();
    temp = await Directory.systemTemp.createTemp('ansible-test-');
    final pem = await sshd.createClientKey('ansible_key');
    final key = await env.vault.importKey(label: 'ansible key', privatePem: pem);
    profile = ConnectionProfile(
      id: 'c1',
      name: 'Web 1',
      host: '127.0.0.1',
      port: sshd.port,
      username: sshd.user,
      authMethod: AuthMethod.publicKey,
      keyId: key.id,
      createdAt: at,
      updatedAt: at,
    );
    await env.connections.upsert(profile);
    runner = AnsibleRunner(
      runner: LocalProcessRunner(),
      locator: ExternalToolLocator(overrides: {'ansible-playbook': ansible!}),
      resolver: SshTargetResolver(env.connections, groups: env.groups),
      keys: env.keys,
      knownHosts: env.knownHosts,
      vault: env.vault,
      activity: env.recorder,
      tempRoot: temp,
    );
  });

  tearDown(() async {
    if (skip != null) return;
    await sshd.dispose();
    await env.dispose();
    if (temp.existsSync()) await temp.delete(recursive: true);
  });

  Future<void> trustHostKey() async => env.knownHosts.add(
    KnownHost(
      id: 'k',
      hostPattern: '[127.0.0.1]:${sshd.port}',
      keyType: 'ssh-ed25519',
      fingerprint: await sshd.hostFingerprint(),
      createdAt: at,
    ),
  );

  String fixture(String name) => p.join(Directory.current.path, 'test', 'fixtures', 'ansible', name);

  Future<(AnsibleRunResult, List<String>)> run(
    String playbook, {
    bool checkMode = true,
    CancellationToken? cancel,
    void Function(String line)? seen,
  }) async {
    final plan = await runner.plan([profile], const AppSettings(), checkMode: checkMode);
    expect(plan.hosts, hasLength(1), reason: plan.excluded.map((e) => e.reason).join());
    final lines = <String>[];
    final result = await runner.run(
      plan,
      AnsibleOptions(playbook: fixture(playbook), checkMode: checkMode),
      askPassphrase: (_, {required retry}) async => null,
      onLine: (l) {
        lines.add(l.text);
        seen?.call(l.text);
      },
      cancel: cancel,
    );
    return (result, lines);
  }

  test('a check-mode run reaches the server with a key served by the run agent', () async {
    await trustHostKey();
    final (result, lines) = await run('ping.yml');
    expect(result.error, isNull);
    expect(result.exitCode, 0, reason: lines.join('\n'));
    expect(result.recap.single.host, 'web-1');
    expect(result.recap.single.count('ok'), 1);
    expect(result.recap.single.failed, isFalse);
    // The run folder, its agent socket and its files are gone.
    expect(temp.listSync(), isEmpty);
    final events = await env.activity.query(const ActivityFilter());
    final event = events.singleWhere((e) => e.action == 'ansible_run');
    expect(event.outcome, ActivityOutcome.success);
    expect(event.summary, contains('ping.yml (check mode) on 1 server'));
    // Only a summary is kept: no output, no paths, no addresses.
    expect('${event.summary} ${event.details}', isNot(contains('127.0.0.1')));
    expect('${event.details}', isNot(contains(temp.path)));
  }, skip: skip);

  test('a server whose host key the app does not trust is refused (strict checking)', () async {
    final (result, lines) = await run('ping.yml');
    expect(result.exitCode, isNot(0));
    expect(result.recap.single.count('unreachable'), 1);
    expect(lines.join('\n'), contains('Host key verification failed'));
  }, skip: skip);

  test('a changed host key is refused too', () async {
    await trustHostKey();
    await sshd.rotateHostKey();
    final (result, _) = await run('ping.yml');
    expect(result.recap.single.count('unreachable'), 1);
  }, skip: skip);

  test('a real run (not check mode) works the same way', () async {
    await trustHostKey();
    final (result, lines) = await run('ping.yml', checkMode: false);
    expect(result.ok, isTrue, reason: lines.join('\n'));
  }, skip: skip);

  test(
    'cancel stops ansible-playbook and the programs it started',
    () async {
      await trustHostKey();
      final cancel = CancellationToken();
      final started = Stopwatch()..start();
      final (result, _) = await run(
        'slow.yml',
        // Check mode skips command tasks (ansible-core 2.17 and others), so
        // the sleep would never start.
        checkMode: false,
        cancel: cancel,
        seen: (line) {
          if (line.startsWith('TASK [wait]')) Timer(const Duration(seconds: 2), cancel.cancel);
        },
      );
      expect(result.cancelled, isTrue);
      expect(started.elapsed, lessThan(const Duration(seconds: 40)));
      expect(temp.listSync(), isEmpty);
      final events = await env.activity.query(const ActivityFilter());
      expect(events.singleWhere((e) => e.action == 'ansible_run').outcome, ActivityOutcome.cancelled);
      // No sleep 60 is left running on the server side.
      await Future<void>.delayed(const Duration(seconds: 1));
      final ps = await Process.run('pgrep', ['-f', 'sleep 60']);
      expect('${ps.stdout}'.trim(), isEmpty);
    },
    skip: skip,
    timeout: const Timeout(Duration(minutes: 2)),
  );
}
