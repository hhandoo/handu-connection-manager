@Tags(['integration'])
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:handu_connection_manager/core/errors/app_exception.dart';
import 'package:handu_connection_manager/core/utilities/cancellation.dart';
import 'package:handu_connection_manager/domain/entities/entities.dart';
import 'package:handu_connection_manager/features/jobs/job_engine.dart';
import 'package:handu_connection_manager/features/jobs/run_command_job.dart';
import 'package:handu_connection_manager/features/remote/command_runner.dart';
import 'package:handu_connection_manager/features/remote/local_process_runner.dart';
import 'package:handu_connection_manager/features/remote/remote_access.dart';
import 'package:handu_connection_manager/features/remote/ssh_command_runner.dart';
import 'package:handu_connection_manager/features/ssh/ssh_connection.dart';
import 'package:handu_connection_manager/features/ssh/ssh_target.dart';

import '../support/test_env.dart';
import '../support/test_sshd.dart';

/// A stand-in for sudo on the test server. It behaves as configured in
/// `mode` next to it: `nopasswd` runs the command, `password` wants the
/// password in `password` (the way sudo does: `-n` fails, `-S` reads it
/// after printing the `-p` prompt and says "Sorry, try again." when it is
/// wrong), `denied` is a user outside sudoers, `missing` is no sudo at all.
/// Every invocation's arguments are appended to `calls`.
const _fakeSudo = r'''#!/bin/sh
dir=$(dirname "$0")
mode=$(cat "$dir/mode")
printf '%s\n' "$*" >> "$dir/calls"
nonint=0
prompt='Password: '
while [ $# -gt 0 ]; do
  case "$1" in
    -n) nonint=1; shift ;;
    -S) shift ;;
    -p) prompt=$2; shift 2 ;;
    --) shift; break ;;
    *) break ;;
  esac
done
case "$mode" in
  missing) echo "sh: 1: sudo: not found" >&2; exit 127 ;;
  denied) echo "$(id -un) is not in the sudoers file." >&2; exit 1 ;;
  nopasswd) exec "$@" ;;
esac
if [ "$nonint" = 1 ]; then
  echo "sudo: a password is required" >&2
  exit 1
fi
expected=$(cat "$dir/password")
tries=0
while [ "$tries" -lt 3 ]; do
  printf '%s' "$prompt" >&2
  IFS= read -r answer || exit 1
  if [ "$answer" = "$expected" ]; then
    exec "$@"
  fi
  echo "Sorry, try again." >&2
  tries=$((tries + 1))
done
echo "sudo: 3 incorrect password attempts" >&2
exit 1
''';

