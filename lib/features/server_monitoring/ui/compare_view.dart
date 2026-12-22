import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/utilities/format.dart';
import '../../../domain/entities/entities.dart';
import '../../../shared/layout.dart';
import '../../../shared/viz/chart_colors.dart';
import '../../../shared/viz/time_series_chart.dart';
import '../../../shared/widgets/app_select.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/responsive.dart';
import 'monitor_view.dart';

/// A figure that can be compared across servers.
enum CompareMetric {
  cpu('CPU', 'CPU use'),
  memory('Memory', 'Memory used'),
  load('Load', 'Load average (1 minute)'),
  received('Received', 'Network received'),
  sent('Sent', 'Network sent');

  const CompareMetric(this.label, this.title);
  final String label;
  final String title;

  List<ChartPoint> of(MetricSeries s) => switch (this) {
    cpu => s.cpu,
    memory => s.memory,
    load => s.load1,
    received => s.received,
    sent => s.sent,
  };
}

enum CompareRange {
  hour('1 hour', Duration(hours: 1)),
  sixHours('6 hours', Duration(hours: 6)),
  day('24 hours', Duration(hours: 24)),
  week('7 days', Duration(days: 7));

  const CompareRange(this.label, this.span);
  final String label;
  final Duration span;
}

/// Saved samples of one server over a period, read once (refresh reads
/// again). Comparing does not connect to any server.
final compareHistoryProvider = FutureProvider.autoDispose.family<List<MetricSample>, (String, CompareRange)>((ref, q) {
  final (id, range) = q;
  final to = DateTime.now();
  return ref.read(metricRepositoryProvider).range(id, to.subtract(range.span), to);
});

/// One figure of up to four servers on one chart, from saved history.
class CompareView extends ConsumerStatefulWidget {
  const CompareView({super.key, required this.initial, required this.onBack});

  final List<String> initial;
  final VoidCallback onBack;

  static const maxServers = 4;

  @override
  ConsumerState<CompareView> createState() => _CompareViewState();
}

class _CompareViewState extends ConsumerState<CompareView> {
  /// Each server keeps its colour while it stays: removing one does not
  /// repaint the others.
  late final Map<String, int> _slots = {
    for (final (i, id) in widget.initial.toSet().take(CompareView.maxServers).indexed) id: i,
  };
  CompareMetric _metric = CompareMetric.cpu;
  CompareRange _range = CompareRange.hour;
  DateTime _end = DateTime.now();

