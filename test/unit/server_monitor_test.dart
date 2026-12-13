import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_connection_manager/core/errors/app_exception.dart';
import 'package:handu_connection_manager/core/utilities/cancellation.dart';
import 'package:handu_connection_manager/domain/entities/entities.dart';
import 'package:handu_connection_manager/domain/interfaces/repositories.dart';
import 'package:handu_connection_manager/domain/protocols/reconnect_policy.dart';
import 'package:handu_connection_manager/features/server_monitoring/metrics_collector.dart';
import 'package:handu_connection_manager/features/server_monitoring/server_monitor.dart';

const _linux = HostFacts(kernelName: 'Linux', cpuCount: 2, pageSize: 4096, clockTicks: 100, users: {0: 'root'});

/// Counters that move by [busy] busy ticks in every hundred per poll (one
/// after another, round and round) and 1000 bytes received per poll.
class _FakeCollector implements MetricsCollector {
  _FakeCollector(this.clock);

  final DateTime Function() clock;
  late final DateTime _boot = clock().subtract(const Duration(hours: 1));
  HostFacts factsValue = _linux;
  List<int> busy = const [25];
  Duration delay = Duration.zero;
  final failures = <Object>[];
  final sections = <Set<ProbeSection>>[];
  int factsCalls = 0;
  int _inFlight = 0;
  int maxInFlight = 0;
  int _busyTicks = 0;
  int _idleTicks = 0;
  int _rx = 0;

  @override
  String get label => 'fake';

  @override
  Future<HostFacts> facts({CancellationToken? cancel}) async {
    factsCalls++;
    return factsValue;
  }

  @override
  Future<ProbeSnapshot> snapshot(Set<ProbeSection> asked, {CancellationToken? cancel}) async {
    sections.add(asked);
    _inFlight++;
    maxInFlight = _inFlight > maxInFlight ? _inFlight : maxInFlight;
    try {
      if (delay > Duration.zero) await Future<void>.delayed(delay);
      if (failures.isNotEmpty) throw failures.removeAt(0);
      final b = busy[(sections.length - 1) % busy.length];
      _busyTicks += b;
      _idleTicks += 100 - b;
      _rx += 1000;
      final now = clock();
      return ProbeSnapshot(
        at: now,
        uptime: now.difference(_boot),
        cpu: CpuStat(
          total: CpuTimes(user: _busyTicks, nice: 0, system: 0, idle: _idleTicks),
        ),
        memory: MemoryInfo(total: 1000, available: 1000 - sections.length),
        load: const LoadAverage(0.5, 0.4, 0.3),
        network: [NetCounters(name: 'eth0', rxBytes: _rx, txBytes: 0)],
        physicalInterfaces: const {'eth0'},
        filesystems: const [
          FilesystemUsage(
            device: '/dev/sda1',
            mountPoint: '/',
            sizeBytes: 100,
            usedBytes: 40,
            availableBytes: 60,
            type: 'ext4',
          ),
          FilesystemUsage(
            device: 'tmpfs',
            mountPoint: '/run',
            sizeBytes: 10,
            usedBytes: 1,
            availableBytes: 9,
            type: 'tmpfs',
          ),
        ],
        temperatures: const [
          Temperature(source: 'coretemp', label: 'Core 0', celsius: 51),
          Temperature(source: 'coretemp', label: 'Core 1', celsius: 57),
        ],
        processes: asked.contains(ProbeSection.processes)
            ? const [
                ProcessStat(
                  pid: 1,
                  ppid: 0,
                  name: 'init',
                  state: 'S',
                  cpuTicks: 0,
                  startTicks: 1,
                  rssPages: 1,
                  virtualBytes: 1,
                  uid: 0,
                ),
              ]
            : null,
      );
    } finally {
      _inFlight--;
    }
  }
}

class _FakeSource implements MonitorSource {
  _FakeSource(this.collector);

  final _FakeCollector collector;
  final failures = <Object>[];
  int opened = 0;
  int released = 0;

  @override
  Future<MonitorLink> open(ConnectionProfile profile) async {
    opened++;
    if (failures.isNotEmpty) throw failures.removeAt(0);
    return MonitorLink(collector, () async => released++);
  }
}

