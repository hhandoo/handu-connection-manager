import 'package:flutter/widgets.dart' as w;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/utilities/format.dart';
import '../../../domain/entities/entities.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/layout.dart';
import '../../../shared/viz/chart_colors.dart';
import '../../../shared/viz/sparkline.dart';
import '../../../shared/viz/usage_bar.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/data_table.dart';
import '../../../shared/widgets/responsive.dart';
import '../monitor_providers.dart';
import '../server_monitor.dart';
import 'monitor_export_dialog.dart';
import 'monitor_view.dart';

/// What the charts of a server cover: the live window, or saved history.
enum MonitorRange {
  live('Live', Duration(minutes: 15)),
  hour('1 hour', Duration(hours: 1)),
  sixHours('6 hours', Duration(hours: 6)),
  day('24 hours', Duration(hours: 24)),
  week('7 days', Duration(days: 7));

  const MonitorRange(this.label, this.span);
  final String label;
  final Duration span;
}

/// Saved samples of a server over [range], read again whenever the monitor
/// saves another, so the view stays current. The figures already shown stay
/// up while they are read again: the charts never go blank.
final monitorHistoryProvider = FutureProvider.autoDispose
    .family<List<MetricSample>, (String connectionId, MonitorRange range)>((ref, q) {
      final (id, range) = q;
      ref.watch(serverMonitorProvider(id).select((s) => s.samplesWritten));
      final to = DateTime.now();
      return ref.read(metricRepositoryProvider).range(id, to.subtract(range.span), to);
    });

/// One server in full: its figures now, their course over time, disks,
/// interfaces, temperatures and, on request, its processes.
class ServerDetail extends ConsumerStatefulWidget {
  const ServerDetail({super.key, required this.connectionId, required this.onBack});

  final String connectionId;

  /// Back to the overview.
  final VoidCallback onBack;

  @override
  ConsumerState<ServerDetail> createState() => _ServerDetailState();
}

class _ServerDetailState extends ConsumerState<ServerDetail> {
  MonitorRange _range = MonitorRange.live;
  bool _processes = false;

  /// Kept to turn the process list off in [dispose], where `ref` is gone.
  MonitorController? _controller;

  String get _id => widget.connectionId;