  @override
  Widget build(BuildContext context) {
    final phone = Layout.isPhone(context);
    final pad = phone ? Space.lg : Space.xl;
    final profiles = ref.watch(connectionsProvider).value ?? const <ConnectionProfile>[];
    final names = {for (final p in profiles) p.id: p.name};
    final chosen = _slots.entries.where((e) => names.containsKey(e.key)).toList()
      ..sort((a, b) => a.value.compareTo(b.value));
    final available = [
      for (final p in profiles)
        if (!_slots.containsKey(p.id)) p,
    ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

    final start = _end.subtract(_range.span);
    final series = <ChartSeries>[];
    var loading = false;
    final errors = <String>[];
    for (final e in chosen) {
      final async = ref.watch(compareHistoryProvider((e.key, _range)));
      loading |= async.isLoading && !async.hasValue;
      if (async.hasError) errors.add('${names[e.key]}: ${AppException.from(async.error!).message}');
      final data = MetricSeries.history(async.value ?? const [], start: start, end: _end);
      series.add(ChartSeries(name: names[e.key]!, points: _metric.of(data), slot: e.value));
    }

    final percent = _metric == CompareMetric.cpu || _metric == CompareMetric.memory;
    final rate = _metric == CompareMetric.received || _metric == CompareMetric.sent;
    final colors = ChartColors.of(context);

    return ListView(
      padding: EdgeInsets.fromLTRB(pad, phone ? Space.sm : Space.md, pad, Space.xl),
      children: [
        Row(
          children: [
            GhostButton(
              size: ButtonSize.small,
              leading: const Icon(LucideIcons.arrowLeft, size: 14),
              onPressed: widget.onBack,
              child: const Text('All servers'),
            ),
          ],
        ),
        const SizedBox(height: Space.sm),
        ActionRow(
          actions: [
            IconAction(
              icon: LucideIcons.refreshCw,
              tooltip: 'Read the saved figures again',
              onPressed: () {
                for (final e in chosen) {
                  ref.invalidate(compareHistoryProvider((e.key, _range)));
                }
                setState(() => _end = DateTime.now());
              },
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Compare servers').large().semiBold(),
              const Text(
                'Saved figures: one sample a minute while each server was monitored. Comparing connects to nothing.',
              ).xSmall().muted(),
            ],
          ),
        ),
        const SizedBox(height: Space.lg),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            for (final e in chosen)
              _ServerChip(
                name: names[e.key]!,
                color: colors.series(e.value),
                onRemove: () => setState(() => _slots.remove(e.key)),
              ),
            if (chosen.length < CompareView.maxServers && available.isNotEmpty)
              SizedBox(
                width: 220,
                child: AppSelect<String>(
                  value: null,
                  options: [for (final p in available) p.id],
                  label: (id) => names[id] ?? id,
                  placeholder: chosen.isEmpty ? 'Choose a server…' : 'Add a server…',
                  onChanged: (id) {
                    if (id == null) return;
                    setState(() => _slots[id] = _freeSlot());
                  },
                ),
              ),
          ],
        ),
        const SizedBox(height: Space.md),
        Wrap(
          spacing: Space.md,
          runSpacing: Space.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 200,
              child: AppSelect<CompareMetric>(
                value: _metric,
                options: CompareMetric.values,
                label: (m) => m.label,
                onChanged: (m) => setState(() => _metric = m ?? _metric),
              ),
            ),
            SizedBox(
              width: 160,
              child: AppSelect<CompareRange>(
                value: _range,
                options: CompareRange.values,
                label: (r) => r.label,
                onChanged: (r) => setState(() {
                  _range = r ?? _range;
                  _end = DateTime.now();
                }),
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.lg),
        if (errors.isNotEmpty) ...[
          ErrorPanel(message: 'Some saved figures could not be read.', hint: errors.join('\n')),
          const SizedBox(height: Space.md),
        ],
        if (chosen.isEmpty)
          const EmptyState(
            icon: LucideIcons.chartLine,
            title: 'Choose servers to compare',
            message: 'Pick up to four servers. Their saved figures are drawn on one chart.',
          )
        else
          ChartCard(
            title: _metric.title,
            trailing: loading ? const Text('Reading saved figures…').xSmall().muted() : null,
            chart: TimeSeriesChart(
              series: series,
              start: start,
              end: _end,
              minY: 0,
              maxY: percent ? 100 : null,
              format: percent
                  ? formatPercent
                  : rate
                  ? formatRate
                  : (v) => v.toStringAsFixed(v >= 10 ? 0 : 2),
              binary: rate,
              height: 280,
              maxGap: MetricSeries.history(const [], start: start, end: _end).maxGap,
              semanticLabel:
                  '${_metric.title} of ${chosen.length} ${chosen.length == 1 ? 'server' : 'servers'} over ${_range.label}',
              emptyLabel: 'No saved figures for this period',
            ),
          ),
      ],
    );
  }

  int _freeSlot() {
    for (var i = 0; i < CompareView.maxServers; i++) {
      if (!_slots.containsValue(i)) return i;
    }
    return 0;
  }
}

class _ServerChip extends StatelessWidget {
  const _ServerChip({required this.name, required this.color, required this.onRemove});
  final String name;
  final Color color;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.only(left: Space.sm),
      decoration: BoxDecoration(
        border: Border.all(color: theme.colorScheme.border),
        borderRadius: BorderRadius.circular(theme.radiusMd),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(2)),
          ),
          const SizedBox(width: Space.xs),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 180),
            child: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis).small(),
          ),
          IconAction(icon: LucideIcons.x, tooltip: 'Remove $name', onPressed: onRemove, size: 13),
        ],
      ),
    );
  }
}
