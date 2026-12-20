import 'dart:async';

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/data/database/app_database.dart';
import 'package:handu_link/data/repositories/drift_repositories.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/domain/interfaces/repositories.dart';
import 'package:handu_link/features/activity/activity_recorder.dart';
import 'package:handu_link/features/activity/retention.dart';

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
  late DriftSessionHistoryRepository history;

  setUp(() async {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    db = AppDatabase(NativeDatabase.memory());
    activity = DriftActivityRepository(db);
    jobs = DriftJobRepository(db);
    metrics = DriftMetricRepository(db);
    connections = DriftConnectionRepository(db);
    history = DriftSessionHistoryRepository(db);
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
    test('removes old activity and connection history, finished jobs with their logs, and old samples', () async {
      final now = DateTime(2026, 6, 1);
      for (final at in [now.subtract(const Duration(days: 100)), now.subtract(const Duration(days: 10))]) {
        await history.add(
          SessionHistoryEntry(
            id: 'h$at',
            connectionId: 'srv',
            host: 'web-1.lan',
            port: 22,
            username: 'deploy',
            startedAt: at,
            outcome: SessionOutcome.connected,
          ),
        );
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
      // Rows as versions with the job engine (0.2.0 to 0.3.0) wrote them.
      Future<void> job(String id, String state, DateTime updated) => db
          .into(db.jobs)
          .insert(
            JobsCompanion.insert(
              id: id,
              kind: 'k',
              title: id,
              state: state,
              executionMode: 'local',
              createdAt: updated,
              updatedAt: updated,
            ),
          );
      await job('old-done', 'completed', now.subtract(const Duration(days: 40)));
      await job('old-queued', 'queued', now.subtract(const Duration(days: 40)));
      await job('new-done', 'failed', now.subtract(const Duration(days: 1)));
      await db
          .into(db.jobLogs)
          .insert(JobLogsCompanion.insert(jobId: 'old-done', at: now, level: 'info', message: 'line'));
      Future<bool> stored(String id) async =>
          await (db.select(db.jobs)..where((t) => t.id.equals(id))).getSingleOrNull() != null;

      final service = RetentionService(
        activity: activity,
        history: history,
        jobs: jobs,
        metrics: metrics,
        settings: () => const AppSettings(),
        clock: () => now,
      );
      final r = await service.prune();
      expect((r.activity, r.history, r.jobs, r.metrics), (1, 1, 1, 1));
      expect(await activity.count(), 1);
      expect((await history.forConnection('srv')).single.startedAt, now.subtract(const Duration(days: 10)));
      expect(await stored('old-done'), isFalse);
      expect(await db.select(db.jobLogs).get(), isEmpty, reason: 'logs go with their job');
      expect(await stored('old-queued'), isTrue, reason: 'unfinished jobs are kept');
      expect(await stored('new-done'), isTrue);
      expect(await metrics.range('srv', DateTime(2000), now), hasLength(1));

      final short = RetentionService(
        activity: activity,
        history: history,
        jobs: jobs,
        metrics: metrics,
        settings: () => const AppSettings(activityRetentionDays: 5),
        clock: () => now,
      );
      final again = await short.prune();
      expect((again.activity, again.history), (1, 1), reason: 'connection history is kept as long as activity');
      expect(await history.forConnection('srv'), isEmpty);
    });

    test('stopping while a pass runs leaves no timer behind', () async {
      final gated = _GatedActivity(activity);
      final service = RetentionService(
        activity: gated,
        history: history,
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
}