  @override
  Widget build(BuildContext context) {
    final s = ref.watch(serverMonitorProvider(_id));
    final controller = ref.read(serverMonitorProvider(_id).notifier);
    final settings = ref.watch(settingsProvider);
    final watched = settings.monitoredServers.contains(_id);
    final profiles = ref.watch(connectionsProvider).value;
    final profile = profiles?.where((p) => p.id == _id).firstOrNull ?? s.profile;
    final phone = Layout.isPhone(context);
    final pad = phone ? Space.lg : Space.xl;
    final interval = Duration(seconds: settings.monitorIntervalSeconds);
    final environment = ref.watch(connectionEnvironmentProvider(_id));

    if (profiles != null && profiles.every((p) => p.id != _id)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _BackBar(onBack: widget.onBack),
          const Expanded(
            child: EmptyState(
              icon: LucideIcons.serverOff,
              title: 'Server not found',
              message: 'This server is no longer saved. Its saved figures stay until they pass the retention period.',
            ),
          ),
        ],
      );
    }

    final notice = phaseNotice(context, s, onRetry: controller.retry);
    final r = s.latest;

    final MetricSeries data;
    var historyError = '';
    var historyLoading = false;
    if (_range == MonitorRange.live) {
      data = MetricSeries.live(s.recent, interval: interval, window: _range.span);
    } else {
      final history = ref.watch(monitorHistoryProvider((_id, _range)));
      final end = DateTime.now();
      data = MetricSeries.history(history.value ?? const [], start: end.subtract(_range.span), end: end);
      historyError = history.hasError ? '${history.error}' : '';
      historyLoading = history.isLoading && !history.hasValue;
    }

    final actions = <Widget>[
      if (s.phase == MonitorPhase.paused)
        OutlineButton(
          size: ButtonSize.small,
          leading: const Icon(LucideIcons.play, size: 14),
          onPressed: controller.resume,
          child: const Text('Resume'),
        )
      else if (!s.stopped)
        OutlineButton(
          size: ButtonSize.small,
          leading: const Icon(LucideIcons.pause, size: 14),
          onPressed: controller.pause,
          child: const Text('Pause'),
        ),
      const SizedBox(width: Space.sm),
      OutlineButton(
        size: ButtonSize.small,
        leading: Icon(watched ? LucideIcons.eyeOff : LucideIcons.eye, size: 14),
        onPressed: () => _toggleWatched(watched),
        child: Text(watched ? 'Stop watching' : 'Watch'),
      ),
      const SizedBox(width: Space.sm),
      OutlineButton(
        size: ButtonSize.small,
        leading: const Icon(LucideIcons.download, size: 14),
        onPressed: profile == null
            ? null
            : () => showMonitorExport(
                context,
                ref,
                server: profile,
                live: _range == MonitorRange.live ? s.recent : null,
                range: _range.span,
              ),
        child: const Text('Export…'),
      ),
    ];

    return ListView(
      padding: EdgeInsets.fromLTRB(pad, phone ? Space.sm : Space.md, pad, Space.xl),
      children: [
        _BackBar(onBack: widget.onBack, inline: true),
        const SizedBox(height: Space.sm),
        ActionRow(
          actions: actions,
          child: _Heading(profile: profile, facts: s.facts, environment: environment, state: s),
        ),
        if (notice != null) ...[const SizedBox(height: Space.md), notice],
        if (r != null) ...[
          const SizedBox(height: Space.xl),
          _Section(
            title: 'Current figures',
            child: _Figures(state: s),
          ),
          if (r.snapshot.problems.isNotEmpty) ...[
            const SizedBox(height: Space.md),
            NoticePanel(message: 'Some figures could not be read: ${r.snapshot.problems.join('; ')}.'),
          ],
          if (r.restarted) ...[
            const SizedBox(height: Space.md),
            const NoticePanel(
              tone: NoticeTone.warning,
              message: 'The server restarted since the last reading, so rates start again.',
            ),
          ],
        ],
        const SizedBox(height: Space.xl),
        _Section(
          title: 'Over time',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: Space.xs,
                runSpacing: Space.xs,
                children: [
                  for (final r in MonitorRange.values)
                    r == _range
                        ? Semantics(
                            selected: true,
                            child: SecondaryButton(size: ButtonSize.small, onPressed: () {}, child: Text(r.label)),
                          )
                        : GhostButton(
                            size: ButtonSize.small,
                            onPressed: () => setState(() => _range = r),
                            child: Text(r.label),
                          ),
                ],
              ),
              const SizedBox(height: Space.sm),
              if (_range != MonitorRange.live)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.sm),
                  child: historyError.isNotEmpty
                      ? Text(
                          'Saved figures could not be read: $historyError',
                          style: TextStyle(
                            fontSize: 12,
                            color: StatusColors.text(StatusColors.error, Theme.of(context).brightness),
                          ),
                        )
                      : Text(
                          historyLoading
                              ? 'Reading saved figures…'
                              : 'Saved figures: one sample a minute while this server was monitored. '
                                    'Gaps are times nobody was watching.',
                        ).xSmall().muted(),
                ),
              MetricCharts(
                data: data,
                cpuCount: s.facts?.cpuCount ?? 0,
                emptyLabel: _range == MonitorRange.live
                    ? (s.phase == MonitorPhase.live ? 'Waiting for the next reading' : 'No readings yet')
                    : 'No saved figures for this period',
              ),
            ],
          ),
        ),
        if (r != null) ...[
          const SizedBox(height: Space.xl),
          _Resources(reading: r, facts: s.facts),
          const SizedBox(height: Space.xl),
          _ProcessesSection(
            connectionId: _id,
            open: _processes,
            reading: r,
            onToggle: (open) {
              setState(() => _processes = open);
              (_controller = controller).processes = open;
            },
          ),
        ],
      ],
    );
  }

  Future<void> _toggleWatched(bool watched) async {
    final settings = ref.read(settingsProvider);
    final list = [...settings.monitoredServers];
    if (watched) {
      list.remove(_id);
    } else {
      if (list.length >= AppSettings.maxMonitoredServers) {
        showInfo(context, 'You can watch up to ${AppSettings.maxMonitoredServers} servers. Stop watching one first.');
        return;
      }
      list.add(_id);
    }
    await ref.read(settingsProvider.notifier).update((s) => s.copyWith(monitoredServers: list));
  }

  @override
  void dispose() {
    // The monitor may outlive this view (the overview watches it too): it
    // stops reading processes once they are not shown.
    if (_processes) _controller?.processes = false;
    super.dispose();
  }
}

