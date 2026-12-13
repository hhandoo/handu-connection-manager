import 'dart:math' as math;

import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/theme/app_theme.dart';
import '../../../core/utilities/format.dart';
import '../../../domain/entities/entities.dart';
import '../../../shared/viz/time_series_chart.dart';
import '../../../shared/widgets/common.dart';
import '../server_monitor.dart';

/// The state in a word, for a pill.
String phaseLabel(MonitorState s) => switch (s.phase) {
  MonitorPhase.idle || MonitorPhase.connecting => 'Connecting',
  MonitorPhase.live => 'Live',
  MonitorPhase.paused => 'Paused',
  MonitorPhase.failed => s.retryAt == null ? 'Stopped' : 'Retrying',
  MonitorPhase.notAllowed => 'Off',
  MonitorPhase.unsupported => 'Not supported',
};

Color phaseColor(MonitorState s) => switch (s.phase) {
  MonitorPhase.live => StatusColors.online,
  MonitorPhase.idle || MonitorPhase.connecting => StatusColors.connecting,
  MonitorPhase.paused || MonitorPhase.notAllowed || MonitorPhase.unsupported => StatusColors.offline,
  MonitorPhase.failed => StatusColors.error,
};

/// A coloured dot and the state's word.
class PhasePill extends StatelessWidget {
  const PhasePill({super.key, required this.state});
  final MonitorState state;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Monitoring: ${phaseLabel(state)}',
    excludeSemantics: true,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        StatusDot(color: phaseColor(state), size: 7, pulse: state.phase == MonitorPhase.connecting),
        const SizedBox(width: Space.xs),
        Text(phaseLabel(state)).xSmall().muted(),
      ],
    ),
  );
}

/// What the monitor of a server needs the user to know, if anything: why
/// it stopped, or that it is still connecting. Null while figures flow.
Widget? phaseNotice(BuildContext context, MonitorState s, {required VoidCallback onRetry, bool compact = false}) {
  final error = s.error;
  switch (s.phase) {
    case MonitorPhase.notAllowed:
      return NoticePanel(
        tone: NoticeTone.warning,
        message: 'Commands from the app are off for this server, so it is not monitored.',
        hint: compact
            ? null
            : 'Monitoring runs read-only commands. To allow them, edit the connection and set its command '
                  'policy to Read-only or Ask before changes; then try again.',
        action: OutlineButton(size: ButtonSize.small, onPressed: onRetry, child: const Text('Try again')),
      );
    case MonitorPhase.unsupported:
      return NoticePanel(
        message: error?.message ?? 'Monitoring works only with Linux servers for now.',
        action: compact
            ? null
            : OutlineButton(size: ButtonSize.small, onPressed: onRetry, child: const Text('Check again')),
      );
    case MonitorPhase.failed:
      final retryAt = s.retryAt;
      return ErrorPanel(
        message: error?.message ?? 'Monitoring failed.',
        hint: [
          if (!compact && error?.hint != null) error!.hint!,
          if (retryAt != null) 'Trying again at ${_clock(retryAt)}.',
        ].join(' '),
        onRetry: onRetry,
      );
    case MonitorPhase.idle || MonitorPhase.connecting when s.latest == null:
      return LoadingState(label: 'Connecting to ${s.profile?.name ?? 'the server'}…');
    case _:
      return null;
  }
}

String _clock(DateTime t) {
  String two(int v) => v.toString().padLeft(2, '0');
  final l = t.toLocal();
  return '${two(l.hour)}:${two(l.minute)}:${two(l.second)}';
}

/// What a server's system is, in one line: "Ubuntu 24.04 (Linux 6.8.0,
/// x86_64) · 4 processors".
String factsLine(HostFacts? f) {
  if (f == null) return '';
  return [
    f.systemLabel,
    if (f.cpuCount > 0) '${f.cpuCount} processor${f.cpuCount == 1 ? '' : 's'}',
  ].where((s) => s.isNotEmpty).join(' · ');
}

