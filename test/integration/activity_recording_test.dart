@Tags(['integration'])
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_connection_manager/core/errors/app_exception.dart';
import 'package:handu_connection_manager/domain/entities/entities.dart';
import 'package:handu_connection_manager/features/activity/activity_recorder.dart';
import 'package:handu_connection_manager/features/port_forwarding/forwarding_service.dart';
import 'package:handu_connection_manager/features/sftp/transfer_queue.dart';
import 'package:handu_connection_manager/features/ssh/ssh_target.dart';
import 'package:path/path.dart' as p;

import '../support/test_env.dart';
import '../support/test_sshd.dart';

/// Real operations against a real sshd end up in the activity history, with
/// no secret in it.
void main() {
  if (!TestSshd.available) {
    test(
      'activity recording tests',
      () {},
      skip: 'OpenSSH server binaries not found (set SSHD_ROOT or run tool/setup_test_sshd.sh)',
    );
    return;
  }

  late TestSshd sshd;
  late TestEnv env;
  late String keyId;
  final at = DateTime(2026, 1, 2);

  SshTarget target({int? port, AuthMethod auth = AuthMethod.publicKey}) => SshTarget(
    profileId: 'srv',
    label: 'test server',
    host: '127.0.0.1',
    port: port ?? sshd.port,
    username: sshd.user,
    authMethod: auth,
    keyId: auth == AuthMethod.publicKey ? keyId : null,
    connectTimeout: const Duration(seconds: 10),
    keepAlive: null,
  );

  Future<List<ActivityEvent>> events() async =>
      (await env.activity.query(const ActivityFilter())).reversed.toList(); // oldest first

  Future<void> until(Future<bool> Function() check, String what) async {
    for (var i = 0; i < 200; i++) {
      if (await check()) return;
      await Future<void>.delayed(const Duration(milliseconds: 25));
    }
    fail('Timed out waiting for $what');
  }

  setUpAll(() async => sshd = await TestSshd.start());
  tearDownAll(() async => sshd.dispose());

  setUp(() async {
    env = TestEnv();
    await env.connections.upsert(
      ConnectionProfile(
        id: 'srv',
        name: 'test server',
        host: '127.0.0.1',
        username: sshd.user,
        createdAt: at,
        updatedAt: at,
      ),
    );
    final pem = await sshd.createClientKey('client_${DateTime.now().microsecondsSinceEpoch}');
    keyId = (await env.vault.importKey(label: 'test key', privatePem: pem, passphrase: '')).id;
  });

  tearDown(() async => env.dispose());

  test('a new host key, a connection and its end are recorded', () async {
    final conn = await env.manager.connect(target(), ScriptedInteraction());
    await env.manager.disconnect(conn.id);
    await until(() async => (await events()).any((e) => e.action == 'disconnect'), 'the disconnect event');

    final list = await events();
    expect(
      list.map((e) => e.action),
      containsAllInOrder(['key_imported', 'host_key_trusted', 'connect', 'disconnect']),
    );
    final trusted = list.firstWhere((e) => e.action == 'host_key_trusted');
    expect(trusted.category, ActivityCategory.security);
    expect(trusted.details['fingerprint'], await sshd.hostFingerprint());
    final connect = list.firstWhere((e) => e.action == 'connect');
    expect(connect.outcome, ActivityOutcome.success);
    expect(connect.connectionId, 'srv');
    expect(connect.target, '${sshd.user}@127.0.0.1:${sshd.port}');
    expect(connect.duration, isNotNull);
    final end = list.firstWhere((e) => e.action == 'disconnect');
    expect(end.outcome, ActivityOutcome.info);
  });

  test('failed connections and failed logins are recorded as failures', () async {
    final closed = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final port = closed.port;
    await closed.close();
    await expectLater(env.manager.connect(target(port: port), ScriptedInteraction()), throwsA(isA<AppException>()));

    // This sshd cannot check passwords, so every password is wrong.
    final ui = ScriptedInteraction(passwords: ['first-wrong-password', 'second', 'third']);
    await expectLater(
      env.manager.connect(target(auth: AuthMethod.password), ui),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.authentication)),
    );

    final list = await events();
    final failed = list.firstWhere((e) => e.action == 'connect_failed');
    expect(failed.outcome, ActivityOutcome.failure);
    expect(failed.category, ActivityCategory.connection);
    final auth = list.firstWhere((e) => e.action == 'authentication_failed');
    expect(auth.category, ActivityCategory.authentication);
    expect(auth.connectionId, 'srv');
    for (final e in list) {
      expect('${e.summary} ${e.target} ${e.details}', isNot(contains('first-wrong-password')));
    }
  });

  test('uploads, downloads and forwards are recorded', () async {
    // Held like a terminal holds it: a connection closes when its last user
    // lets go.
    final conn = await env.manager.connect(target(), ScriptedInteraction())
      ..retain();
    final local = await Directory.systemTemp.createTemp('handu-activity-');
    addTearDown(() => local.delete(recursive: true));
    final source = File(p.join(local.path, 'notes.txt'))..writeAsStringSync('hello');
    final remote = p.join(sshd.dir.path, 'uploaded.txt');

    final queue = TransferQueue(activity: env.recorder);
    final up = queue.enqueue(
      direction: TransferDirection.upload,
      localPath: source.path,
      remotePath: remote,
      isDirectory: false,
      connection: conn,
    );
    await until(() async => !up.isActive, 'the upload');
    final down = queue.enqueue(
      direction: TransferDirection.download,
      localPath: p.join(local.path, 'back.txt'),
      remotePath: remote,
      isDirectory: false,
      connection: conn,
    );
    await until(() async => !down.isActive, 'the download');
    expect(up.status, TransferStatus.completed);
    expect(down.status, TransferStatus.completed);

    final free = await ServerSocket.bind(InternetAddress.loopbackIPv4, 0);
    final bindPort = free.port;
    await free.close();
    final forwards = ForwardingService(activity: env.recorder);
    final rule = PortForwardRule(
      id: 'fwd',
      connectionId: 'srv',
      name: 'to sshd',
      type: ForwardType.local,
      bindHost: '127.0.0.1',
      bindPort: bindPort,
      targetHost: '127.0.0.1',
      targetPort: sshd.port,
      createdAt: at,
    );
    await forwards.start(rule, conn);
    await forwards.stop('fwd');
    await until(
      () async => (await events()).any((e) => e.action == 'forward_stopped') && (await events()).length >= 6,
      'the forward events',
    );

    final list = await events();
    final upload = list.firstWhere((e) => e.action == 'upload');
    expect(upload.category, ActivityCategory.transfer);
    expect(upload.outcome, ActivityOutcome.success);
    expect(upload.target, remote);
    expect(upload.details['bytes'], '5');
    expect(upload.connectionId, 'srv');
    expect(list.firstWhere((e) => e.action == 'download').summary, 'Downloaded uploaded.txt from test server');
    expect(list.map((e) => e.action), containsAllInOrder(['forward_started', 'forward_stopped']));
    expect(list.firstWhere((e) => e.action == 'forward_started').category, ActivityCategory.tunnel);
    forwards.dispose();
    queue.dispose();
    await env.manager.disconnect(conn.id);
  });

  test('nothing is recorded while recording is turned off', () async {
    // A recorder that follows the setting, as the app's does.
    final silent = TransferQueue(activity: ActivityRecorder(env.activity, enabled: () => false));
    final conn = await env.manager.connect(target(), ScriptedInteraction())
      ..retain();
    final local = await Directory.systemTemp.createTemp('handu-activity-');
    addTearDown(() => local.delete(recursive: true));
    final source = File(p.join(local.path, 'quiet.txt'))..writeAsStringSync('x');
    final before = (await events()).length;
    final task = silent.enqueue(
      direction: TransferDirection.upload,
      localPath: source.path,
      remotePath: p.join(sshd.dir.path, 'quiet.txt'),
      isDirectory: false,
      connection: conn,
    );
    await until(() async => !task.isActive, 'the upload');
    await Future<void>.delayed(const Duration(milliseconds: 100));
    expect((await events()).length, before, reason: 'the upload was not recorded');
    silent.dispose();
    await env.manager.disconnect(conn.id);
  });
}
