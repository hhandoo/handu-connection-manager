import 'dart:convert';

import '../../core/utilities/format.dart';
import '../../domain/entities/entities.dart';

enum MonitorExportFormat {
  csv('CSV', 'csv'),
  json('JSON', 'json'),
  markdown('Markdown summary', 'md');

  const MonitorExportFormat(this.label, this.extension);
  final String label;
  final String extension;
}

/// Monitoring figures as a file to keep or open elsewhere: a spreadsheet
/// (CSV), a program (JSON) or a report (a Markdown summary).
///
/// Only figures and the server's name go in: no address, user name,
/// process or command line.
class MonitorExport {
  const MonitorExport._();

  /// Live readings as samples, one per reading (not averaged).
  static List<MetricSample> fromReadings(String connectionId, List<ServerReading> readings) => [
    for (final r in readings)
      MetricSample(
        connectionId: connectionId,
        at: r.at,
        cpuPercent: r.cpuPercent,
        memoryUsed: r.memory?.used,
        memoryTotal: r.memory?.total,
        swapUsed: r.memory?.swapUsed,
        swapTotal: r.memory?.swapTotal,
        load1: r.load?.one,
        load5: r.load?.five,
        load15: r.load?.fifteen,
        networkRx: r.rxPerSecond,
        networkTx: r.txPerSecond,
        extra: {
          'stealPercent': ?r.stealPercent,
          'ioWaitPercent': ?r.ioWaitPercent,
          if (r.uptime case final u?) 'uptimeSeconds': u.inSeconds,
          if (r.temperatures.isNotEmpty)
            'temperatureMax': r.temperatures.map((t) => t.celsius).reduce((a, b) => a > b ? a : b),
        },
      ),
  ];

  /// "web-1 2026-12-13 1405.csv": the server, when it ends, and the format.
  static String fileName(String server, DateTime end, MonitorExportFormat format) {
    String two(int v) => v.toString().padLeft(2, '0');
    final l = end.toLocal();
    final safe = printable(server, replacement: '').replaceAll(RegExp(r'[\\/:*?"<>|]'), '-').trim();
    final name = safe.isEmpty ? 'server' : safe;
    return '$name ${l.year}-${two(l.month)}-${two(l.day)} ${two(l.hour)}${two(l.minute)}.${format.extension}';
  }

  static String render(
    MonitorExportFormat format, {
    required String server,
    required List<MetricSample> samples,
    required bool live,
    DateTime? exportedAt,
  }) => switch (format) {
    MonitorExportFormat.csv => csv(samples),
    MonitorExportFormat.json => json(server: server, samples: samples, live: live, exportedAt: exportedAt),
    MonitorExportFormat.markdown => markdown(server: server, samples: samples, live: live),
  };

  static const _columns = [
    'time',
    'cpu_percent',
    'io_wait_percent',
    'steal_percent',
    'memory_used_bytes',
    'memory_total_bytes',
    'swap_used_bytes',
    'swap_total_bytes',
    'load_1m',
    'load_5m',
    'load_15m',
    'received_bytes_per_second',
    'sent_bytes_per_second',
    'temperature_max_celsius',
    'uptime_seconds',
  ];

  /// One row per sample. Times are UTC in ISO 8601; empty cells are
  /// figures that were not read.
  static String csv(List<MetricSample> samples) {
    final b = StringBuffer('${_columns.join(',')}\r\n');
    for (final s in samples) {
      final cells = [
        s.at.toUtc().toIso8601String(),
        _number(s.cpuPercent),
        _number(_extra(s, 'ioWaitPercent')),
        _number(_extra(s, 'stealPercent')),
        _number(s.memoryUsed),
        _number(s.memoryTotal),
        _number(s.swapUsed),
        _number(s.swapTotal),
        _number(s.load1),
        _number(s.load5),
        _number(s.load15),
        _number(s.networkRx),
        _number(s.networkTx),
        _number(_extra(s, 'temperatureMax')),
        _number(_extra(s, 'uptimeSeconds')),
      ];
      b.write('${cells.join(',')}\r\n');
    }
    return b.toString();
  }

