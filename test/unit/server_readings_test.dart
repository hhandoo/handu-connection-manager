import 'package:flutter_test/flutter_test.dart';
import 'package:handu_connection_manager/domain/entities/server_metrics.dart';
import 'package:handu_connection_manager/domain/services/server_readings.dart';

CpuTimes times(int busy, int idle, {int iowait = 0, int steal = 0}) =>
    CpuTimes(user: busy, nice: 0, system: 0, idle: idle, iowait: iowait, steal: steal);

ProcessStat proc(int pid, {int ticks = 0, int start = 100, int rss = 10, int? uid = 1000, String name = 'p'}) =>
    ProcessStat(
      pid: pid,
      ppid: 1,
      name: name,
      state: 'S',
      cpuTicks: ticks,
      startTicks: start,
      rssPages: rss,
      virtualBytes: 1 << 20,
      uid: uid,
    );

ProbeSnapshot snap({
  required double uptime,
  CpuStat? cpu,
  List<NetCounters> network = const [],
  Set<String>? physical,
  List<ProcessStat>? processes,
  DateTime? at,
}) => ProbeSnapshot(
  at: at ?? DateTime(2026),
  uptime: Duration(microseconds: (uptime * 1e6).round()),
  cpu: cpu,
  network: network,
  physicalInterfaces: physical,
  processes: processes,
);

NetCounters net(String name, int rx, int tx) => NetCounters(name: name, rxBytes: rx, txBytes: tx);

