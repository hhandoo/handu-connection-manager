import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/core/utilities/cancellation.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/activity/activity_recorder.dart';
import 'package:handu_link/features/remote/command_runner.dart';
import 'package:handu_link/features/snippets/multi_run/multi_run_service.dart';

import '../support/test_env.dart';

/// Runs nothing: answers from [answer], counting how many run at once.
class _FakeRunner implements CommandRunner {
  _FakeRunner(this.label, this.answer, this.stats);

  @override
  final String label;
  final Future<CommandResult> Function(String command, CancellationToken? cancel) answer;
  final _Stats stats;

  @override
  Future<CommandResult> run(
    String command, {
    Duration timeout = const Duration(seconds: 30),
    CancellationToken? cancel,
    Elevation elevation = Elevation.none,
    String? input,
    int maxOutputBytes = 4 << 20,
  }) async {
    stats.sent.add('$label: $command');
    stats.elevations.add(elevation);
    stats.running++;
    if (stats.running > stats.peak) stats.peak = stats.running;
    try {
      return await answer(command, cancel);
    } finally {
      stats.running--;
    }
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Stats {
  int running = 0;
  int peak = 0;
  int released = 0;
  final sent = <String>[];
  final elevations = <Elevation>[];
}

CommandResult _result(String command, int code, {String out = '', String err = ''}) =>
    CommandResult(command: command, exitCode: code, stdout: out, stderr: err, duration: Duration.zero);

void main() {
  final at = DateTime(2026, 5, 1);
  late TestEnv env;
  late _Stats stats;

  ConnectionProfile server(String id, {ExecutionPolicy policy = ExecutionPolicy.approval, String? host}) =>
      ConnectionProfile(
        id: id,
        name: 'srv $id',
        host: host ?? '$id.lan',
        username: 'ops',
        executionPolicy: policy,
        createdAt: at,
        updatedAt: at,
      );

  MultiRunService service(
    List<ConnectionProfile> profiles, {
    String command = 'uptime',
    Future<CommandResult> Function(String label, String command, CancellationToken? cancel)? answer,
    Map<String, ConnectionProfile?>? current,
    Future<MultiRunLink> Function(ConnectionProfile p)? connect,
    int maxOutputBytes = MultiRunService.defaultMaxOutputBytes,
    Elevation elevation = Elevation.none,
  }) {
    final latest = current ?? {for (final p in profiles) p.id: p};
    return MultiRunService(
      snippetName: 'Check',
      template: command,
      profiles: profiles,
      activity: ActivityRecorder(env.activity),
      elevation: elevation,
      maxOutputBytes: maxOutputBytes,
      loadProfile: (id) async => latest.containsKey(id) ? latest[id] : null,
      connect:
          connect ??
          (p) async => MultiRunLink(
            _FakeRunner(
              p.name,
              (c, cancel) => answer?.call(p.name, c, cancel) ?? Future.value(_result(c, 0, out: 'ok ${p.name}')),
              stats,
            ),
            () async => stats.released++,
          ),
    );
  }

  Future<List<ActivityEvent>> events() => env.activity
      .watch(const ActivityFilter())
      .first
      .then((l) => l.where((e) => e.action == 'snippet.multiRun').toList());

  setUp(() {
    env = TestEnv();
    stats = _Stats();
  });
  tearDown(() => env.dispose());

  group('per-server values', () {
    test('fills {{@host}}, {{@user}} and {{@name}} shell-quoted', () {
      final p = server('a', host: "evil'; rm -rf / #");
      expect(
        MultiRunService.renderFor('echo {{@name}} {{ @user }} {{@host}}', p),
        r"echo 'srv a' ops 'evil'\''; rm -rf / #'",
      );
      expect(MultiRunService.hasPerServerValues('echo {{@host}}'), isTrue);
      expect(MultiRunService.hasPerServerValues('echo {{host}}'), isFalse);
    });

    test('each server is sent its own command', () async {
      final s = service([server('a'), server('b')], command: 'echo {{@name}}');
      await s.start(approved: true);
      expect(stats.sent, unorderedEquals(["srv a: echo 'srv a'", "srv b: echo 'srv b'"]));
    });
  });

  group('policy', () {
    test('the dialog check: read-only runs anywhere but off; changes need approval or are refused', () {
      final profiles = [
        server('ask'),
        server('ro', policy: ExecutionPolicy.readOnly),
        server('off', policy: ExecutionPolicy.off),
      ];
      final read = service(profiles, command: 'uptime').check();
      expect([for (final c in read) c.refused], [false, false, true]);
      final change = service(profiles, command: 'systemctl restart nginx').check();
      expect([for (final c in change) (c.refused, c.needsApproval)], [(false, true), (true, false), (true, false)]);
    });

    test('a refused server is never connected to and is reported, the others run', () async {
      final s = service([server('ok'), server('off', policy: ExecutionPolicy.off)]);
      await s.start(approved: true);
      expect(stats.sent, ['srv ok: uptime']);
      expect(s.targets.map((t) => t.status), [MultiRunStatus.succeeded, MultiRunStatus.refused]);
      expect(s.targets.last.message, contains('off'));
      expect(s.summary, '1 succeeded, 1 refused');
    });

    test('a change on an "ask" server runs only with the approval from the dialog', () async {
      final s = service([server('a')], command: 'touch /tmp/x');
      await s.start(approved: false);
      expect(stats.sent, isEmpty);
      expect(s.targets.single.status, MultiRunStatus.refused);
      await s.start(approved: true);
      expect(stats.sent, ['srv a: touch /tmp/x']);
    });

    test('the policy is checked again just before sending', () async {
      final a = server('a');
      // Turned off after the dialog showed it as allowed.
      final s = service([a], current: {'a': a.copyWith(executionPolicy: ExecutionPolicy.off)});
      expect(s.check().single.refused, isFalse);
      await s.start(approved: true);
      expect(stats.sent, isEmpty);
      expect(s.targets.single.status, MultiRunStatus.refused);
    });

    test('a server shown as refused in the dialog stays out even if its policy is loosened', () async {
      final off = server('a', policy: ExecutionPolicy.off);
      final s = service([off], current: {'a': off.copyWith(executionPolicy: ExecutionPolicy.approval)});
      expect(s.check().single.refused, isTrue);
      await s.start(approved: true);
      expect(stats.sent, isEmpty);
      expect(s.targets.single.status, MultiRunStatus.refused);
    });

    test('a server deleted meanwhile is refused', () async {
      final s = service([server('a')], current: {'a': null});
      await s.start(approved: true);
      expect(s.targets.single.status, MultiRunStatus.refused);
      expect(s.targets.single.message, contains('no longer saved'));
    });
  });

  group('running', () {
    test('at most four at a time, and every link is released', () async {
      final gates = <Completer<void>>[];
      final s = service(
        [for (var i = 0; i < 10; i++) server('$i')],
        answer: (label, c, _) async {
          final g = Completer<void>();
          gates.add(g);
          await g.future;
          return _result(c, 0);
        },
      );
      final done = s.start(approved: true);
      await pumpEventQueue();
      expect(stats.running, 4);
      while (s.running) {
        for (final g in gates) {
          if (!g.isCompleted) g.complete();
        }
        await pumpEventQueue();
      }
      await done;
      expect(stats.peak, 4);
      expect(stats.released, 10);
      expect(s.targets.every((t) => t.status == MultiRunStatus.succeeded), isTrue);
    });

    test('exit codes, output and failures are kept per server', () async {
      final s = service(
        [server('a'), server('b'), server('c')],
        answer: (label, c, _) async => switch (label) {
          'srv a' => _result(c, 0, out: 'fine'),
          'srv b' => _result(c, 3, out: 'out', err: 'bad'),
          _ => throw AppException(FailureKind.disconnected, 'The connection to srv c dropped.'),
        },
      );
      await s.start(approved: true);
      final [a, b, c] = s.targets;
      expect((a.status, a.exitCode, a.output), (MultiRunStatus.succeeded, 0, 'fine'));
      expect((b.status, b.exitCode, b.output), (MultiRunStatus.failed, 3, 'out\nbad'));
      expect(b.message, contains('status 3'));
      expect(c.status, MultiRunStatus.failed);
      expect(c.message, contains('dropped'));
      expect(s.summary, '1 succeeded, 2 failed');
    });

    test('a timeout fails that server only', () async {
      final s = service(
        [server('a'), server('b')],
        answer: (label, c, _) async =>
            label == 'srv a' ? throw AppException(FailureKind.timeout, 'Timed out.') : _result(c, 0),
      );
      await s.start(approved: true);
      expect(s.targets.map((t) => t.status), [MultiRunStatus.failed, MultiRunStatus.succeeded]);
    });

    test('output is capped', () async {
      final s = service([server('a')], maxOutputBytes: 10, answer: (_, c, _) async => _result(c, 0, out: 'x' * 50));
      await s.start(approved: true);
      expect(s.targets.single.output, 'x' * 10);
    });

    test('Stop all stops the running and skips the waiting', () async {
      final s = service(
        [for (var i = 0; i < 6; i++) server('$i')],
        answer: (_, c, cancel) async {
          await cancel!.whenCancelled;
          throw AppException(FailureKind.cancelled, 'Cancelled.');
        },
      );
      final done = s.start(approved: true);
      await pumpEventQueue();
      s.stopAll();
      await done;
      expect(s.targets.every((t) => t.status == MultiRunStatus.cancelled), isTrue);
      expect(stats.sent, hasLength(4));
      expect(s.summary, '6 stopped');
    });

    test('Re-run failed runs only those', () async {
      var fail = true;
      final s = service([
        server('a'),
        server('b'),
      ], answer: (label, c, _) async => label == 'srv b' && fail ? _result(c, 1) : _result(c, 0));
      await s.start(approved: true);
      fail = false;
      stats.sent.clear();
      await s.rerunFailed(approved: true);
      expect(stats.sent, ['srv b: uptime']);
      expect(s.targets.every((t) => t.status == MultiRunStatus.succeeded), isTrue);
    });

    test('sudo is passed to the runner', () async {
      final s = service([server('a')], elevation: Elevation.sudo);
      await s.start(approved: true);
      expect(stats.elevations, [Elevation.sudo]);
    });

    test('clearOutput and dispose drop the output', () async {
      final s = service([server('a')]);
      await s.start(approved: true);
      expect(s.targets.single.output, isNotEmpty);
      s.clearOutput();
      expect(s.targets.single.output, isEmpty);
      s.dispose();
    });
  });

  group('activity', () {
    test('records each server with the redacted command, exit code and status, never the output', () async {
      await env.connections.upsert(server('a'));
      await env.connections.upsert(server('b', policy: ExecutionPolicy.off));
      final s = service(
        [server('a'), server('b', policy: ExecutionPolicy.off)],
        command: 'curl -H "Authorization: Bearer abcdef0123456789abcdef" https://x && echo done',
        answer: (_, c, _) async => _result(c, 2, out: 'secret-output'),
      );
      await s.start(approved: true);
      final list = await events();
      expect(list, hasLength(2));
      final ran = list.firstWhere((e) => e.connectionId == 'a');
      expect(ran.outcome, ActivityOutcome.failure);
      expect(ran.details['exitCode'], '2');
      expect(ran.details['command'], isNot(contains('abcdef0123456789abcdef')));
      expect(ran.toString(), isNot(contains('secret-output')));
      for (final e in list) {
        expect(e.details.values.join(' '), isNot(contains('secret-output')));
      }
      final refused = list.firstWhere((e) => e.connectionId == 'b');
      expect(refused.details['status'], 'refused');
    });
  });
}