  static String json({
    required String server,
    required List<MetricSample> samples,
    required bool live,
    DateTime? exportedAt,
  }) {
    final out = {
      'server': printable(server),
      'kind': live ? 'live readings' : 'saved samples, one a minute while monitored',
      'exportedAt': (exportedAt ?? DateTime.now()).toUtc().toIso8601String(),
      'samples': [
        for (final s in samples)
          {
            'time': s.at.toUtc().toIso8601String(),
            'cpuPercent': ?_finite(s.cpuPercent),
            'ioWaitPercent': ?_finite(_extra(s, 'ioWaitPercent')),
            'stealPercent': ?_finite(_extra(s, 'stealPercent')),
            'memoryUsedBytes': ?s.memoryUsed,
            'memoryTotalBytes': ?s.memoryTotal,
            'swapUsedBytes': ?s.swapUsed,
            'swapTotalBytes': ?s.swapTotal,
            'load1m': ?_finite(s.load1),
            'load5m': ?_finite(s.load5),
            'load15m': ?_finite(s.load15),
            'receivedBytesPerSecond': ?_finite(s.networkRx),
            'sentBytesPerSecond': ?_finite(s.networkTx),
            'temperatureMaxCelsius': ?_finite(_extra(s, 'temperatureMax')),
            'uptimeSeconds': ?_extra(s, 'uptimeSeconds')?.round(),
            if (s.extra['filesystems'] case final List<Object?> disks when disks.isNotEmpty)
              'filesystems': [
                for (final d in disks)
                  if (d case {'mount': final String mount, 'used': final int used, 'size': final int size})
                    {'mount': printable(mount), 'usedBytes': used, 'sizeBytes': size},
              ],
          },
      ],
    };
    return '${const JsonEncoder.withIndent('  ').convert(out)}\n';
  }

  /// Lowest, average and highest of each figure over the period.
  static String markdown({required String server, required List<MetricSample> samples, required bool live}) {
    final b = StringBuffer('# ${_md(printable(server))}: monitoring summary\n\n');
    if (samples.isEmpty) {
      b.write('No figures in this period.\n');
      return b.toString();
    }
    final first = samples.first.at, last = samples.last.at;
    b
      ..write('- Period: ${formatDateTime(first)} to ${formatDateTime(last)}\n')
      ..write('- ${samples.length} ${live ? 'live readings' : 'saved samples (one a minute while monitored)'}\n\n')
      ..write('| Figure | Lowest | Average | Highest |\n')
      ..write('| --- | ---: | ---: | ---: |\n');
    void row(String name, Iterable<double?> values, String Function(double) format) {
      final v = values.whereType<double>().where((x) => x.isFinite).toList();
      if (v.isEmpty) return;
      final low = v.reduce((a, b) => a < b ? a : b);
      final high = v.reduce((a, b) => a > b ? a : b);
      final mean = v.reduce((a, b) => a + b) / v.length;
      b.write('| $name | ${format(low)} | ${format(mean)} | ${format(high)} |\n');
    }

    double? percent(int? used, int? total) => used == null || total == null || total <= 0 ? null : used * 100 / total;
    String load(double v) => v.toStringAsFixed(2);
    row('CPU', samples.map((s) => s.cpuPercent), formatPercent);
    row('I/O wait', samples.map((s) => _extra(s, 'ioWaitPercent')), formatPercent);
    row('Steal', samples.map((s) => _extra(s, 'stealPercent')), formatPercent);
    row('Memory used', samples.map((s) => percent(s.memoryUsed, s.memoryTotal)), formatPercent);
    row('Swap used', samples.map((s) => percent(s.swapUsed, s.swapTotal)), formatPercent);
    row('Load (1 min)', samples.map((s) => s.load1), load);
    row('Load (15 min)', samples.map((s) => s.load15), load);
    row('Received', samples.map((s) => s.networkRx), formatRate);
    row('Sent', samples.map((s) => s.networkTx), formatRate);
    row('Hottest sensor', samples.map((s) => _extra(s, 'temperatureMax')), (v) => '${v.toStringAsFixed(0)} °C');
    return b.toString();
  }

  static double? _extra(MetricSample s, String key) => switch (s.extra[key]) {
    final num v => v.toDouble(),
    _ => null,
  };

  static double? _finite(double? v) => v != null && v.isFinite ? v : null;

  static String _number(num? v) {
    if (v == null || !v.isFinite) return '';
    if (v is int) return '$v';
    final d = v.toDouble();
    return d == d.roundToDouble() ? d.round().toString() : d.toStringAsFixed(3);
  }

  /// Text safe inside a Markdown heading or cell.
  static String _md(String s) => s.replaceAllMapped(RegExp(r'[\\`*_{}\[\]<>()#+\-.!|]'), (m) => '\\${m[0]}');
}
