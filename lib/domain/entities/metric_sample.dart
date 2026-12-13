/// One monitoring sample of a server, as kept in the local history.
class MetricSample {
  const MetricSample({
    required this.connectionId,
    required this.at,
    this.cpuPercent,
    this.memoryUsed,
    this.memoryTotal,
    this.swapUsed,
    this.swapTotal,
    this.load1,
    this.load5,
    this.load15,
    this.networkRx,
    this.networkTx,
    this.extra = const {},
  });

  final String connectionId;
  final DateTime at;

  /// Percent of all cores, 0 to 100.
  final double? cpuPercent;

  /// Bytes.
  final int? memoryUsed;
  final int? memoryTotal;
  final int? swapUsed;
  final int? swapTotal;
  final double? load1;
  final double? load5;
  final double? load15;

  /// Bytes per second received and sent, each packet counted once: network
  /// cards only (see `ServerReadings.countsTowardsTotal`), not loopback,
  /// bridges, or container, tunnel, VPN and bond interfaces.
  final double? networkRx;
  final double? networkTx;

  /// Per-filesystem use, per-interface rates, temperatures.
  final Map<String, Object?> extra;
}
