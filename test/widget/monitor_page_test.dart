import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:handu_link/app/app.dart';
import 'package:handu_link/app/router.dart';
import 'package:handu_link/core/security/private_files.dart';
import 'package:handu_link/core/utilities/cancellation.dart';
import 'package:handu_link/domain/entities/entities.dart';
import 'package:handu_link/features/server_monitoring/metrics_collector.dart';
import 'package:handu_link/features/server_monitoring/monitor_providers.dart';
import 'package:handu_link/features/server_monitoring/server_monitor.dart';
import 'package:handu_link/features/server_monitoring/ui/server_detail.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../support/app_harness.dart';
import '../support/fonts.dart';
import '../support/saving_file_picker.dart';
import '../support/test_env.dart';

/// A busy little web server: figures move a little with every reading, so
/// charts and sparklines have a shape.
class _Collector implements MetricsCollector {
  _Collector(this.seed);

  final int seed;
  final sections = <Set<ProbeSection>>[];
  int _n = 0;
  int _busy = 0;
  int _idle = 0;
  int _rx = 0;
  int _tx = 0;
  final _coreBusy = List.filled(4, 0), _coreIdle = List.filled(4, 0);
  static final _start = DateTime(2026, 12, 13, 14);

  @override
  String get label => 'fake';

  @override
  Future<HostFacts> facts({CancellationToken? cancel}) async => const HostFacts(
    kernelName: 'Linux',
    hostname: 'web-1',
    kernelRelease: '6.8.0-49-generic',
    machine: 'x86_64',
    osName: 'Ubuntu 24.04.1 LTS',
    cpuModel: 'AMD EPYC 7763 64-Core Processor',
    cpuCount: 4,
    vendor: 'QEMU',
    product: 'Standard PC (Q35 + ICH9, 2009)',
    biosVersion: '1.16.3',
    users: {0: 'root', 33: 'www-data', 1000: 'deploy'},
  );

  @override
  Future<ProbeSnapshot> snapshot(Set<ProbeSection> asked, {CancellationToken? cancel}) async {
    sections.add(asked);
    final n = _n++;
    final wave = math.sin((n + seed * 7) / 6);
    final busy = (40 + 25 * wave + seed * 5).round().clamp(2, 98);
    _busy += busy * 4;
    _idle += (100 - busy) * 4;
    _rx += 900000 + (400000 * wave).round();
    _tx += 120000 + (60000 * wave).round();
    for (var c = 0; c < 4; c++) {
      final share = (busy + (c - 1.5) * 30).round().clamp(1, 99);
      _coreBusy[c] += share;
      _coreIdle[c] += 100 - share;
    }
    return ProbeSnapshot(
      at: _start.add(Duration(seconds: 5 * n)),
      uptime: Duration(days: 12, seconds: 5 * n),
      cpu: CpuStat(
        total: CpuTimes(user: _busy, nice: 0, system: 0, idle: _idle, iowait: n * 3),
        cores: [for (var c = 0; c < 4; c++) CpuTimes(user: _coreBusy[c], nice: 0, system: 0, idle: _coreIdle[c])],
      ),
      memory: MemoryInfo(
        total: 8 << 30,
        available: (8 << 30) - (5 << 30) - (n % 7) * (40 << 20),
        swapTotal: 2 << 30,
        swapFree: (2 << 30) - (300 << 20),
      ),
      load: LoadAverage(1.2 + wave, 1.1, 0.9),
      network: [
        const NetCounters(name: 'lo', rxBytes: 1000, txBytes: 1000),
        NetCounters(name: 'eth0', rxBytes: _rx, txBytes: _tx, rxErrors: 3, rxDropped: 1250),
        NetCounters(name: 'docker0', rxBytes: _tx, txBytes: _rx ~/ 3),
        NetCounters(name: 'veth3f2a9c1-with-a-long-name', rxBytes: _tx ~/ 2, txBytes: _rx ~/ 9),
      ],
      physicalInterfaces: const {'eth0'},
      filesystems: const [
        FilesystemUsage(
          device: '/dev/sda1',
          mountPoint: '/',
          sizeBytes: 100 << 30,
          usedBytes: 61 << 30,
          availableBytes: 34 << 30,
          type: 'ext4',
          inodes: 6000000,
          inodesUsed: 900000,
        ),
        FilesystemUsage(
          device: '/dev/sdb1',
          mountPoint: '/var/lib/a-very-long-mount-point-name/for-container-volumes/that-goes-on',
          sizeBytes: 500 << 30,
          usedBytes: 452 << 30,
          availableBytes: 23 << 30,
          type: 'xfs',
        ),
        FilesystemUsage(
          device: '/dev/sda15',
          mountPoint: '/boot/efi',
          sizeBytes: 105 << 20,
          usedBytes: 6 << 20,
          availableBytes: 99 << 20,
          type: 'vfat',
        ),
        FilesystemUsage(
          device: 'tmpfs',
          mountPoint: '/run',
          sizeBytes: 800 << 20,
          usedBytes: 2 << 20,
          availableBytes: 798 << 20,
          type: 'tmpfs',
        ),
      ],
      temperatures: const [
        Temperature(source: 'coretemp', label: 'Package id 0', celsius: 61),
        Temperature(source: 'coretemp', label: 'Core 0', celsius: 58),
        Temperature(source: 'coretemp', label: 'Core 1', celsius: 88),
        Temperature(source: 'acpitz', label: 'acpitz', celsius: 40),
      ],
      processes: asked.contains(ProbeSection.processes)
          ? [
              for (var i = 0; i < 60; i++)
                ProcessStat(
                  pid: 100 + i,
                  ppid: i < 3 ? 2 : 1,
                  name: switch (i) {
                    0 => 'kworker/0:1',
                    3 => 'nginx',
                    4 => 'postgres',
                    5 => 'a-long-name-15c',
                    _ => 'worker-$i',
                  },
                  state: i == 4 ? 'R' : 'S',
                  cpuTicks: (n + 1) * (i == 4 ? 300 : i),
                  startTicks: 1000,
                  rssPages: i < 3 ? 0 : 1000 * (i + 1),
                  virtualBytes: i < 3 ? 0 : 1 << 30,
                  threads: i == 4 ? 12 : 1,
                  uid: i == 3 ? 33 : (i == 5 ? 4242 : 0),
                ),
            ]
          : null,
    );
  }
}