class _BackBar extends StatelessWidget {
  const _BackBar({required this.onBack, this.inline = false});
  final VoidCallback onBack;
  final bool inline;

  @override
  Widget build(BuildContext context) => Padding(
    padding: inline ? EdgeInsets.zero : const EdgeInsets.fromLTRB(Space.sm, Space.sm, Space.lg, 0),
    child: Row(
      children: [
        GhostButton(
          size: ButtonSize.small,
          leading: const Icon(LucideIcons.arrowLeft, size: 14),
          onPressed: onBack,
          child: const Text('All servers'),
        ),
      ],
    ),
  );
}

/// The server's name, its address and what it runs, with its environment
/// rail along the leading edge and the state of its monitor.
class _Heading extends StatelessWidget {
  const _Heading({required this.profile, required this.facts, required this.environment, required this.state});
  final ConnectionProfile? profile;
  final HostFacts? facts;
  final EnvironmentTag environment;
  final MonitorState state;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final p = profile;
    final system = factsLine(facts);
    final name = Text(
      p?.name ?? 'Server',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
    );
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          EnvironmentRail(environment: environment),
          const SizedBox(width: Space.md),
          Flexible(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                if (environment == EnvironmentTag.none)
                  name
                else
                  TitleWithPills(
                    title: name,
                    pills: [Pill(label: environment.label, color: AppTheme.environmentColor(environment.name))],
                  ),
                if (p != null)
                  Text(
                    '${p.username}@${p.host}${p.port == 22 ? '' : ':${p.port}'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: monoFont, fontSize: 12, color: cs.mutedForeground),
                  ),
                if (system.isNotEmpty) Text(system, maxLines: 2, overflow: TextOverflow.ellipsis).xSmall().muted(),
              ],
            ),
          ),
          const SizedBox(width: Space.md),
          Align(
            alignment: Alignment.topCenter,
            child: PhasePill(state: state),
          ),
        ],
      ),
    );
  }
}

/// A section of the server's page: a heading over a line, set off from the
/// next by space rather than a box.
class _Section extends StatelessWidget {
  const _Section({required this.title, required this.child, this.trailing});
  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 28),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  header: true,
                  child: Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                ),
              ),
              ?trailing,
            ],
          ),
        ),
        const SizedBox(height: Space.xs),
        Container(height: 1, color: cs.border),
        const SizedBox(height: Space.sm),
        child,
      ],
    );
  }
}

/// One current figure: its label, the value in tabular digits, and its
/// recent course.
typedef _Figure = ({String label, String value, String? detail, List<double?>? trend, double? min, double? max});

/// The figures now, as rows of label and value with their recent course:
/// two columns of rows on a wide screen, one on a narrow one.
class _Figures extends StatelessWidget {
  const _Figures({required this.state});
  final MonitorState state;