class _MemoryHistory implements MetricRepository {
  final samples = <MetricSample>[];
  bool broken = false;

  @override
  Future<void> add(MetricSample sample) async {
    if (broken) throw StateError('disk full');
    samples.add(sample);
  }

  @override
  Future<List<MetricSample>> range(String connectionId, DateTime from, DateTime to) async => [
    for (final s in samples)
      if (s.connectionId == connectionId && !s.at.isBefore(from) && !s.at.isAfter(to)) s,
  ];

  @override
  Future<int> deleteBefore(DateTime cutoff) async => 0;
}

class _Rig {
  _Rig(WidgetTester tester, {Duration interval = const Duration(seconds: 5), Duration? window}) {
    DateTime clock() => tester.binding.clock.now();
    collector = _FakeCollector(clock);
    source = _FakeSource(collector);
    monitor = ServerMonitor(
      connectionId: 'srv',
      loadProfile: () async => profile,
      source: source,
      history: history,
      interval: interval,
      window: window ?? const Duration(minutes: 15),
      reconnect: const ReconnectPolicy(
        maxAttempts: 100,
        initialDelay: Duration(seconds: 5),
        maxDelay: Duration(seconds: 40),
        jitter: 0,
      ),
      clock: clock,
    );
    _subscription = monitor.changes.listen(phases.add, onDone: () => closed = true);
  }

  late final _FakeCollector collector;
  late final _FakeSource source;
  final history = _MemoryHistory();
  late final ServerMonitor monitor;
  ConnectionProfile? profile = ConnectionProfile(
    id: 'srv',
    name: 'web-1',
    host: 'web-1.lan',
    username: 'deploy',
    createdAt: DateTime(2026),
    updatedAt: DateTime(2026),
  );
  final phases = <MonitorState>[];
  bool closed = false;
  late final StreamSubscription<MonitorState> _subscription;

  MonitorState get state => monitor.state;

  /// Disposes the monitor and lets any slow fake call finish, so that no
  /// timer outlives the test.
  Future<void> finish(WidgetTester tester) async {
    await monitor.dispose();
    await tester.pump(const Duration(minutes: 2));
    // Not awaited: on a finished stream it returns a future of the root
    // zone, which never completes under the test's fake time.
    unawaited(_subscription.cancel());
  }
}