class _Source implements MonitorSource {
  final collectors = <String, _Collector>{};
  final opened = <String>[];
  int released = 0;

  @override
  Future<MonitorLink> open(ConnectionProfile profile) async {
    opened.add(profile.id);
    final c = collectors.putIfAbsent(profile.id, () => _Collector(collectors.length));
    return MonitorLink(c, () async => released++);
  }

  int get polls => collectors.values.fold(0, (n, c) => n + c.sections.length);
}

ConnectionProfile _server(String id, String name, {ExecutionPolicy policy = ExecutionPolicy.readOnly}) =>
    ConnectionProfile(
      id: id,
      name: name,
      host: '$name.example.com',
      username: 'deploy',
      executionPolicy: policy,
      createdAt: at,
      updatedAt: at,
    );

Future<void> _servers(TestEnv env) async {
  await env.connections.upsert(_server('web', 'web-1'));
  await env.connections.upsert(_server('db', 'db-primary-with-a-long-name-that-must-be-cut'));
  await env.connections.upsert(_server('off', 'legacy-box', policy: ExecutionPolicy.off));
}

void main() {
  setUpAll(loadAppFonts);

  void testApp(String name, Future<void> Function(WidgetTester tester) body) =>
      testWidgets(name, body, variant: TargetPlatformVariant.only(TargetPlatform.linux));

  void go(String path) => rootNavigatorKey.currentContext!.go(path);

  /// Writes pictures of the monitor to a folder, to look at:
  ///
  ///   flutter test --update-goldens --dart-define=MONITOR_SHOTS=/some/folder test/widget/monitor_page_test.dart
  Future<void> shot(String name) async {
    const dir = String.fromEnvironment('MONITOR_SHOTS');
    if (dir.isEmpty) return;
    await expectLater(find.byType(HanduLinkApp), matchesGoldenFile('$dir/$name.png'));
  }

  /// Scrolls a server's page until [target] is on screen: the page builds
  /// its sections as they scroll into view.
  Future<void> reveal(WidgetTester tester, Finder target) async {
    final detail = find.byType(ServerDetail);
    final page = find.descendant(of: detail, matching: find.byType(Scrollable)).first;
    await tester.scrollUntilVisible(
      find.descendant(of: detail, matching: target),
      300,
      scrollable: page,
    );
    await tester.pump(const Duration(milliseconds: 100));
  }

  /// Readings at the default interval of 5 seconds.
  Future<void> readings(WidgetTester tester, int count) async {
    for (var i = 0; i < count; i++) {
      await tester.pump(const Duration(seconds: 5));
    }
    await tester.pump(const Duration(milliseconds: 100));
  }

  const watching = AppSettings(monitoredServers: ['web', 'db', 'off']);

  testApp('nothing is watched at first, and nothing connects', (tester) async {
    final source = _Source();
    final env = await pumpApp(
      tester,
      location: '/monitor',
      before: _servers,
      overrides: [monitorSourceProvider.overrideWithValue(source)],
    );
    expect(find.text('No servers watched'), findsOneWidget);
    await tester.pump(const Duration(minutes: 1));
    expect(source.opened, isEmpty);
    expectNoOverflow(tester);

    // Watching a server: the dialog says what will run, and Off servers
    // cannot be chosen.
    await tester.tap(find.text('Watch a server').last);
    await settle(tester);
    expect(find.textContaining('runs read-only commands'), findsOneWidget);
    await tester.tap(find.text('Choose a server…'));
    await settle(tester);
    await tester.tap(find.text('legacy-box').last);
    await settle(tester);
    expect(find.textContaining('Commands from the app are off for this server'), findsOneWidget);
    expect(tester.widget<PrimaryButton>(find.widgetWithText(PrimaryButton, 'Watch')).onPressed, isNull);

    await tester.tap(find.text('legacy-box').last);
    await settle(tester);
    await tester.tap(find.text('web-1').last);
    await settle(tester);
    await tester.tap(find.widgetWithText(PrimaryButton, 'Watch'));
    await settle(tester);
    expect(find.text('web-1'), findsOneWidget);
    expect(source.opened, ['web']);
    await finish(tester, env);
  });

  testApp('the overview shows each watched server; an Off server is not connected to', (tester) async {
    final source = _Source();
    final env = await pumpApp(
      tester,
      location: '/monitor',
      settings: watching,
      before: _servers,
      overrides: [monitorSourceProvider.overrideWithValue(source)],
    );
    await readings(tester, 3);
    expect(find.text('web-1'), findsOneWidget);
    expect(find.text('Live'), findsNWidgets(2));
    expect(find.text('Off'), findsOneWidget);
    expect(find.textContaining('Commands from the app are off'), findsOneWidget);
    expect(source.opened.toSet(), {'web', 'db'});
    expect(find.textContaining('Ubuntu 24.04.1 LTS'), findsNWidgets(2));
    expectNoOverflow(tester);
    await shot('monitor-overview');

    // Leaving the page stops all polling and lets the connections go.
    go('/dashboard');
    await settle(tester);
    final polls = source.polls;
    await tester.pump(const Duration(minutes: 1));
    expect(source.polls, polls);
    expect(source.released, 2);
    await finish(tester, env);
  });

  testApp('a server in full: figures, charts, disks, sensors, and processes only while shown', (tester) async {
    final source = _Source();
    final env = await pumpApp(
      tester,
      location: '/monitor?server=web',
      settings: watching,
      before: _servers,
      overrides: [monitorSourceProvider.overrideWithValue(source)],
    );
    await readings(tester, 40);
    expect(source.opened, ['web'], reason: 'only the server shown is polled');
    expect(find.text('web-1'), findsWidgets);
    for (final title in ['CPU', 'Memory', 'Network', 'Load average']) {
      expect(find.text(title), findsWidgets, reason: title);
    }
    expectNoOverflow(tester);
    await shot('monitor-server');
    for (final title in ['System', 'Processors', 'Disks', 'Network interfaces', 'Temperatures']) {
      await reveal(tester, find.text(title));
    }
    expect(find.text('Ubuntu 24.04.1 LTS (Linux 6.8.0-49-generic, x86_64)'), findsOneWidget);
    expect(find.text('AMD EPYC 7763 64-Core Processor'), findsOneWidget);
    expect(find.text('Logical processors'), findsOneWidget);
    expect(find.text('8.0 GB'), findsOneWidget);
    expect(find.text('2.0 GB'), findsWidgets);
    expect(find.text('QEMU Standard PC (Q35 + ICH9, 2009)'), findsOneWidget);
    expect(find.text('1.16.3'), findsOneWidget);
    for (var c = 1; c <= 4; c++) {
      final cell = tester.getSemantics(find.bySemanticsLabel('Processor $c'));
      expect(cell.value, matches(RegExp(r'^[0-9.]+%$')), reason: 'processor $c');
    }
    expect(find.text('3 errors, 1,250 dropped since it came up'), findsOneWidget);
    expect(find.textContaining('since it came up'), findsOneWidget, reason: 'only eth0 had errors');
    expect(find.text('/boot/efi'), findsOneWidget);
    expect(find.text('/run'), findsNothing, reason: 'tmpfs is hidden until asked for');
    expect(find.textContaining('eth0'), findsOneWidget);
    expect(find.text('88 °C'), findsOneWidget);
    expect(source.collectors['web']!.sections.last, isNot(contains(ProbeSection.processes)));
    expectNoOverflow(tester);
    await shot('monitor-resources');

    await reveal(tester, find.text('Show processes'));
    await tester.tap(find.text('Show processes'));
    await readings(tester, 1);
    expect(source.collectors['web']!.sections.last, contains(ProbeSection.processes));
    await reveal(tester, find.text('nginx'));
    expect(find.text('nginx'), findsOneWidget);
    expect(find.text('www-data'), findsOneWidget);
    expect(find.text('4242'), findsOneWidget, reason: 'a uid without a local account');
    expect(find.text('kworker/0:1'), findsNothing, reason: 'kernel threads are hidden by default');
    expectNoOverflow(tester);
    await shot('monitor-processes');

    await tester.tap(find.text('Hide processes'));
    await readings(tester, 1);
    expect(source.collectors['web']!.sections.last, isNot(contains(ProbeSection.processes)));

    // Pause keeps the figures and stops polling.
    await tester.scrollUntilVisible(
      find.text('Pause'),
      -300,
      scrollable: find.descendant(of: find.byType(ServerDetail), matching: find.byType(Scrollable)).first,
    );
    await tester.ensureVisible(find.text('Pause'));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tap(find.text('Pause'));
    await settle(tester);
    expect(find.text('Paused'), findsOneWidget);
    final polls = source.polls;
    await readings(tester, 6);
    expect(source.polls, polls);
    await tester.tap(find.text('Resume'));
    await settle(tester);
    expect(source.polls, polls + 1);
    await finish(tester, env);
  });

  testApp('the time range is one choice of several, and the chosen one is marked', (tester) async {
    final env = await pumpApp(
      tester,
      location: '/monitor?server=web',
      settings: watching,
      before: _servers,
      overrides: [monitorSourceProvider.overrideWithValue(_Source())],
    );
    await readings(tester, 2);
    Toggle range(String label) => tester.widget<Toggle>(find.widgetWithText(Toggle, label));
    expect(find.byType(SecondaryButton), findsNothing, reason: 'no do-nothing button marks the choice');
    expect(range('Live').value, isTrue);
    expect(range('1 hour').value, isFalse);
    await tester.tap(find.widgetWithText(Toggle, '1 hour'));
    await settle(tester);
    expect(range('Live').value, isFalse);
    expect(range('1 hour').value, isTrue);
    await finish(tester, env);
  });

  testApp('exported figures are saved readable by this user only', (tester) async {
    final picker = SavingFilePicker.install(tester);
    final env = await pumpApp(
      tester,
      location: '/monitor?server=web',
      settings: watching,
      before: _servers,
      overrides: [monitorSourceProvider.overrideWithValue(_Source())],
    );
    await readings(tester, 3);
    await tester.tap(find.text('Export…'));
    await settle(tester);
    await tester.tap(find.text('Save…'));
    await settle(tester);
    expect(picker.saved.single, endsWith('.csv'));
    if (PrivateFiles.applies) expect(await picker.modeOfSaved(tester), 0x180);
    await finish(tester, env);
  });

  testApp('saved figures stay on screen while newer ones are read', (tester) async {
    final source = _Source();
    final env = await pumpApp(
      tester,
      location: '/monitor?server=web',
      settings: watching,
      before: _servers,
      overrides: [monitorSourceProvider.overrideWithValue(source)],
    );
    await readings(tester, 2);
    await reveal(tester, find.text('1 hour'));
    await tester.tap(find.text('1 hour'));
    await readings(tester, 1);
    // Several minutes, each saving another sample to read back: what is on
    // screen stays while they are read.
    final reading = <int>[];
    for (var i = 0; i < 40; i++) {
      await tester.pump(const Duration(seconds: 5));
      if (find.text('Reading saved figures…').evaluate().isNotEmpty) reading.add(i * 5);
    }
    expect(source.polls, greaterThan(30));
    expect(reading, isEmpty);
    await finish(tester, env);
  });

  testApp('nothing is polled while the app is hidden', (tester) async {
    final source = _Source();
    final env = await pumpApp(
      tester,
      location: '/monitor',
      settings: watching,
      before: _servers,
      overrides: [monitorSourceProvider.overrideWithValue(source)],
    );
    await readings(tester, 1);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.hidden);
    await settle(tester);
    final polls = source.polls;
    await readings(tester, 12);
    expect(source.polls, polls);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await settle(tester);
    expect(source.polls, greaterThan(polls));
    await finish(tester, env);
  });

  testApp('comparing draws saved figures of several servers without connecting', (tester) async {
    final source = _Source();
    final end = DateTime.now();
    final env = await pumpApp(
      tester,
      location: '/monitor?compare=web,db',
      settings: watching,
      before: (env) async {
        await _servers(env);
        final metrics = env.metrics;
        for (var i = 0; i < 50; i++) {
          for (final (j, id) in ['web', 'db'].indexed) {
            await metrics.add(
              MetricSample(
                connectionId: id,
                at: end.subtract(Duration(minutes: 50 - i)),
                cpuPercent: 20 + 15 * j + 10 * math.sin(i / 5),
                memoryUsed: (3 + j) << 30,
                memoryTotal: 8 << 30,
              ),
            );
          }
        }
      },
      overrides: [monitorSourceProvider.overrideWithValue(source)],
    );
    await tester.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
    await settle(tester);
    expect(find.text('Compare servers'), findsOneWidget);
    expect(find.text('web-1'), findsWidgets);
    expect(find.text('CPU use'), findsOneWidget);
    expect(find.text('No saved figures for this period'), findsNothing);
    expect(source.opened, isEmpty, reason: 'comparing reads saved figures only');
    expectNoOverflow(tester);
    await shot('monitor-compare');
    await finish(tester, env);
  });

  testApp('the light theme', (tester) async {
    final source = _Source();
    final env = await pumpApp(
      tester,
      location: '/monitor',
      settings: const AppSettings(monitoredServers: ['web', 'db', 'off'], themePreference: ThemePreference.light),
      before: _servers,
      overrides: [monitorSourceProvider.overrideWithValue(source)],
    );
    await readings(tester, 3);
    expectNoOverflow(tester);
    await shot('monitor-light-overview');
    go('/monitor?server=web');
    await readings(tester, 30);
    expectNoOverflow(tester);
    await shot('monitor-light-server');
    await finish(tester, env);
  });

  testWidgets('the monitor fits a phone, in the dark theme too', (tester) async {
    final source = _Source();
    final env = await pumpApp(
      tester,
      size: const Size(360, 740),
      location: '/monitor',
      settings: const AppSettings(monitoredServers: ['web', 'db', 'off'], themePreference: ThemePreference.dark),
      before: _servers,
      overrides: [monitorSourceProvider.overrideWithValue(source)],
    );
    await readings(tester, 3);
    expectNoOverflow(tester);
    await shot('monitor-phone-overview');

    go('/monitor?server=db');
    await readings(tester, 12);
    expectNoOverflow(tester);
    await shot('monitor-phone-server');
    await reveal(tester, find.text('Processors'));
    expectNoOverflow(tester);
    await shot('monitor-phone-resources');
    await reveal(tester, find.text('Show processes'));
    await tester.tap(find.text('Show processes'));
    await readings(tester, 1);
    await reveal(tester, find.text('nginx'));
    expectNoOverflow(tester);
    await shot('monitor-phone-processes');
    await finish(tester, env);
  }, variant: TargetPlatformVariant.only(TargetPlatform.linux));
}