  @override
  Widget build(BuildContext context) {
    final r = state.latest!;
    final recent = state.recent;
    final memory = r.memory;
    final figures = <_Figure>[
      (
        label: 'CPU',
        value: r.cpuPercent == null ? '—' : formatPercent(r.cpuPercent!),
        detail: null,
        trend: [for (final x in recent) x.cpuPercent],
        min: 0,
        max: 100,
      ),
      (
        label: 'Memory',
        value: memory == null ? '—' : formatBytes(memory.used),
        detail: memory?.usedPercent == null ? null : formatPercent(memory!.usedPercent!),
        trend: [for (final x in recent) x.memory?.usedPercent],
        min: 0,
        max: 100,
      ),
      if (memory != null && memory.swapTotal > 0)
        (
          label: 'Swap',
          value: formatBytes(memory.swapUsed),
          detail: formatPercent(memory.swapPercent ?? 0),
          trend: [for (final x in recent) x.memory?.swapPercent],
          min: 0,
          max: 100,
        ),
      (
        label: 'Load (1 min)',
        value: r.load == null ? '—' : r.load!.one.toStringAsFixed(2),
        detail: null,
        trend: [for (final x in recent) x.load?.one],
        min: 0,
        max: null,
      ),
      (
        label: 'Received',
        value: r.rxPerSecond == null ? '—' : formatRate(r.rxPerSecond!),
        detail: null,
        trend: [for (final x in recent) x.rxPerSecond],
        min: 0,
        max: null,
      ),
      (
        label: 'Sent',
        value: r.txPerSecond == null ? '—' : formatRate(r.txPerSecond!),
        detail: null,
        trend: [for (final x in recent) x.txPerSecond],
        min: 0,
        max: null,
      ),
      if (r.uptime != null)
        (label: 'Up for', value: _uptime(r.uptime!), detail: null, trend: null, min: null, max: null),
    ];
    return LayoutBuilder(
      builder: (context, c) {
        if (c.maxWidth < 720) {
          return Column(children: [for (final f in figures) _FigureRow(figure: f)]);
        }
        final half = (figures.length + 1) ~/ 2;
        Widget column(Iterable<_Figure> list) => Column(children: [for (final f in list) _FigureRow(figure: f)]);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: column(figures.take(half))),
            const SizedBox(width: Space.xl),
            Expanded(child: column(figures.skip(half))),
          ],
        );
      },
    );
  }

  static String _uptime(Duration d) {
    if (d.inDays >= 1) return '${d.inDays} d ${d.inHours.remainder(24)} h';
    return formatDuration(d);
  }
}

class _FigureRow extends StatelessWidget {
  const _FigureRow({required this.figure});
  final _Figure figure;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final f = figure;
    final trend = f.trend;
    return MergeSemantics(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: Space.xs + 2),
        decoration: BoxDecoration(
          border: Border(bottom: BorderSide(color: cs.border.withValues(alpha: 0.6))),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 100,
              child: Text(
                f.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 13, color: cs.mutedForeground),
              ),
            ),
            SizedBox(
              width: 128,
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: f.value,
                      style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w500),
                    ),
                    if (f.detail != null)
                      TextSpan(
                        text: '  ${f.detail}',
                        style: TextStyle(fontSize: 12, color: cs.mutedForeground),
                      ),
                  ],
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontFeatures: [FontFeature.tabularFigures()]),
              ),
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: trend == null
                  ? const SizedBox(height: 20)
                  : Sparkline(values: trend, min: f.min, max: f.max, height: 20),
            ),
          ],
        ),
      ),
    );
  }
}

/// The system, its processors, disks, network interfaces and temperatures.
class _Resources extends StatefulWidget {
  const _Resources({required this.reading, required this.facts});
  final ServerReading reading;
  final HostFacts? facts;

  @override
  State<_Resources> createState() => _ResourcesState();
}

class _ResourcesState extends State<_Resources> {
  bool _allFilesystems = false;

