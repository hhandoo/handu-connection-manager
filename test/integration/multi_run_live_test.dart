@Tags(['integration'])
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/domain/entities/activity_event.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/remote/remote_access.dart';
import 'package:handu_link/features/snippets/multi_run/multi_run_service.dart';
import 'package:handu_link/features/ssh/ssh_target.dart';

import '../support/test_env.dart';
import '../support/test_sshd.dart';

void main() {
  if (!TestSshd.available) {
    test('multi-run live tests', () {}, skip: 'OpenSSH server binaries not found');
    return;
  }

  late TestSshd sshd;
  late TestEnv env;
  late String keyId;
  final at = DateTime(2026, 5, 1);

  setUpAll(() async => sshd = await TestSshd.start());
  tearDownAll(() => sshd.dispose());

  setUp(() async {
    env = TestEnv();
    final pem = await sshd.createClientKey('client_${DateTime.now().microsecondsSinceEpoch}');
    keyId = (await env.vault.importKey(label: 'test key', privatePem: pem)).id;
  });
  tearDown(() => env.dispose());

  ConnectionProfile profile(String id, String name, {ExecutionPolicy policy = ExecutionPolicy.approval}) =>
      ConnectionProfile(
        id: id,
        name: name,
        host: '127.0.0.1',
        port: sshd.port,
        username: sshd.user,
        authMethod: AuthMethod.publicKey,
        keyId: keyId,
        executionPolicy: policy,
        createdAt: at,
        updatedAt: at,
      );

  MultiRunService service(List<ConnectionProfile> profiles, String command) {
    final access = RemoteAccess(
      manager: env.manager,
      resolveTarget: (p) async => SshTarget(
        profileId: p.id,
        label: p.name,
        host: p.host,
        port: p.port,
        username: p.username,
        authMethod: AuthMethod.publicKey,
        keyId: p.keyId,
        connectTimeout: const Duration(seconds: 10),
        keepAlive: null,
      ),
      interaction: ScriptedInteraction(),
      sessionSecrets: env.session,
    );
    return MultiRunService(
      snippetName: 'Names',
      template: command,
      profiles: profiles,
      activity: env.recorder,
      loadProfile: env.connections.getById,
      connect: (p) async {
        final lease = await access.lease(p);
        return MultiRunLink(lease.runner, lease.release);
      },
    );
  }

  test('two servers run `echo {{@name}}; exit 3`, each with its own name, recorded in the activity log', () async {
    final a = profile('a', 'web one');
    final b = profile('b', "db 'two'");
    await env.connections.upsert(a);
    await env.connections.upsert(b);
    final s = service([a, b], 'echo {{@name}}; exit 3');
    await s.start(approved: true);
    expect(s.targets.map((t) => t.status), [MultiRunStatus.failed, MultiRunStatus.failed]);
    expect(s.targets.map((t) => t.exitCode), [3, 3]);
    expect(s.targets.map((t) => t.output.trim()), ['web one', "db 'two'"]);
    expect(s.summary, '2 failed');
    final events = (await env.activity.watch(const ActivityFilter()).first)
        .where((e) => e.action == 'snippet.multiRun')
        .toList();
    expect(events, hasLength(2));
    expect(events.map((e) => e.details['exitCode']).toSet(), {'3'});
    // Every lease was released: no connection left open.
    expect(env.manager.active.where((c) => c.users > 0), isEmpty);
  });

  test('a server whose policy is off is not contacted', () async {
    final a = profile('a', 'allowed');
    final b = profile('b', 'locked', policy: ExecutionPolicy.off);
    await env.connections.upsert(a);
    await env.connections.upsert(b);
    final s = service([a, b], 'echo hi');
    await s.start(approved: true);
    expect(s.targets.map((t) => t.status), [MultiRunStatus.succeeded, MultiRunStatus.refused]);
    expect(s.targets.first.output.trim(), 'hi');
  });
}