/// The figures of one server over a span of time, ready for charts: from
/// the live readings, or from saved history.
class MetricSeries {
  const MetricSeries({
    required this.start,
    required this.end,
    required this.maxGap,
    this.cpu = const [],
    this.ioWait = const [],
    this.steal = const [],
    this.memory = const [],
    this.swap = const [],
    this.received = const [],
    this.sent = const [],
    this.load1 = const [],
    this.load5 = const [],
    this.load15 = const [],
  });

  /// The live window: [window] back from the newest reading, or from [now]
  /// when there is none yet.
  factory MetricSeries.live(List<ServerReading> readings, {required Duration interval, required Duration window}) {
    final end = readings.isEmpty ? DateTime.now() : readings.last.at;
    List<ChartPoint> p(double? Function(ServerReading r) f) => [for (final r in readings) ChartPoint(r.at, f(r))];
    return MetricSeries(
      start: end.subtract(window),
      end: end,
      // A missed poll or two still joins up; a reconnect does not.
      maxGap: interval * 3,
      cpu: p((r) => r.cpuPercent),
      ioWait: p((r) => r.ioWaitPercent),
      steal: p((r) => r.stealPercent),
      memory: p((r) => r.memory?.usedPercent),
      swap: p((r) => (r.memory?.swapTotal ?? 0) > 0 ? r.memory!.swapPercent : null),
      received: p((r) => r.rxPerSecond),
      sent: p((r) => r.txPerSecond),
      load1: p((r) => r.load?.one),
      load5: p((r) => r.load?.five),
      load15: p((r) => r.load?.fifteen),
    );
  }

  /// Saved samples (one a minute while a monitor was open) between [start]
  /// and [end], averaged into at most [maxPoints] points.
  factory MetricSeries.history(
    List<MetricSample> samples, {
    required DateTime start,
    required DateTime end,
    int maxPoints = 480,
  }) {
    final span = end.difference(start);
    final step = Duration(microseconds: math.max(span.inMicroseconds ~/ maxPoints, Duration.microsecondsPerMinute));
    final buckets = <int, List<MetricSample>>{};
    for (final s in samples) {
      if (s.at.isBefore(start) || s.at.isAfter(end)) continue;
      buckets.putIfAbsent(s.at.difference(start).inMicroseconds ~/ step.inMicroseconds, () => []).add(s);
    }
    final keys = buckets.keys.toList()..sort();
    List<ChartPoint> p(double? Function(MetricSample s) f) => [
      for (final k in keys) ChartPoint(buckets[k]!.last.at, _mean(buckets[k]!.map(f))),
    ];
    double? percent(int? used, int? total) => used == null || total == null || total <= 0 ? null : used * 100 / total;
    double? extra(MetricSample s, String key) => switch (s.extra[key]) {
      final num v => v.toDouble(),
      _ => null,
    };
    return MetricSeries(
      start: start,
      end: end,
      // Minutes without a sample are minutes nobody was watching.
      maxGap: step * 3 > const Duration(minutes: 3) ? step * 3 : const Duration(minutes: 3),
      cpu: p((s) => s.cpuPercent),
      ioWait: p((s) => extra(s, 'ioWaitPercent')),
      steal: p((s) => extra(s, 'stealPercent')),
      memory: p((s) => percent(s.memoryUsed, s.memoryTotal)),
      swap: p((s) => percent(s.swapUsed, s.swapTotal)),
      received: p((s) => s.networkRx),
      sent: p((s) => s.networkTx),
      load1: p((s) => s.load1),
      load5: p((s) => s.load5),
      load15: p((s) => s.load15),
    );
  }

  final DateTime start;
  final DateTime end;
  final Duration maxGap;
  final List<ChartPoint> cpu;
  final List<ChartPoint> ioWait;
  final List<ChartPoint> steal;
  final List<ChartPoint> memory;
  final List<ChartPoint> swap;
  final List<ChartPoint> received;
  final List<ChartPoint> sent;
  final List<ChartPoint> load1;
  final List<ChartPoint> load5;
  final List<ChartPoint> load15;

  static double? _mean(Iterable<double?> values) {
    var sum = 0.0, n = 0;
    for (final v in values) {
      if (v == null || !v.isFinite) continue;
      sum += v;
      n++;
    }
    return n == 0 ? null : sum / n;
  }