void main() {
  const facts = HostFacts(kernelName: 'Linux', cpuCount: 2, pageSize: 4096, clockTicks: 100, users: {1000: 'deploy'});

  test('the first snapshot has values but no rates', () {
    final r = ServerReadings.between(
      null,
      snap(
        uptime: 10,
        cpu: CpuStat(total: times(10, 90)),
        network: [net('eth0', 100, 100)],
        processes: [proc(1)],
      ),
      facts,
    );
    expect((r.cpuPercent, r.rxPerSecond, r.restarted), (null, null, false));
    expect(r.processes!.single.cpuPercent, isNull);
    expect(r.processes!.single.memoryBytes, 10 * 4096);
  });

  test('CPU: busy share overall and per processor, steal and I/O wait', () {
    final before = snap(
      uptime: 10,
      cpu: CpuStat(total: times(100, 900), cores: [times(50, 450), times(50, 450)]),
    );
    final after = snap(
      uptime: 11,
      cpu: CpuStat(total: times(130, 940, iowait: 20, steal: 10), cores: [times(80, 470), times(50, 450)]),
    );
    final r = ServerReadings.between(before, after, facts);
    // 30 busy + 10 steal of 100 ticks; I/O wait counts as idle.
    expect(r.cpuPercent, closeTo(40, 1e-9));
    expect(r.stealPercent, closeTo(10, 1e-9));
    expect(r.ioWaitPercent, closeTo(20, 1e-9));
    expect(r.corePercents[0], closeTo(30 * 100 / 50, 1e-9));
    expect(r.corePercents[1], isNull, reason: 'its counters did not move');
    expect(ServerReadings.busyPercent(times(10, 10), times(5, 5)), isNull, reason: 'counters went back');
  });

  test('a restart (uptime went back) gives no rates', () {
    final before = snap(
      uptime: 1000,
      cpu: CpuStat(total: times(1000, 9000)),
      network: [net('eth0', 5000, 5000)],
    );
    final after = snap(
      uptime: 5,
      cpu: CpuStat(total: times(10, 90)),
      network: [net('eth0', 10, 10)],
    );
    final r = ServerReadings.between(before, after, facts);
    expect((r.restarted, r.cpuPercent, r.rxPerSecond), (true, null, null));
    expect(r.interfaces, isEmpty);
  });

  test('network rates use the server\'s clock, skip reset counters and count each packet once', () {
    final before = snap(
      uptime: 100,
      at: DateTime(2026, 1, 1, 0, 0, 0),
      network: [net('lo', 0, 0), net('eth0', 1000, 2000), net('docker0', 0, 0), net('eth1', 9000, 9000)],
    );
    final after = snap(
      uptime: 102,
      // The answer took 10 seconds to arrive; the server measured 2.
      at: DateTime(2026, 1, 1, 0, 0, 10),
      network: [net('lo', 500, 500), net('eth0', 3000, 6000), net('docker0', 800, 800), net('eth1', 10, 10)],
    );
    final r = ServerReadings.between(before, after, facts);
    expect(r.rxPerSecond, 1000, reason: 'eth0 only: lo and docker0 are not physical, eth1 was reset');
    expect(r.txPerSecond, 2000);
    expect(r.interfaces.map((i) => i.name), ['lo', 'eth0', 'docker0']);

    // A bridge over a network card: only the card counts.
    final bridged = ServerReadings.between(
      snap(uptime: 0, network: [net('br0', 0, 0), net('eno1', 0, 0)], physical: {'eno1'}),
      snap(uptime: 1, network: [net('br0', 700, 0), net('eno1', 700, 0)], physical: {'eno1'}),
      facts,
    );
    expect(bridged.rxPerSecond, 700);
  });

  test('which interfaces count towards the totals', () {
    for (final name in ['eth0', 'eno1', 'enp3s0', 'wlan0', 'ens5']) {
      expect(ServerReadings.countsTowardsTotal(name), isTrue, reason: name);
    }
    for (final name in [
      'lo',
      'docker0',
      'br-1a2b',
      'br0',
      'veth12ab',
      'virbr0',
      'tun0',
      'wg0',
      'tailscale0',
      'bond0',
    ]) {
      expect(ServerReadings.countsTowardsTotal(name), isFalse, reason: name);
    }
    expect(ServerReadings.countsTowardsTotal('br0', physical: {'br0'}), isTrue);
    expect(ServerReadings.countsTowardsTotal('eth0', physical: {'eno1'}), isFalse);
    expect(ServerReadings.countsTowardsTotal('eth0', physical: const {}), isTrue, reason: 'a container names none');
  });

  test('process CPU: share of one processor over the interval; reused ids and new processes have none', () {
    final before = snap(
      uptime: 10,
      cpu: CpuStat(total: times(0, 0), cores: [times(0, 0), times(0, 0)]),
      processes: [proc(1, ticks: 100), proc(2, ticks: 50), proc(3, ticks: 10, start: 100)],
    );
    final after = snap(
      uptime: 12,
      // 400 ticks over 2 processors: 200 ticks a processor.
      cpu: CpuStat(total: times(100, 300), cores: [times(50, 150), times(50, 150)]),
      processes: [
        proc(1, ticks: 300, rss: 5),
        proc(2, ticks: 50, rss: 50, uid: 0),
        proc(3, ticks: 20, start: 999),
        proc(4, ticks: 7, uid: null),
      ],
    );
    final r = ServerReadings.between(before, after, facts);
    final byPid = {for (final p in r.processes!) p.process.pid: p};
    expect(byPid[1]!.cpuPercent, closeTo(100, 1e-9), reason: '200 ticks of 200');
    expect(byPid[2]!.cpuPercent, 0);
    expect(byPid[3]!.cpuPercent, isNull, reason: 'the id was reused by a new process');
    expect(byPid[4]!.cpuPercent, isNull, reason: 'new');
    expect((byPid[1]!.user, byPid[2]!.user, byPid[4]!.user), ('deploy', '0', '?'));
    expect(r.processes!.map((p) => p.process.pid), [1, 2, 3, 4], reason: 'by CPU, then memory');
  });

  test('process CPU falls back to the server clock when /proc/stat is missing', () {
    final r = ServerReadings.between(
      snap(uptime: 10, processes: [proc(1, ticks: 0)]),
      snap(uptime: 12, processes: [proc(1, ticks: 100)]),
      facts,
    );
    // 100 ticks in 2 seconds at 100 ticks a second: half a processor.
    expect(r.processes!.single.cpuPercent, closeTo(50, 1e-9));
  });
}
