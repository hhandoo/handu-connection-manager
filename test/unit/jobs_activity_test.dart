import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_connection_manager/core/errors/app_exception.dart';
import 'package:handu_connection_manager/data/database/app_database.dart';
import 'package:handu_connection_manager/data/repositories/drift_repositories.dart';
import 'package:handu_connection_manager/domain/entities/entities.dart';
import 'package:handu_connection_manager/domain/interfaces/repositories.dart';
import 'package:handu_connection_manager/features/activity/activity_recorder.dart';
import 'package:handu_connection_manager/features/activity/retention.dart';
import 'package:handu_connection_manager/features/jobs/job_engine.dart';

/// Ignores cancellation until released, like a handler stuck in I/O.
class _StuckHandler implements JobHandler {
  @override
  String get kind => 'stuck';
  bool started = false;
  final release = Completer<void>();

  @override
  Future<Map<String, Object?>?> run(JobContext context) async {
    started = true;
    await release.future;
    return null;
  }
}

/// Holds deletes until the test opens [gate].
class _GatedActivity implements ActivityRepository {
  _GatedActivity(this._inner);
  final ActivityRepository _inner;
  final gate = Completer<void>();
  var deletes = 0;

  @override
  Future<int> deleteBefore(DateTime cutoff) async {
    deletes++;
    await gate.future;
    return _inner.deleteBefore(cutoff);
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// A handler whose runs the test finishes by hand.
class _ManualHandler implements JobHandler {
  @override
  String get kind => 'manual';
  final runs = <JobContext>[];
  final _results = <Completer<Map<String, Object?>?>>[];
  final started = StreamController<JobContext>.broadcast();

  @override
  Future<Map<String, Object?>?> run(JobContext context) {
    runs.add(context);
    final c = Completer<Map<String, Object?>?>();
    _results.add(c);
    // A cancelled job ends the way a command runner does: with an error.
    context.cancel.whenCancelled.then((_) {
      if (!c.isCompleted) c.completeError(AppException(FailureKind.cancelled, 'stopped'));
    });
    started.add(context);
    return c.future;
  }

  void complete(int run, [Map<String, Object?>? result]) => _results[run].complete(result);
  void fail(int run, Object error) => _results[run].completeError(error);
}

Future<void> _until(bool Function() check, {String what = 'condition'}) async {
  for (var i = 0; i < 400; i++) {
    if (check()) return;
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
  fail('Timed out waiting for $what');
}

void main() {
  late AppDatabase db;
  late DriftActivityRepository activity;
  late DriftJobRepository jobs;
  late DriftMetricRepository metrics;
  late DriftConnectionRepository connections;

  setUp(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(NativeDatabase.memory());
    activity = DriftActivityRepository(db);
    jobs = DriftJobRepository(db);
    metrics = DriftMetricRepository(db);
    connections = DriftConnectionRepository(db);
    final now = DateTime(2026, 1, 1);
    await connections.upsert(
      ConnectionProfile(
        id: 'srv',
        name: 'web-1',
        host: 'web-1.lan',
        username: 'deploy',
        createdAt: now,
        updatedAt: now,
      ),
    );
  });

  tearDown(() => db.close());

  group('activity history', () {
    ActivityEvent event(DateTime at, String summary, {ActivityCategory c = ActivityCategory.connection}) =>
        ActivityEvent(
          at: at,
          category: c,
          action: 'connect',
          outcome: ActivityOutcome.success,
          summary: summary,
          connectionId: 'srv',
          target: 'deploy@web-1.lan:22',
          details: const {'latencyMs': '12'},
          duration: const Duration(milliseconds: 1500),
        );

    test('stores, filters and orders events, newest first', () async {
      await activity.add(event(DateTime(2026, 3, 1, 10), 'Connected to web-1'));
      await activity.add(event(DateTime(2026, 3, 1, 10), 'Second in the same second'));
      await activity.add(event(DateTime(2026, 3, 2), 'Uploaded a file', c: ActivityCategory.transfer));
      final all = await activity.query(const ActivityFilter());
      expect(all.map((e) => e.summary), ['Uploaded a file', 'Second in the same second', 'Connected to web-1']);
      expect(all.last.details, {'latencyMs': '12'});
      expect(all.last.duration, const Duration(milliseconds: 1500));
      expect(all.last.target, 'deploy@web-1.lan:22');

      expect(
        (await activity.query(const ActivityFilter(categories: {ActivityCategory.transfer}))).single.summary,
        'Uploaded a file',
      );
      expect((await activity.query(const ActivityFilter(text: 'WEB-1'))).length, 3, reason: 'target matches');
      expect((await activity.query(const ActivityFilter(text: 'upload'))).single.summary, 'Uploaded a file');
      expect(
        (await activity.query(ActivityFilter(from: DateTime(2026, 3, 2), to: DateTime(2026, 3, 3)))).single.summary,
        'Uploaded a file',
      );
      expect(await activity.query(const ActivityFilter(outcomes: {ActivityOutcome.failure})), isEmpty);
      expect(await activity.count(), 3);
    });

    test('a deleted server leaves its events, without the link', () async {
      await activity.add(event(DateTime(2026, 3, 1), 'Connected'));
      await connections.delete('srv');
      final e = (await activity.query(const ActivityFilter())).single;
      expect(e.connectionId, isNull);
      expect(e.summary, 'Connected');
    });

    test('the recorder redacts, shortens and respects the setting', () async {
      var enabled = true;
      final recorder = ActivityRecorder(activity, enabled: () => enabled, clock: () => DateTime(2026, 5, 1));
      await recorder.record(
        ActivityCategory.command,
        'run',
        outcome: ActivityOutcome.failure,
        summary: 'mysql --password=hunter2 failed for s3cr3t-value',
        details: {'error': 'Authorization: Bearer abc.def.ghi', 'skipped': null},
        secrets: ['s3cr3t-value'],
      );
      await recorder.record(ActivityCategory.command, 'long', outcome: ActivityOutcome.info, summary: 'x' * 2000);
      enabled = false;
      await recorder.record(ActivityCategory.command, 'off', outcome: ActivityOutcome.info, summary: 'not stored');

      final events = await activity.query(const ActivityFilter());
      expect(events, hasLength(2));
      final failed = events.firstWhere((e) => e.action == 'run');
      expect(failed.summary, isNot(contains('hunter2')));
      expect(failed.summary, isNot(contains('s3cr3t-value')));
      expect(failed.details['error'], isNot(contains('abc.def.ghi')));
      expect(failed.details.containsKey('skipped'), isFalse);
      expect(failed.at, DateTime(2026, 5, 1));
      final long = events.firstWhere((e) => e.action == 'long');
      expect(long.summary.length, ActivityRecorder.maxSummaryLength + 1);
    });

    test('an event about a server that is no longer saved is kept without the link', () async {
      await ActivityRecorder(activity).record(
        ActivityCategory.tunnel,
        'forward_stopped',
        outcome: ActivityOutcome.info,
        summary: 'Stopped forward "db"',
        connectionId: 'no-such-server',
      );
      final list = await activity.query(const ActivityFilter());
      expect(list.single.summary, 'Stopped forward "db"');
      expect(list.single.connectionId, isNull);
    });

    test('the recorder never throws', () async {
      await db.close();
      final recorder = ActivityRecorder(activity);
      await recorder.record(ActivityCategory.system, 'x', outcome: ActivityOutcome.info, summary: 'after close');
      db = AppDatabase(NativeDatabase.memory()); // for tearDown
    });
  });

  group('retention', () {
    test('removes old activity, finished jobs with their logs, and old samples', () async {
      final now = DateTime(2026, 6, 1);
      for (final at in [now.subtract(const Duration(days: 100)), now.subtract(const Duration(days: 10))]) {
        await activity.add(
          ActivityEvent(
            at: at,
            category: ActivityCategory.system,
            action: 'a',
            outcome: ActivityOutcome.info,
            summary: '$at',
          ),
        );
      }
      for (final at in [now.subtract(const Duration(days: 10)), now.subtract(const Duration(days: 1))]) {
        await metrics.add(MetricSample(connectionId: 'srv', at: at, cpuPercent: 5));
      }
      JobRecord job(String id, JobState state, DateTime updated) => JobRecord(
        id: id,
        kind: 'k',
        title: id,
        state: state,
        executionMode: JobExecutionMode.local,
        createdAt: updated,
        updatedAt: updated,
      );
      await jobs.upsert(job('old-done', JobState.completed, now.subtract(const Duration(days: 40))));
      await jobs.upsert(job('old-queued', JobState.queued, now.subtract(const Duration(days: 40))));
      await jobs.upsert(job('new-done', JobState.failed, now.subtract(const Duration(days: 1))));
      await jobs.appendLog('old-done', JobLogLevel.info, 'line');

      final service = RetentionService(
        activity: activity,
        jobs: jobs,
        metrics: metrics,
        settings: () => const AppSettings(),
        clock: () => now,
      );
      final r = await service.prune();
      expect((r.activity, r.jobs, r.metrics), (1, 1, 1));
      expect(await activity.count(), 1);
      expect(await jobs.get('old-done'), isNull);
      expect(await jobs.log('old-done'), isEmpty, reason: 'logs go with their job');
      expect(await jobs.get('old-queued'), isNotNull, reason: 'unfinished jobs are kept');
      expect(await jobs.get('new-done'), isNotNull);
      expect(await metrics.range('srv', DateTime(2000), now), hasLength(1));

      final short = RetentionService(
        activity: activity,
        jobs: jobs,
        metrics: metrics,
        settings: () => const AppSettings(activityRetentionDays: 5),
        clock: () => now,
      );
      expect((await short.prune()).activity, 1);
    });

    test('stopping while a pass runs leaves no timer behind', () async {
      final gated = _GatedActivity(activity);
      final service = RetentionService(
        activity: gated,
        jobs: jobs,
        metrics: metrics,
        settings: () => const AppSettings(),
      );
      service.start(delay: Duration.zero, every: const Duration(milliseconds: 10));
      await _until(() => gated.deletes == 1, what: 'the first pass');
      service.stop();
      gated.gate.complete();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(service.isStarted, isFalse);
      expect(gated.deletes, 1, reason: 'no further passes after stop');
    });

    test('metric samples come back in order with their values', () async {
      final t = DateTime(2026, 6, 1, 12);
      await metrics.add(
        MetricSample(
          connectionId: 'srv',
          at: t.add(const Duration(minutes: 1)),
          cpuPercent: 20,
          memoryUsed: 2 << 30,
          memoryTotal: 8 << 30,
          load1: 0.5,
          networkRx: 1024,
          extra: const {
            'fs': {'/': 0.5},
          },
        ),
      );
      await metrics.add(MetricSample(connectionId: 'srv', at: t, cpuPercent: 10));
      final range = await metrics.range('srv', t, t.add(const Duration(minutes: 5)));
      expect(range.map((s) => s.cpuPercent), [10, 20]);
      expect(range.last.memoryTotal, 8 << 30);
      expect(range.last.extra, {
        'fs': {'/': 0.5},
      });
    });
  });

  group('job engine', () {
    late _ManualHandler handler;
    late JobEngine engine;
    late ActivityRecorder recorder;

    JobEngine make({int concurrency = 3}) => JobEngine(
      repository: jobs,
      handlers: [handler],
      activity: recorder,
      concurrency: concurrency,
      retryDelay: (_) => const Duration(milliseconds: 10),
    );

    setUp(() {
      handler = _ManualHandler();
      recorder = ActivityRecorder(activity);
      engine = make();
    });

    tearDown(() => engine.dispose());

    Future<JobRecord> stateOf(String id) async => (await jobs.get(id))!;
    Future<void> waitFor(String id, JobState state) async {
      for (var i = 0; i < 400; i++) {
        if ((await jobs.get(id))?.state == state) return;
        await Future<void>.delayed(const Duration(milliseconds: 5));
      }
      fail('job $id never became ${state.name}; it is ${(await jobs.get(id))?.state.name}');
    }

    test('runs a job, keeps its log, result and progress, and records it', () async {
      final id = await engine.submit(kind: 'manual', title: 'Deploy', connectionId: 'srv');
      await _until(() => handler.runs.isNotEmpty, what: 'the job to start');
      expect((await stateOf(id)).state, JobState.running);
      expect(engine.isRunning(id), isTrue);
      final ctx = handler.runs.single;
      ctx.log('connecting with password=hunter2');
      ctx.output(['line 1', 'line 2']);
      await ctx.progress(0.5, label: 'half');
      expect((await stateOf(id)).progress, 0.5);
      handler.complete(0, {'exitCode': 0});
      await waitFor(id, JobState.completed);

      final done = await stateOf(id);
      expect(done.result, {'exitCode': 0});
      expect(done.progress, 1);
      expect(done.attempts, 1);
      expect(done.finishedAt, isNotNull);
      final log = await jobs.log(id);
      expect(log.map((l) => l.message), contains('line 2'));
      expect(log.map((l) => l.message).join('\n'), isNot(contains('hunter2')));
      expect(log.where((l) => l.level == JobLogLevel.output), hasLength(2));

      final recorded = (await activity.query(const ActivityFilter(categories: {ActivityCategory.job}))).single;
      expect(recorded.outcome, ActivityOutcome.success);
      expect(recorded.jobId, id);
      expect(recorded.connectionId, 'srv');
    });

    test('a failure is stored with its message and not retried unless allowed', () async {
      final id = await engine.submit(kind: 'manual', title: 'x', maxAttempts: 3);
      await _until(() => handler.runs.isNotEmpty);
      handler.fail(0, AppException(FailureKind.network, 'network down'));
      await waitFor(id, JobState.failed);
      expect((await stateOf(id)).errorMessage, 'network down');
      expect(handler.runs, hasLength(1), reason: 'not idempotent: never run twice on its own');
    });

    test('idempotent jobs are retried for retryable errors only', () async {
      final id = await engine.submit(kind: 'manual', title: 'x', maxAttempts: 3, idempotent: true);
      await _until(() => handler.runs.length == 1);
      handler.fail(0, AppException(FailureKind.timeout, 'slow'));
      await _until(() => handler.runs.length == 2, what: 'a retry');
      handler.fail(1, AppException(FailureKind.authentication, 'denied'));
      await waitFor(id, JobState.failed);
      expect(handler.runs, hasLength(2));
      expect((await stateOf(id)).attempts, 2);
    });

    test('cancels running and waiting jobs', () async {
      engine = make(concurrency: 1);
      final first = await engine.submit(kind: 'manual', title: 'first');
      final second = await engine.submit(kind: 'manual', title: 'second');
      await _until(() => handler.runs.length == 1);
      expect(engine.isScheduled(second), isTrue);
      await engine.cancel(second);
      await waitFor(second, JobState.cancelled);
      await engine.cancel(first);
      await waitFor(first, JobState.cancelled);
      expect(handler.runs.single.cancel.isCancelled, isTrue);
      expect(handler.runs, hasLength(1), reason: 'the cancelled waiting job never ran');
    });

    test('a time limit stops the job', () async {
      final id = await engine.submit(kind: 'manual', title: 'x', timeout: const Duration(milliseconds: 50));
      await waitFor(id, JobState.failed);
      expect((await stateOf(id)).errorMessage, contains('time limit'));
    });

    test('runs at most the given number of jobs at once, in order', () async {
      engine = make(concurrency: 2);
      final ids = [for (var i = 0; i < 4; i++) await engine.submit(kind: 'manual', title: 'job $i')];
      await _until(() => handler.runs.length == 2);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(handler.runs.map((c) => c.job.title), ['job 0', 'job 1']);
      handler.complete(0);
      await _until(() => handler.runs.length == 3);
      expect(handler.runs.last.job.title, 'job 2');
      handler
        ..complete(1)
        ..complete(2);
      await _until(() => handler.runs.length == 4);
      handler.complete(3);
      for (final id in ids) {
        await waitFor(id, JobState.completed);
      }
    });

    test('after a restart, running jobs are interrupted and queued ones wait for the user', () async {
      final now = DateTime(2026, 2, 1);
      JobRecord job(String id, JobState s) => JobRecord(
        id: id,
        kind: 'manual',
        title: id,
        state: s,
        executionMode: JobExecutionMode.sshSession,
        createdAt: now,
        updatedAt: now,
      );
      await jobs.upsert(job('was-running', JobState.running));
      await jobs.upsert(job('was-queued', JobState.queued));
      await engine.dispose();
      engine = make();
      expect(await engine.recover(), 1);
      final interrupted = await stateOf('was-running');
      expect(interrupted.state, JobState.interrupted);
      expect(interrupted.errorMessage, contains('not known'));
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(handler.runs, isEmpty, reason: 'nothing starts on its own at start-up');
      expect((await stateOf('was-queued')).state, JobState.queued);
      expect(engine.isScheduled('was-queued'), isFalse);

      await engine.resume('was-queued');
      await _until(() => handler.runs.length == 1);
      handler.complete(0);
      await waitFor('was-queued', JobState.completed);

      await engine.resume('was-running');
      await _until(() => handler.runs.length == 2);
      handler.complete(1);
      await waitFor('was-running', JobState.completed);
      expect((await stateOf('was-running')).errorMessage, isNull);
    });

    test('removing needs the job to have ended', () async {
      final id = await engine.submit(kind: 'manual', title: 'x');
      await _until(() => handler.runs.isNotEmpty);
      await expectLater(engine.delete(id), throwsA(isA<AppException>()));
      handler.complete(0);
      await waitFor(id, JobState.completed);
      await _until(() => !engine.isScheduled(id));
      await engine.delete(id);
      expect(await jobs.get(id), isNull);
    });

    test('caps the log of a job', () async {
      final id = await engine.submit(kind: 'manual', title: 'x');
      await _until(() => handler.runs.isNotEmpty);
      handler.runs.single.output(List.generate(JobEngine.maxLogLines + 50, (i) => 'line $i'));
      handler.complete(0);
      await waitFor(id, JobState.completed);
      final log = await jobs.log(id);
      expect(log.length, JobEngine.maxLogLines + 1);
      expect(log.last.message, contains('further lines are not kept'));
    });

    test('shutting down marks running jobs interrupted before it returns', () async {
      final id = await engine.submit(kind: 'manual', title: 'x');
      await _until(() => handler.runs.isNotEmpty);
      await engine.dispose();
      final job = await stateOf(id);
      expect(job.state, JobState.interrupted, reason: 'recorded within the grace period, not at the next start');
      expect(job.errorMessage, contains('app closed'));
      expect(() => engine.submit(kind: 'manual', title: 'y'), throwsStateError);
    });

    test('shutting down does not wait longer than its grace period for a stuck job', () async {
      final stuck = _StuckHandler();
      final e = JobEngine(repository: jobs, handlers: [stuck]);
      final id = await e.submit(kind: 'stuck', title: 'x');
      await _until(() => stuck.started);
      final sw = Stopwatch()..start();
      await e.dispose(grace: const Duration(milliseconds: 100));
      expect(sw.elapsed, lessThan(const Duration(seconds: 2)));
      // Still marked running: the next start's recovery reports it.
      expect((await stateOf(id)).state, JobState.running);
      expect(await JobEngine(repository: jobs, handlers: [stuck]).recover(), 1);
      expect((await stateOf(id)).state, JobState.interrupted);
    });

    test('rejects unknown kinds', () {
      expect(() => engine.submit(kind: 'nope', title: 'x'), throwsArgumentError);
    });
  });
}