  @override
  Widget build(BuildContext context) {
    final r = widget.reading;
    final all = r.filesystems;
    final disks = [
      for (final f in all)
        if (_allFilesystems || !f.isPseudo) f,
    ];
    final hidden = all.length - all.where((f) => !f.isPseudo).length;

    final diskCard = _Section(
      title: 'Disks',
      trailing: hidden == 0
          ? null
          : GhostButton(
              size: ButtonSize.small,
              onPressed: () => setState(() => _allFilesystems = !_allFilesystems),
              child: Text(_allFilesystems ? 'Hide system filesystems' : 'Show system filesystems'),
            ),
      child: disks.isEmpty
          ? const Text('No disks reported.').small().muted()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final f in disks) ...[
                  UsageBar(
                    label: printable(f.mountPoint),
                    monoLabel: true,
                    fraction: f.usedPercent == null ? null : f.usedPercent! / 100,
                    detail:
                        '${formatBytes(f.usedBytes)} used, ${formatBytes(f.availableBytes)} free'
                        '${f.type.isEmpty ? '' : ' (${printable(f.type)})'}',
                  ),
                  if ((f.inodesPercent ?? 0) >= 80)
                    UsageBar(
                      label: 'Inodes',
                      fraction: f.inodesPercent! / 100,
                      detail: '${f.inodesUsed} of ${f.inodes}',
                    ),
                  const SizedBox(height: Space.xs),
                ],
              ],
            ),
    );

    final interfaces = [
      for (final i in r.interfaces)
        if (i.name != 'lo') i,
    ]..sort((a, b) => (b.rxPerSecond + b.txPerSecond).compareTo(a.rxPerSecond + a.txPerSecond));
    final netCard = _Section(
      title: 'Network interfaces',
      child: interfaces.isEmpty
          ? Text(r.snapshot.network.isEmpty ? 'No interfaces reported.' : 'Rates appear after the next reading.')
                .small()
                .muted()
          : Column(
              children: [
                for (final i in interfaces.take(8))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                printable(i.name),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontFamily: monoFont, fontSize: 13),
                              ),
                            ),
                            _rate(context, received: true, i.rxPerSecond),
                            const SizedBox(width: Space.md),
                            _rate(context, received: false, i.txPerSecond),
                          ],
                        ),
                        if (_faults(r, i.name) case final faults?) Text(faults).xSmall().muted(),
                      ],
                    ),
                  ),
                if (interfaces.length > 8)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text('${interfaces.length - 8} more with less traffic').xSmall().muted(),
                  ),
              ],
            ),
    );

    final temps = [...r.temperatures]..sort((a, b) => b.celsius.compareTo(a.celsius));
    final tempCard = temps.isEmpty
        ? null
        : _Section(
            title: 'Temperatures',
            child: Column(
              children: [
                for (final t in temps.take(10))
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            t.label == t.source ? printable(t.label) : '${printable(t.label)} (${printable(t.source)})',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ).small(),
                        ),
                        if (t.celsius >= 85)
                          Padding(
                            padding: const EdgeInsets.only(right: Space.xs),
                            child: Semantics(
                              label: 'Hot',
                              child: Icon(
                                LucideIcons.triangleAlert,
                                size: 13,
                                color: StatusColors.text(StatusColors.warning, Theme.of(context).brightness),
                              ),
                            ),
                          ),
                        Text(
                          '${t.celsius.toStringAsFixed(0)} °C',
                          style: const TextStyle(fontSize: 13, fontFeatures: [FontFeature.tabularFigures()]),
                        ),
                      ],
                    ),
                  ),
                if (temps.length > 10)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text('${temps.length - 10} cooler sensors not shown').xSmall().muted(),
                  ),
              ],
            ),
          );

    final systemCard = _systemCard(context, r, widget.facts);
    final cores = r.corePercents;
    final coresCard = cores.isEmpty
        ? null
        : _Section(
            title: 'Processors',
            child: Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: [for (final (i, v) in cores.indexed) _CoreCell(index: i, percent: v)],
            ),
          );

    return LayoutBuilder(
      builder: (context, c) {
        final left = [systemCard, diskCard];
        final right = [?coresCard, netCard, ?tempCard];
        Widget column(List<Widget> cards) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, w) in cards.indexed) ...[if (i > 0) const SizedBox(height: Space.xl), w],
          ],
        );
        if (c.maxWidth < 900) return column([...left, ...right]);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: column(left)),
            const SizedBox(width: Space.xl),
            Expanded(child: column(right)),
          ],
        );
      },
    );
  }

  /// What the server is: names, system, processor, memory, hardware.
  static Widget _systemCard(BuildContext context, ServerReading r, HostFacts? f) {
    final memory = r.memory;
    final uptime = r.uptime;
    // (label, value, set in the mono face)
    final rows = <(String, String, bool)>[
      if (f != null && f.hostname.isNotEmpty) ('Host name', f.hostname, true),
      if (f != null && f.systemLabel.isNotEmpty) ('Operating system', f.systemLabel, false),
      if (f != null && f.cpuModel.isNotEmpty) ('Processor', f.cpuModel, false),
      if (f != null && f.cpuCount > 0) ('Logical processors', '${f.cpuCount}', false),
      if (memory != null) ('Memory', formatBytes(memory.total), false),
      if (memory != null && memory.swapTotal > 0) ('Swap', formatBytes(memory.swapTotal), false),
      if (f != null && f.hardwareLabel.isNotEmpty) ('Hardware', f.hardwareLabel, false),
      if (f != null && f.biosVersion.isNotEmpty) ('Firmware', f.biosVersion, false),
      if (uptime != null) ('Running since', formatDateTime(r.at.subtract(uptime)), false),
    ];
    return _Section(
      title: 'System',
      child: rows.isEmpty
          ? const Text('Nothing reported yet.').small().muted()
          : w.Table(
              columnWidths: const {0: w.IntrinsicColumnWidth(), 1: w.FlexColumnWidth()},
              children: [
                for (final (label, value, mono) in rows)
                  w.TableRow(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: Space.xs, bottom: Space.xs, right: Space.lg),
                        child: Text(label).small().muted(),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: Space.xs),
                        child: Text(
                          printable(value),
                          style: TextStyle(
                            fontSize: 14,
                            fontFamily: mono ? monoFont : null,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                      ),
                    ],
                  ),
              ],
            ),
    );
  }

  /// Receive and send errors and drops since the interface came up, when
  /// there were any.
  static String? _faults(ServerReading r, String name) {
    final c = r.snapshot.network.where((n) => n.name == name).firstOrNull;
    if (c == null) return null;
    final errors = c.rxErrors + c.txErrors, dropped = c.rxDropped + c.txDropped;
    if (errors == 0 && dropped == 0) return null;
    final parts = [
      if (errors > 0) '${formatCount(errors)} error${errors == 1 ? '' : 's'}',
      if (dropped > 0) '${formatCount(dropped)} dropped',
    ];
    return '${parts.join(', ')} since it came up';
  }

  /// A rate with an arrow for its direction, which a screen reader hears
  /// as a word.
  static Widget _rate(BuildContext context, double v, {required bool received}) => Semantics(
    label: received ? 'Received' : 'Sent',
    value: formatRate(v),
    excludeSemantics: true,
    child: SizedBox(
      width: 104,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Icon(
            received ? LucideIcons.arrowDown : LucideIcons.arrowUp,
            size: 12,
            color: Theme.of(context).colorScheme.mutedForeground,
          ),
          const SizedBox(width: Space.xs),
          Text(formatRate(v), style: const TextStyle(fontSize: 13, fontFeatures: [FontFeature.tabularFigures()])),
        ],
      ),
    ),
  );
}