void main() {
  testWidgets('nothing runs before start; then it polls every interval from the start of each poll', (tester) async {
    final rig = _Rig(tester, window: const Duration(seconds: 20));
    await tester.pump(const Duration(minutes: 1));
    expect(rig.source.opened, 0);
    expect(rig.state.phase, MonitorPhase.idle);

    rig.monitor.start();
    await tester.pump(Duration.zero);
    expect(rig.state.phase, MonitorPhase.live);
    expect(rig.source.opened, 1);
    expect(rig.collector.factsCalls, 1);
    expect(rig.state.facts?.kernelName, 'Linux');
    expect(rig.state.latest?.cpuPercent, isNull, reason: 'the first snapshot has nothing to compare with');
    expect(rig.phases.map((s) => s.phase), [MonitorPhase.connecting, MonitorPhase.live]);

    await tester.pump(const Duration(seconds: 5));
    expect(rig.collector.sections, hasLength(2));
    expect(rig.state.latest?.cpuPercent, closeTo(25, 1e-9));
    expect(rig.state.latest?.rxPerSecond, closeTo(200, 1e-9), reason: '1000 bytes in 5 seconds');

    await tester.pump(const Duration(seconds: 4));
    expect(rig.collector.sections, hasLength(2), reason: 'not before the interval');
    await tester.pump(const Duration(seconds: 1));
    expect(rig.collector.sections, hasLength(3));

    await tester.pump(const Duration(seconds: 60));
    expect(rig.collector.sections, hasLength(15));
    expect(rig.collector.factsCalls, 1, reason: 'facts are read once');
    expect(rig.source.opened, 1, reason: 'one connection for all polls');
    // A 20-second window at 5 seconds: the newest reading and four before it.
    expect(rig.state.recent, hasLength(5));
    expect(rig.state.recent.last.at, rig.state.latest!.at);
    await rig.finish(tester);
  });

  testWidgets('a slow poll is never overlapped; the next starts soon after it ends', (tester) async {
    final rig = _Rig(tester)..collector.delay = const Duration(seconds: 7);
    rig.monitor.start();
    await tester.pump(const Duration(seconds: 30));
    expect(rig.collector.maxInFlight, 1);
    // Starts at 0, 7.5, 15, 22.5 and 30 seconds.
    expect(rig.collector.sections, hasLength(5));
    await rig.finish(tester);
  });

  testWidgets('pause stops polling but keeps the connection; resume goes on at once', (tester) async {
    final rig = _Rig(tester);
    rig.monitor.start();
    await tester.pump(const Duration(seconds: 5));
    expect(rig.collector.sections, hasLength(2));

    rig.monitor.pause();
    await tester.pump(Duration.zero);
    expect(rig.state.phase, MonitorPhase.paused);
    expect(rig.state.latest, isNotNull, reason: 'the last figures stay on screen');
    await tester.pump(const Duration(minutes: 2));
    expect(rig.collector.sections, hasLength(2));
    expect(rig.source.released, 0);

    rig.monitor.resume();
    await tester.pump(Duration.zero);
    expect(rig.state.phase, MonitorPhase.live);
    expect(rig.collector.sections, hasLength(3));
    expect(rig.source.opened, 1, reason: 'no new login after a pause');
    await rig.finish(tester);
    expect(rig.source.released, 1);
    expect(rig.closed, isTrue);
  });

  testWidgets('nothing is polled while the app is hidden', (tester) async {
    final rig = _Rig(tester);
    rig.monitor.hidden = true;
    rig.monitor.start();
    await tester.pump(const Duration(minutes: 1));
    expect(rig.source.opened, 0, reason: 'started hidden: not even a connection');

    rig.monitor.hidden = false;
    await tester.pump(Duration.zero);
    expect(rig.state.phase, MonitorPhase.live);
    expect(rig.collector.sections, hasLength(1));

    rig.monitor.hidden = true;
    await tester.pump(const Duration(minutes: 1));
    expect(rig.state.phase, MonitorPhase.paused);
    expect(rig.collector.sections, hasLength(1));

    rig.monitor
      ..hidden = false
      ..pause();
    await tester.pump(const Duration(minutes: 1));
    expect(rig.collector.sections, hasLength(1), reason: 'shown again but paused by the user');
    await rig.finish(tester);
  });

  testWidgets('a server whose policy is Off is not even connected to; retry checks again', (tester) async {
    final rig = _Rig(tester);
    rig.profile = ConnectionProfile(
      id: 'srv',
      name: 'web-1',
      host: 'web-1.lan',
      username: 'deploy',
      executionPolicy: ExecutionPolicy.off,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    rig.monitor.start();
    await tester.pump(const Duration(minutes: 1));
    expect(rig.state.phase, MonitorPhase.notAllowed);
    expect(rig.state.stopped, isTrue);
    expect(rig.state.error?.kind, FailureKind.notAllowed);
    expect(rig.source.opened, 0);

    rig.profile = ConnectionProfile(
      id: 'srv',
      name: 'web-1',
      host: 'web-1.lan',
      username: 'deploy',
      executionPolicy: ExecutionPolicy.readOnly,
      createdAt: DateTime(2026),
      updatedAt: DateTime(2026),
    );
    rig.monitor.retry();
    await tester.pump(Duration.zero);
    expect(rig.state.phase, MonitorPhase.live);
    expect(rig.state.error, isNull);
    await rig.finish(tester);
  });

  testWidgets('a deleted server stops the monitor with a clear message', (tester) async {
    final rig = _Rig(tester)..profile = null;
    rig.monitor.start();
    await tester.pump(const Duration(minutes: 1));
    expect(rig.state.phase, MonitorPhase.failed);
    expect(rig.state.error?.kind, FailureKind.notFound);
    expect(rig.state.stopped, isTrue);
    expect(rig.source.opened, 0);
    await rig.finish(tester);
  });

  testWidgets('a dropped connection is tried again after growing waits, with a new connection', (tester) async {
    final rig = _Rig(tester);
    rig.monitor.start();
    await tester.pump(Duration.zero);
    final first = rig.state.latest!;

    rig.collector.failures.addAll([
      AppException(FailureKind.disconnected, 'Connection lost'),
      AppException(FailureKind.network, 'No route to host'),
    ]);
    rig.source.failures.add(AppException(FailureKind.timeout, 'Timed out'));
    // The poll at 5 s fails: 5 s to wait, the link released.
    await tester.pump(const Duration(seconds: 5));
    expect(rig.state.phase, MonitorPhase.failed);
    expect(rig.state.error?.kind, FailureKind.disconnected);
    expect(rig.state.retryAt, rig.state.latest!.at.add(const Duration(seconds: 10)));
    expect(rig.state.latest, same(first), reason: 'the last figures stay');
    expect(rig.state.stopped, isFalse);
    expect(rig.source.released, 1);

    // At 10 s: connecting fails (timeout), next wait 10 s.
    await tester.pump(const Duration(seconds: 5));
    expect(rig.source.opened, 2);
    expect(rig.state.error?.kind, FailureKind.timeout);
    // At 20 s: connects, the poll fails (network), next wait 20 s.
    await tester.pump(const Duration(seconds: 10));
    expect(rig.source.opened, 3);
    expect(rig.state.error?.kind, FailureKind.network);
    await tester.pump(const Duration(seconds: 19));
    expect(rig.source.opened, 3);
    // At 40 s: back.
    await tester.pump(const Duration(seconds: 1));
    expect(rig.source.opened, 4);
    expect(rig.state.phase, MonitorPhase.live);
    expect(rig.state.error, isNull);
    expect(rig.state.latest?.cpuPercent, isNull, reason: 'rates start again on a new connection');
    await tester.pump(const Duration(seconds: 5));
    expect(rig.state.latest?.cpuPercent, isNotNull);
    await rig.finish(tester);
  });

  testWidgets('a refused login stops until retry, without trying again on its own', (tester) async {
    final rig = _Rig(tester);
    rig.source.failures.add(AppException(FailureKind.authentication, 'Permission denied'));
    rig.monitor.start();
    await tester.pump(const Duration(minutes: 5));
    expect(rig.state.phase, MonitorPhase.failed);
    expect(rig.state.stopped, isTrue);
    expect(rig.state.retryAt, isNull);
    expect(rig.source.opened, 1);

    rig.monitor.retry();
    await tester.pump(Duration.zero);
    expect(rig.source.opened, 2);
    expect(rig.state.phase, MonitorPhase.live);
    await rig.finish(tester);
  });

  testWidgets('a server that is not Linux is reported, with what it is, and not polled', (tester) async {
    final rig = _Rig(tester);
    rig.collector.factsValue = const HostFacts(kernelName: 'FreeBSD');
    rig.monitor.start();
    await tester.pump(const Duration(minutes: 1));
    expect(rig.state.phase, MonitorPhase.unsupported);
    expect(rig.state.facts?.kernelName, 'FreeBSD');
    expect(rig.state.error?.message, contains('FreeBSD'));
    expect(rig.collector.sections, isEmpty);
    expect(rig.source.released, 1);
    await rig.finish(tester);
  });

  testWidgets('processes are read only while asked for, and not kept in the live window', (tester) async {
    final rig = _Rig(tester);
    rig.monitor.start();
    await tester.pump(Duration.zero);
    expect(rig.collector.sections.last, isNot(contains(ProbeSection.processes)));

    rig.monitor.processes = true;
    await tester.pump(Duration.zero);
    expect(rig.collector.sections, hasLength(2), reason: 'read at once, not at the next interval');
    expect(rig.collector.sections.last, contains(ProbeSection.processes));
    expect(rig.state.latest?.processes, hasLength(1));
    expect(rig.state.recent.last.processes, isNull);
    expect(rig.state.recent.last.snapshot.processes, isNull);

    rig.monitor.processes = false;
    await tester.pump(const Duration(seconds: 5));
    expect(rig.collector.sections.last, isNot(contains(ProbeSection.processes)));
    await rig.finish(tester);
  });

  testWidgets('a new interval applies to the next poll; it is never under two seconds', (tester) async {
    final rig = _Rig(tester);
    rig.monitor.start();
    await tester.pump(Duration.zero);
    rig.monitor.interval = const Duration(seconds: 30);
    await tester.pump(const Duration(seconds: 29));
    expect(rig.collector.sections, hasLength(1));
    await tester.pump(const Duration(seconds: 1));
    expect(rig.collector.sections, hasLength(2));

    rig.monitor.interval = const Duration(milliseconds: 10);
    expect(rig.monitor.interval, ServerMonitor.shortestInterval);
    await rig.finish(tester);
  });

  testWidgets('history: one sample a minute, CPU and network averaged, the rest as last read', (tester) async {
    final rig = _Rig(tester, interval: const Duration(seconds: 10));
    rig.collector.busy = const [10, 30];
    rig.monitor.start();
    // Polls at 0, 10, ... 150 s: minutes 0 and 1 complete, minute 2 open.
    await tester.pump(const Duration(seconds: 150));
    expect(rig.history.samples, hasLength(2));
    expect(rig.state.samplesWritten, 2);

    for (final sample in rig.history.samples) {
      final minute = sample.at.millisecondsSinceEpoch ~/ 60000;
      final readings = [
        for (final r in rig.state.recent)
          if (r.at.millisecondsSinceEpoch ~/ 60000 == minute) r,
      ];
      expect(readings, isNotEmpty);
      double? mean(Iterable<double?> values) {
        final v = values.whereType<double>().toList();
        return v.isEmpty ? null : v.reduce((a, b) => a + b) / v.length;
      }

      expect(sample.connectionId, 'srv');
      expect(sample.at, readings.last.at);
      expect(sample.cpuPercent, closeTo(mean(readings.map((r) => r.cpuPercent))!, 1e-9));
      expect(sample.networkRx, closeTo(mean(readings.map((r) => r.rxPerSecond))!, 1e-9));
      expect(sample.memoryUsed, readings.last.memory!.used);
      expect(sample.memoryTotal, 1000);
      expect(sample.load1, 0.5);
      expect(sample.extra['temperatureMax'], 57);
      expect(sample.extra['uptimeSeconds'], readings.last.uptime!.inSeconds);
      expect(sample.extra['filesystems'], [
        {'mount': '/', 'used': 40, 'size': 100},
      ], reason: 'tmpfs is left out');
    }
    expect(rig.history.samples.last.cpuPercent, closeTo(20, 1e-9), reason: 'six polls of 10 and 30 percent');

    // A pause saves the minute in progress; so does the end.
    rig.monitor.pause();
    await tester.pump(Duration.zero);
    expect(rig.history.samples, hasLength(3));
    rig.monitor.resume();
    await tester.pump(const Duration(seconds: 10));
    await rig.finish(tester);
    expect(rig.history.samples, hasLength(4));
  });

  testWidgets('a sample that cannot be saved is logged and polling goes on', (tester) async {
    final rig = _Rig(tester);
    rig.history.broken = true;
    rig.monitor.start();
    await tester.pump(const Duration(minutes: 3));
    expect(rig.state.phase, MonitorPhase.live);
    expect(rig.state.samplesWritten, 0);
    expect(rig.collector.sections.length, greaterThan(30));
    await rig.finish(tester);
  });

  testWidgets('disposing during a poll leaves nothing running and no connection held', (tester) async {
    final rig = _Rig(tester)..collector.delay = const Duration(seconds: 3);
    rig.monitor.start();
    await tester.pump(const Duration(seconds: 1));
    await rig.monitor.dispose();
    await tester.pump(const Duration(minutes: 1));
    expect(rig.source.released, 1);
    expect(rig.collector.sections, hasLength(1));
    expect(rig.closed, isTrue);
    rig.monitor
      ..start()
      ..retry()
      ..resume();
    await rig.finish(tester);
    expect(rig.source.opened, 1);
  });
}