  /// Whether a share ever rose above nothing: steal and I/O wait are 0 on
  /// most servers, and a flat line at 0 only adds noise.
  static bool _any(List<ChartPoint> points) => points.any((p) => (p.value ?? 0) > 0.05);
}

/// Colour slots by what is measured, so a measure keeps its colour in
/// every chart.
abstract final class MetricSlots {
  static const cpu = 0;
  static const ioWait = 1;
  static const steal = 2;
  static const memory = 0;
  static const swap = 1;
  static const received = 0;
  static const sent = 1;
  static const load1 = 0;
  static const load5 = 1;
  static const load15 = 2;
}

/// The four charts of a server: CPU, memory, network and load.
class MetricCharts extends StatelessWidget {
  const MetricCharts({super.key, required this.data, this.cpuCount = 0, this.emptyLabel = 'No samples yet'});

  final MetricSeries data;

  /// Processors, drawn as a reference line on the load chart.
  final int cpuCount;
  final String emptyLabel;

  @override
  Widget build(BuildContext context) {
    final d = data;
    final cpu = ChartCard(
      title: 'CPU',
      chart: TimeSeriesChart(
        series: [
          ChartSeries(name: 'Busy', points: d.cpu, slot: MetricSlots.cpu),
          if (MetricSeries._any(d.ioWait)) ChartSeries(name: 'I/O wait', points: d.ioWait, slot: MetricSlots.ioWait),
          if (MetricSeries._any(d.steal)) ChartSeries(name: 'Steal', points: d.steal, slot: MetricSlots.steal),
        ],
        start: d.start,
        end: d.end,
        minY: 0,
        maxY: 100,
        format: formatPercent,
        maxGap: d.maxGap,
        semanticLabel: 'CPU use over time',
        emptyLabel: emptyLabel,
      ),
    );
    final memory = ChartCard(
      title: 'Memory',
      chart: TimeSeriesChart(
        series: [
          ChartSeries(name: 'Memory used', points: d.memory, slot: MetricSlots.memory),
          if (MetricSeries._any(d.swap)) ChartSeries(name: 'Swap used', points: d.swap, slot: MetricSlots.swap),
        ],
        start: d.start,
        end: d.end,
        minY: 0,
        maxY: 100,
        format: formatPercent,
        maxGap: d.maxGap,
        semanticLabel: 'Memory use over time',
        emptyLabel: emptyLabel,
      ),
    );
    final network = ChartCard(
      title: 'Network',
      chart: TimeSeriesChart(
        series: [
          ChartSeries(name: 'Received', points: d.received, slot: MetricSlots.received),
          ChartSeries(name: 'Sent', points: d.sent, slot: MetricSlots.sent),
        ],
        start: d.start,
        end: d.end,
        minY: 0,
        format: formatRate,
        binary: true,
        maxGap: d.maxGap,
        semanticLabel: 'Network traffic over time',
        emptyLabel: emptyLabel,
      ),
    );
    final load = ChartCard(
      title: 'Load average',
      chart: TimeSeriesChart(
        series: [
          ChartSeries(name: '1 minute', points: d.load1, slot: MetricSlots.load1),
          ChartSeries(name: '5 minutes', points: d.load5, slot: MetricSlots.load5),
          ChartSeries(name: '15 minutes', points: d.load15, slot: MetricSlots.load15),
        ],
        start: d.start,
        end: d.end,
        minY: 0,
        format: (v) => v.toStringAsFixed(v >= 10 ? 0 : 2),
        references: [
          if (cpuCount > 0) ChartReference(cpuCount.toDouble(), '$cpuCount processor${cpuCount == 1 ? '' : 's'}'),
        ],
        maxGap: d.maxGap,
        semanticLabel: 'Load average over time',
        emptyLabel: emptyLabel,
      ),
    );
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth < 900) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              cpu,
              const SizedBox(height: Space.lg),
              memory,
              const SizedBox(height: Space.lg),
              network,
              const SizedBox(height: Space.lg),
              load,
            ],
          );
        }
        Widget pair(Widget a, Widget b) => Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: a),
            const SizedBox(width: Space.lg),
            Expanded(child: b),
          ],
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            pair(cpu, memory),
            const SizedBox(height: Space.lg),
            pair(network, load),
          ],
        );
      },
    );
  }
}