void main() {
  if (!TestSshd.available) {
    test(
      'remote execution tests',
      () {},
      skip: 'OpenSSH server binaries not found (set SSHD_ROOT or run tool/setup_test_sshd.sh)',
    );
    return;
  }

  late Directory fakeBin;
  late TestSshd sshd;
  late TestEnv env;
  late SshConnection conn;
  late String keyId;

  void sudoMode(String mode, {String password = 'sudo-pass'}) {
    File(p.join(fakeBin.path, 'mode')).writeAsStringSync(mode);
    File(p.join(fakeBin.path, 'password')).writeAsStringSync(password);
    final calls = File(p.join(fakeBin.path, 'calls'));
    if (calls.existsSync()) calls.deleteSync();
  }

  List<String> sudoCalls() {
    final calls = File(p.join(fakeBin.path, 'calls'));
    return calls.existsSync() ? calls.readAsLinesSync() : const [];
  }

  SshTarget target({String? profileId}) => SshTarget(
    profileId: profileId,
    label: 'test',
    host: '127.0.0.1',
    port: sshd.port,
    username: sshd.user,
    authMethod: AuthMethod.publicKey,
    keyId: keyId,
    connectTimeout: const Duration(seconds: 10),
    keepAlive: null,
  );

  setUpAll(() async {
    fakeBin = await Directory.systemTemp.createTemp('handu-fakebin-');
    final sudo = File(p.join(fakeBin.path, 'sudo'));
    await sudo.writeAsString(_fakeSudo);
    await Process.run('chmod', ['755', sudo.path]);
    sudoMode('nopasswd');
    sshd = await TestSshd.start(extraConfig: ['SetEnv PATH=${fakeBin.path}:/usr/local/bin:/usr/bin:/bin']);
  });

  tearDownAll(() async {
    await sshd.dispose();
    await fakeBin.delete(recursive: true);
  });

  setUp(() async {
    env = TestEnv();
    final pem = await sshd.createClientKey('client_${DateTime.now().microsecondsSinceEpoch}');
    keyId = (await env.vault.importKey(label: 'test key', privatePem: pem)).id;
    conn = await env.connector.connect(target(), ScriptedInteraction());
  });

  tearDown(() async {
    await conn.close();
    await env.dispose();
  });

  group('run', () {
    test('collects stdout, stderr and the exit status', () async {
      final r = await SshCommandRunner(conn).run('echo out; echo err >&2; exit 3');
      expect(r.exitCode, 3);
      expect(r.ok, isFalse);
      expect(r.stdout, 'out\n');
      expect(r.stderr, 'err');
      expect(r.command, 'echo out; echo err >&2; exit 3');
      expect(() => r.orThrow(action: 'Listing'), throwsA(isA<AppException>()));
    });

    test('runs through sh whatever the login shell, with quoting intact', () async {
      final r = await SshCommandRunner(conn).run(r"""printf '%s|' "a b" 'c'"'"'d' "$((1 + 2))" """);
      expect(r.stdout, "a b|c'd|3|");
      expect(r.ok, isTrue);
    });

    test('writes input to standard input', () async {
      final r = await SshCommandRunner(conn).run('cat; echo', input: 'line one\nline two');
      expect(r.stdout, 'line one\nline two\n');
    });

    test('keeps output up to the limit and reports truncation', () async {
      final r = await SshCommandRunner(conn).run('head -c 200000 /dev/zero | tr "\\0" x', maxOutputBytes: 1000);
      expect(r.stdout.length, 1000);
      expect(r.stdoutTruncated, isTrue);
      expect(r.ok, isTrue);
    });

    test('stops a command that runs past the timeout', () async {
      final marker = 'handu-timeout-${DateTime.now().microsecondsSinceEpoch}';
      final sw = Stopwatch()..start();
      await expectLater(
        SshCommandRunner(conn).run('sleep 30; echo $marker', timeout: const Duration(seconds: 1)),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.timeout)),
      );
      expect(sw.elapsed, lessThan(const Duration(seconds: 5)));
      // The server received TERM for the command's process group.
      await _eventually(() async => !(await _remoteRunning(conn, marker)), 'the timed-out command to end');
    });

    test('stops a command when cancelled', () async {
      final cancel = CancellationToken();
      final future = SshCommandRunner(conn).run('sleep 30', cancel: cancel);
      await Future<void>.delayed(const Duration(milliseconds: 300));
      cancel.cancel();
      await expectLater(future, throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.cancelled)));
      // A cancelled token refuses new work at once.
      await expectLater(
        SshCommandRunner(conn).run('true', cancel: cancel),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.cancelled)),
      );
    });

    test('reports a dropped connection', () async {
      final runner = SshCommandRunner(conn);
      final future = runner.run('sleep 20', timeout: const Duration(seconds: 15));
      await Future<void>.delayed(const Duration(milliseconds: 300));
      await conn.close();
      await expectLater(future, throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.disconnected)));
      await expectLater(
        runner.run('true'),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.disconnected)),
      );
    });

    test('runs commands in parallel on one connection', () async {
      final runner = SshCommandRunner(conn);
      final sw = Stopwatch()..start();
      final results = await Future.wait([for (var i = 0; i < 5; i++) runner.run('sleep 1; echo $i')]);
      expect(results.map((r) => r.stdout.trim()), ['0', '1', '2', '3', '4']);
      expect(sw.elapsed, lessThan(const Duration(seconds: 4)));
    });
  });

  group('stream', () {
    test('delivers lines as they come and hangs the command up on stop', () async {
      final marker = 'handu-stream-${DateTime.now().microsecondsSinceEpoch}';
      final running = await SshCommandRunner(conn)
          .stream('for i in 1 2 3; do echo "line \$i"; done; sleep 60; echo $marker');
      final lines = <String>[];
      final got3 = Completer<void>();
      final sub = running.lines.listen((l) {
        lines.add(l);
        if (lines.length == 3 && !got3.isCompleted) got3.complete();
      });
      await got3.future.timeout(const Duration(seconds: 10));
      expect(lines, ['line 1', 'line 2', 'line 3']);
      expect(await _remoteRunning(conn, marker), isTrue);
      await running.stop();
      await sub.cancel();
      await _eventually(() async => !(await _remoteRunning(conn, marker)), 'the streamed command to end');
    });

    test('completes with the exit status when the command ends', () async {
      final running = await SshCommandRunner(conn).stream('echo done; exit 4');
      final lines = await running.lines.toList();
      expect(lines, ['done']);
      expect(await running.exitCode, 4);
    });
  });

  group('sudo', () {
    test('runs without a password when sudo does not need one', () async {
      sudoMode('nopasswd');
      var asked = 0;
      final runner = SshCommandRunner(
        conn,
        sudoPassword: ({required retry}) async {
          asked++;
          return 'unused';
        },
      );
      final r = await runner.run('echo elevated', elevation: Elevation.sudo);
      expect(r.stdout, 'elevated\n');
      expect(asked, 0);
      expect(sudoCalls().single, startsWith('-n -- sh -c'));
    });

    test('asks for a password only when sudo needs one, and never puts it on a command line', () async {
      sudoMode('password', password: 'hunter2 with spaces');
      final retries = <bool>[];
      final runner = SshCommandRunner(
        conn,
        sudoPassword: ({required retry}) async {
          retries.add(retry);
          return 'hunter2 with spaces';
        },
      );
      final r = await runner.run('echo elevated; echo note >&2', elevation: Elevation.sudo);
      expect(r.stdout, 'elevated\n');
      expect(r.stderr, 'note');
      expect(retries, [false]);
      final calls = sudoCalls();
      expect(calls, hasLength(2));
      expect(calls[0], startsWith('-n -- sh -c'));
      expect(calls[1], startsWith('-S -p handu-sudo-'));
      expect(calls.join('\n'), isNot(contains('hunter2')));
    });

    test('passes input to the command, not to sudo', () async {
      sudoMode('password', password: 'pw');
      final runner = SshCommandRunner(conn, sudoPassword: ({required retry}) async => 'pw');
      final r = await runner.run('cat', elevation: Elevation.sudo, input: 'payload\n');
      expect(r.stdout, 'payload\n');
      expect(r.stdout, isNot(contains('pw\n')));
    });

    test('asks again after a wrong password', () async {
      sudoMode('password', password: 'right');
      final answers = ['wrong', 'right'];
      final retries = <bool>[];
      final runner = SshCommandRunner(
        conn,
        sudoPassword: ({required retry}) async {
          retries.add(retry);
          return answers.removeAt(0);
        },
      );
      final r = await runner.run('echo ok', elevation: Elevation.sudo);
      expect(r.stdout, 'ok\n');
      expect(retries, [false, true]);
      expect(r.stderr, isNot(contains('Sorry')));
    });

    test('gives up after three wrong passwords', () async {
      sudoMode('password', password: 'right');
      var asked = 0;
      final runner = SshCommandRunner(
        conn,
        sudoPassword: ({required retry}) async {
          asked++;
          return 'wrong';
        },
      );
      await expectLater(
        runner.run('echo ok', elevation: Elevation.sudo),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.authentication)),
      );
      expect(asked, 3);
    });

    test('stops an elevated command that runs past the timeout, through sudo', () async {
      sudoMode('password', password: 'pw');
      final marker = 'handu-sudo-timeout-${DateTime.now().microsecondsSinceEpoch}';
      final runner = SshCommandRunner(conn, sudoPassword: ({required retry}) async => 'pw');
      await expectLater(
        runner.run('sleep 30; echo $marker', elevation: Elevation.sudo, timeout: const Duration(seconds: 1)),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.timeout)),
      );
      await _eventually(() async => !(await _remoteRunning(conn, marker)), 'the elevated command to end');
      // The clean-up went through sudo with the same password, written to
      // sudo's input rather than put on its command line.
      final kill = sudoCalls().where((c) => c.contains('kill -TERM')).toList();
      expect(kill, hasLength(1));
      expect(kill.single, startsWith('-S -p handu-sudo-'));
      expect(sudoCalls().join('\n'), isNot(contains('pw ')));
    });

    test('stops when the password prompt is cancelled', () async {
      sudoMode('password');
      final runner = SshCommandRunner(conn, sudoPassword: ({required retry}) async => null);
      await expectLater(
        runner.run('echo ok', elevation: Elevation.sudo),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.cancelled)),
      );
    });

    test('explains a user without sudo rights and a server without sudo', () async {
      final runner = SshCommandRunner(conn, sudoPassword: ({required retry}) async => 'x');
      sudoMode('denied');
      await expectLater(
        runner.run('true', elevation: Elevation.sudo),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.authentication)),
      );
      sudoMode('missing');
      await expectLater(
        runner.run('true', elevation: Elevation.sudo),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.unsupported)),
      );
    });

    test('a runner without a password source reports that sudo needs one', () async {
      sudoMode('password');
      await expectLater(
        SshCommandRunner(conn).run('true', elevation: Elevation.sudo),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.authentication)),
      );
    });
  });

  group('RemoteAccess', () {
    test('shares one connection, remembers the sudo password only while it is open', () async {
      sudoMode('password', password: 'pw');
      final now = DateTime.now();
      final profile = ConnectionProfile(
        id: 'srv',
        name: 'Local sshd',
        host: '127.0.0.1',
        port: sshd.port,
        username: sshd.user,
        authMethod: AuthMethod.publicKey,
        keyId: keyId,
        createdAt: now,
        updatedAt: now,
      );
      await env.connections.upsert(profile);
      final ui = ScriptedInteraction(passwords: ['pw']);
      final access = RemoteAccess(
        manager: env.manager,
        resolveTarget: (profile) async => target(profileId: profile.id),
        interaction: ui,
        sessionSecrets: env.session,
      );
      final a = await access.lease(profile);
      final b = await access.lease(profile);
      expect(identical(a.connection, b.connection), isTrue);
      expect(env.manager.active, hasLength(1));

      expect((await a.runner.run('echo one', elevation: Elevation.sudo)).stdout, 'one\n');
      expect((await b.runner.run('echo two', elevation: Elevation.sudo)).stdout, 'two\n');
      expect(ui.passwordRequests, 1, reason: 'the second command reuses the password');
      expect(await env.session.read('sudo:${a.connection.id}'), 'pw');

      await a.release();
      expect(a.connection.isConnected, isTrue, reason: 'b still holds it');
      await b.release();
      await a.connection.closed.timeout(const Duration(seconds: 10));
      await _eventually(
        () async => await env.session.read('sudo:${a.connection.id}') == null,
        'the sudo password to be forgotten',
      );
    });
  });

  group('execution policy', () {
    late JobEngine engine;
    late ConnectionProfile profile;
    late Directory work;

    setUp(() async {
      work = await Directory.systemTemp.createTemp('handu-policy-');
      final now = DateTime.now();
      profile = ConnectionProfile(
        id: 'srv',
        name: 'Local sshd',
        host: '127.0.0.1',
        port: sshd.port,
        username: sshd.user,
        authMethod: AuthMethod.publicKey,
        keyId: keyId,
        createdAt: now,
        updatedAt: now,
      );
      final access = RemoteAccess(
        manager: env.manager,
        resolveTarget: (profile) async => target(profileId: profile.id),
        interaction: ScriptedInteraction(),
        sessionSecrets: env.session,
      );
      engine = JobEngine(
        repository: env.jobs,
        handlers: [RunCommandJob(connections: env.connections, access: access)],
      );
    });

    tearDown(() async {
      await engine.dispose();
      await work.delete(recursive: true);
    });

    /// Sets the server's policy, starts a command job and waits for its end.
    Future<JobRecord> run(
      String command, {
      ExecutionPolicy policy = ExecutionPolicy.approval,
      bool approved = false,
    }) async {
      await env.connections.upsert(profile.copyWith(executionPolicy: policy));
      final id = await engine.submit(
        kind: RunCommandJob.id,
        title: command,
        mode: JobExecutionMode.sshSession,
        connectionId: profile.id,
        params: RunCommandJob.params(command: command, approved: approved),
      );
      for (var i = 0; i < 600; i++) {
        final job = await env.jobs.get(id);
        if (job != null && job.state.isFinished) return job;
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      fail('the job did not finish');
    }

    test('a command that may change the system runs only once approved', () async {
      final file = p.join(work.path, 'made');
      final refused = await run('touch $file');
      expect(refused.state, JobState.failed);
      expect(refused.errorMessage, contains('was not approved'));
      expect(File(file).existsSync(), isFalse);
      expect(env.manager.active, isEmpty, reason: 'refused before connecting');

      final approved = await run('touch $file', approved: true);
      expect(approved.state, JobState.completed, reason: approved.errorMessage);
      expect(File(file).existsSync(), isTrue);
      final log = (await env.jobs.log(approved.id)).map((l) => l.message).join('\n');
      expect(log, contains('approved when the job was started'));
    });

    test('a read-only server runs read-only commands and refuses the rest, approved or not', () async {
      final file = p.join(work.path, 'made');
      final allowed = await run('uname -s', policy: ExecutionPolicy.readOnly);
      expect(allowed.state, JobState.completed, reason: allowed.errorMessage);

      final refused = await run('touch $file', policy: ExecutionPolicy.readOnly, approved: true);
      expect(refused.state, JobState.failed);
      expect(refused.errorMessage, contains('allows only read-only commands'));
      expect(File(file).existsSync(), isFalse);
    });

    test('with commands off nothing runs and no connection is opened', () async {
      final job = await run('uname -s', policy: ExecutionPolicy.off, approved: true);
      expect(job.state, JobState.failed);
      expect(job.errorMessage, contains('Commands from the app are off for Local sshd'));
      expect(env.manager.active, isEmpty);
    });

    test('a policy tightened while the job waited still applies', () async {
      // Approved under "ask before changes", then the server became read-only.
      final file = p.join(work.path, 'made');
      await env.connections.upsert(profile.copyWith(executionPolicy: ExecutionPolicy.readOnly));
      final id = await engine.submit(
        kind: RunCommandJob.id,
        title: 'touch',
        mode: JobExecutionMode.sshSession,
        connectionId: profile.id,
        params: RunCommandJob.params(command: 'touch $file', approved: true),
      );
      for (var i = 0; i < 600 && !((await env.jobs.get(id))?.state.isFinished ?? false); i++) {
        await Future<void>.delayed(const Duration(milliseconds: 25));
      }
      expect((await env.jobs.get(id))!.state, JobState.failed);
      expect(File(file).existsSync(), isFalse);
    });
  });

  group('LocalProcessRunner', () {
    const local = LocalProcessRunner();

    test('runs a program with arguments and no shell', () async {
      final r = await local.run('printf', ['%s|', r'$HOME', 'a b', ';ls']);
      expect(r.stdout, r'$HOME|a b|;ls|');
      expect(r.ok, isTrue);
    });

    test('reports a missing program', () async {
      await expectLater(
        local.run('handu-no-such-program', const []),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.notFound)),
      );
    });

    test('stops a program that runs past the timeout, and on cancel', () async {
      await expectLater(
        local.run('sleep', ['30'], timeout: const Duration(milliseconds: 500)),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.timeout)),
      );
      final cancel = CancellationToken();
      final future = local.run('sleep', ['30'], cancel: cancel);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      cancel.cancel();
      await expectLater(future, throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.cancelled)));
    });

    test('streams lines and stops', () async {
      final running = await local.stream('sh', ['-c', 'echo first; echo second >&2; exec sleep 30']);
      final lines = <String>[];
      final sub = running.lines.listen(lines.add);
      await _eventually(() async => lines.length == 2, 'two lines');
      expect(lines, containsAll(['first', 'second']));
      await running.stop();
      await sub.cancel();
    });
  });
}

Future<bool> _remoteRunning(SshConnection conn, String marker) async {
  // The [m] keeps pgrep from matching its own command line.
  final pattern = '[${marker[0]}]${marker.substring(1)}';
  final r = await SshCommandRunner(conn).run('pgrep -f ${_q(pattern)} >/dev/null && echo yes || echo no');
  return r.stdout.trim() == 'yes';
}

String _q(String s) => "'${s.replaceAll("'", r"'\''")}'";

Future<void> _eventually(
  Future<bool> Function() check,
  String what, {
  Duration within = const Duration(seconds: 10),
}) async {
  final deadline = DateTime.now().add(within);
  while (DateTime.now().isBefore(deadline)) {
    if (await check()) return;
    await Future<void>.delayed(const Duration(milliseconds: 100));
  }
  fail('Timed out waiting for $what');
}
