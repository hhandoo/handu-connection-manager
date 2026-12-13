import '../entities/server_metrics.dart';

/// Works out rates and percentages from two snapshots of the same server.
///
/// Time is measured with the server's own uptime, so network delays do not
/// distort rates; when uptime went back the server restarted and no rates
/// are given. Counters that went back (a reset interface, a reused process
/// id) are skipped rather than shown as huge or negative numbers.
abstract final class ServerReadings {
  /// [before] is the previous snapshot of the same server, or null for the
  /// first one.
  static ServerReading between(ProbeSnapshot? before, ProbeSnapshot after, HostFacts facts) {
    final restarted = before != null && before.uptime != null && after.uptime != null && after.uptime! < before.uptime!;
    final usable = before != null && !restarted ? before : null;
    final seconds = usable == null ? null : _seconds(usable, after);

    double? cpu, steal, ioWait;
    var cores = <double?>[];
    final a = usable?.cpu, b = after.cpu;
    if (a != null && b != null) {
      cpu = busyPercent(a.total, b.total);
      final total = b.total.total - a.total.total;
      if (total > 0) {
        steal = _share(b.total.steal - a.total.steal, total);
        ioWait = _share(b.total.iowait - a.total.iowait, total);
      }
      if (a.cores.length == b.cores.length) {
        cores = [for (var i = 0; i < b.cores.length; i++) busyPercent(a.cores[i], b.cores[i])];
      }
    }

    final rates = <NetRate>[];
    double? rx, tx;
    if (usable != null && seconds != null && seconds > 0) {
      final previous = {for (final n in usable.network) n.name: n};
      for (final n in after.network) {
        final p = previous[n.name];
        if (p == null) continue;
        final dRx = n.rxBytes - p.rxBytes, dTx = n.txBytes - p.txBytes;
        if (dRx < 0 || dTx < 0) continue;
        final rate = NetRate(name: n.name, rxPerSecond: dRx / seconds, txPerSecond: dTx / seconds);
        rates.add(rate);
        if (countsTowardsTotal(n.name, physical: after.physicalInterfaces)) {
          rx = (rx ?? 0) + rate.rxPerSecond;
          tx = (tx ?? 0) + rate.txPerSecond;
        }
      }
    }

    return ServerReading(
      snapshot: after,
      cpuPercent: cpu,
      corePercents: cores,
      stealPercent: steal,
      ioWaitPercent: ioWait,
      rxPerSecond: rx,
      txPerSecond: tx,
      interfaces: rates,
      processes: after.processes == null ? null : _processes(usable, after, facts, seconds),
      restarted: restarted,
    );
  }

  /// Busy share between two readings of the same counters, 0 to 100; null
  /// when they did not advance or went back.
  static double? busyPercent(CpuTimes before, CpuTimes after) {
    final total = after.total - before.total;
    final idle = after.idleAll - before.idleAll;
    if (total <= 0 || idle < 0 || idle > total) return null;
    return (total - idle) * 100 / total;
  }

  /// Whether [name] is added to the totals. Traffic through a bridge, bond,
  /// veth pair or tunnel also crosses a device-backed interface, so only
  /// those count when the server named any ([physical]); otherwise (inside
  /// a container) all but loopback and interfaces named like virtual ones.
  static bool countsTowardsTotal(String name, {Set<String>? physical}) {
    if (physical != null && physical.isNotEmpty) return physical.contains(name);
    if (name == 'lo') return false;
    for (final prefix in _virtualPrefixes) {
      if (name.startsWith(prefix)) return false;
    }
    return true;
  }

  static const _virtualPrefixes = [
    'veth', 'docker', 'br-', 'virbr', 'vnet', 'cni', 'flannel', 'cali', 'vxlan', 'kube-', 'lxc', 'lxd', 'tun', //
    'tap', 'wg', 'tailscale', 'zt', 'podman', 'cilium', 'weave', 'genev', 'ifb', 'dummy', 'bond', 'team', 'br',
  ];

  static double? _seconds(ProbeSnapshot a, ProbeSnapshot b) {
    if (a.uptime != null && b.uptime != null) return (b.uptime! - a.uptime!).inMicroseconds / 1e6;
    final wall = b.at.difference(a.at).inMicroseconds / 1e6;
    return wall > 0 ? wall : null;
  }

  static double? _share(int part, int total) => part < 0 ? null : (part * 100 / total).clamp(0, 100).toDouble();

  static List<ProcessUsage> _processes(ProbeSnapshot? before, ProbeSnapshot after, HostFacts facts, double? seconds) {
    // Ticks one processor could have run in the interval: all processors'
    // ticks over their number, or wall time when /proc/stat is missing.
    double? perCore;
    final a = before?.cpu, b = after.cpu;
    if (a != null && b != null && b.total.total > a.total.total) {
      final count = b.cores.isNotEmpty ? b.cores.length : (facts.cpuCount > 0 ? facts.cpuCount : 1);
      perCore = (b.total.total - a.total.total) / count;
    } else if (seconds != null && seconds > 0) {
      perCore = seconds * facts.clockTicks;
    }
    final previous = {for (final p in before?.processes ?? const <ProcessStat>[]) p.pid: p};
    final out = <ProcessUsage>[];
    for (final p in after.processes!) {
      final old = previous[p.pid];
      double? cpu;
      // The same process: same pid and start time, and its time did not go back.
      if (perCore != null && perCore > 0 && old != null && old.startTicks == p.startTicks) {
        final d = p.cpuTicks - old.cpuTicks;
        if (d >= 0) cpu = d * 100 / perCore;
      }
      out.add(
        ProcessUsage(
          process: p,
          user: p.uid == null ? '?' : (facts.users[p.uid] ?? '${p.uid}'),
          cpuPercent: cpu,
          memoryBytes: p.rssPages * facts.pageSize,
        ),
      );
    }
    out.sort((x, y) {
      final c = (y.cpuPercent ?? -1).compareTo(x.cpuPercent ?? -1);
      return c != 0 ? c : y.memoryBytes.compareTo(x.memoryBytes);
    });
    return out;
  }
}