/// One processor's busy share, as a number and a short bar.
class _CoreCell extends StatelessWidget {
  const _CoreCell({required this.index, required this.percent});
  final int index;
  final double? percent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final v = percent;
    final fraction = v == null ? 0.0 : (v / 100).clamp(0.0, 1.0);
    // One processor at full use is no fault (one busy program does that),
    // so the bar keeps the CPU series colour rather than a warning colour.
    final color = v == null ? theme.colorScheme.mutedForeground : ChartColors.of(context).series(0);
    return Semantics(
      container: true,
      label: 'Processor ${index + 1}',
      value: v == null ? 'no figure yet' : formatPercent(v),
      excludeSemantics: true,
      child: SizedBox(
        width: 68,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(child: Text('${index + 1}').xSmall().muted()),
                Text(
                  v == null ? '—' : formatPercent(v),
                  style: const TextStyle(fontSize: 12, fontFeatures: [FontFeature.tabularFigures()]),
                ),
              ],
            ),
            const SizedBox(height: 3),
            ClipRRect(
              borderRadius: BorderRadius.circular(2),
              child: SizedBox(
                height: 4,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    ColoredBox(color: theme.colorScheme.muted),
                    FractionallySizedBox(
                      alignment: Alignment.centerLeft,
                      widthFactor: fraction,
                      child: ColoredBox(color: color),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The process list: read from the server only while open.
class _ProcessesSection extends StatefulWidget {
  const _ProcessesSection({
    required this.connectionId,
    required this.open,
    required this.reading,
    required this.onToggle,
  });

  final String connectionId;
  final bool open;
  final ServerReading reading;
  final ValueChanged<bool> onToggle;

  @override
  State<_ProcessesSection> createState() => _ProcessesSectionState();
}

class _ProcessesSectionState extends State<_ProcessesSection> {
  bool _kernel = false;
  String? _selected;

  static const _states = {
    'R': 'Running',
    'S': 'Sleeping',
    'D': 'Waiting for I/O',
    'Z': 'Zombie',
    'T': 'Stopped',
    't': 'Traced',
    'I': 'Idle',
    'X': 'Dead',
    'W': 'Paging',
    'P': 'Parked',
  };

  @override
  Widget build(BuildContext context) {
    final all = widget.reading.processes;
    final open = widget.open;
    return _Section(
      title: 'Processes',
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (open && all != null)
            Checkbox(
              state: _kernel ? CheckboxState.checked : CheckboxState.unchecked,
              onChanged: (v) => setState(() => _kernel = v == CheckboxState.checked),
              trailing: const Text('Kernel threads').xSmall(),
            ),
          const SizedBox(width: Space.sm),
          OutlineButton(
            size: ButtonSize.small,
            onPressed: () => widget.onToggle(!open),
            child: Text(open ? 'Hide processes' : 'Show processes'),
          ),
        ],
      ),
      child: !open
          ? const Text(
              'The process list is read from the server only while it is shown here. Command lines are '
              'never read: they can hold passwords.',
            ).small().muted()
          : all == null
          ? const SizedBox(height: 120, child: LoadingState(label: 'Reading processes…'))
          : _table(all),
    );
  }

  Widget _table(List<ProcessUsage> all) {
    final rows = [
      for (final p in all)
        if (_kernel || !p.process.isKernelThread) p,
    ];
    final pid = DataTableColumn<ProcessUsage>(
      label: 'PID',
      text: (p) => '${p.process.pid}',
      sortBy: (p) => p.process.pid,
      numeric: true,
      width: 76,
    );
    final name = DataTableColumn<ProcessUsage>(
      label: 'Name',
      text: (p) => printable(p.process.name),
      cell: (context, p) => Text(
        printable(p.process.name),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontFamily: monoFont, fontSize: 13),
      ),
      sortBy: (p) => p.process.name,
      flex: 2,
    );
    final user = DataTableColumn<ProcessUsage>(label: 'User', text: (p) => printable(p.user), sortBy: (p) => p.user);
    final state = DataTableColumn<ProcessUsage>(
      label: 'State',
      text: (p) => _states[p.process.state] ?? printable(p.process.state),
      sortBy: (p) => p.process.state,
      width: 120,
    );
    final cpu = DataTableColumn<ProcessUsage>(
      label: 'CPU',
      text: (p) => p.cpuPercent == null ? '—' : formatPercent(p.cpuPercent!),
      sortBy: (p) => p.cpuPercent,
      numeric: true,
      width: 64,
    );
    final memory = DataTableColumn<ProcessUsage>(
      label: 'Memory',
      text: (p) => formatBytes(p.memoryBytes),
      sortBy: (p) => p.memoryBytes,
      numeric: true,
      width: 88,
    );
    final threads = DataTableColumn<ProcessUsage>(
      label: 'Threads',
      text: (p) => '${p.process.threads}',
      sortBy: (p) => p.process.threads,
      numeric: true,
      width: 80,
    );
    return SizedBox(
      height: 420,
      child: LayoutBuilder(
        // A narrow screen keeps what tells processes apart and what they
        // use; the rest needs a wider window.
        builder: (context, c) => DataTableView<ProcessUsage>(
          semanticLabel: 'Processes',
          rows: rows,
          rowKey: (p) => '${p.process.pid}',
          selectedKey: _selected,
          onSelect: (p) => setState(() => _selected = '${p.process.pid}'),
          emptyLabel: 'No processes to show',
          columns: c.maxWidth < 600 ? [name, user, cpu, memory] : [pid, name, user, state, cpu, memory, threads],
        ),
      ),
    );
  }
}
