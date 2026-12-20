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
import '../../../shared/viz/stat_tile.dart';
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
          child: Row(
            children: [
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(profile?.name ?? 'Server', maxLines: 1, overflow: TextOverflow.ellipsis).large().semiBold(),
                    Text(
                      [
                        if (profile != null) '${profile.username}@${profile.host}',
                        if (s.facts != null) factsLine(s.facts),
                      ].join(' · '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ).xSmall().muted(),
                  ],
                ),
              ),
              const SizedBox(width: Space.md),
              PhasePill(state: s),
            ],
          ),
        ),
        if (notice != null) ...[const SizedBox(height: Space.md), notice],
        if (r != null) ...[
          const SizedBox(height: Space.lg),
          _Tiles(state: s, phone: phone),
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
        const SizedBox(height: Space.lg),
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
            child: Text(
              historyError.isNotEmpty
                  ? 'Saved figures could not be read: $historyError'
                  : historyLoading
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
        if (r != null) ...[
          const SizedBox(height: Space.lg),
          _Resources(reading: r, facts: s.facts),
          const SizedBox(height: Space.lg),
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

/// The figures now, each with its recent course.
class _Tiles extends StatelessWidget {
  const _Tiles({required this.state, required this.phone});
  final MonitorState state;
  final bool phone;

  @override
  Widget build(BuildContext context) {
    final r = state.latest!;
    final recent = state.recent;
    final memory = r.memory;
    final width = phone ? (MediaQuery.sizeOf(context).width - Space.lg * 2 - Space.md) / 2 - 0.5 : 176.0;
    return Wrap(
      spacing: Space.md,
      runSpacing: Space.md,
      children: [
        StatTile(
          width: width,
          icon: LucideIcons.cpu,
          label: 'CPU',
          value: r.cpuPercent == null ? '—' : formatPercent(r.cpuPercent!),
          trend: [for (final x in recent) x.cpuPercent],
          trendMin: 0,
          trendMax: 100,
        ),
        StatTile(
          width: width,
          icon: LucideIcons.memoryStick,
          label: memory?.usedPercent == null ? 'Memory' : 'Memory · ${formatPercent(memory!.usedPercent!)}',
          value: memory == null ? '—' : formatBytes(memory.used),
          trend: [for (final x in recent) x.memory?.usedPercent],
          trendMin: 0,
          trendMax: 100,
        ),
        if (memory != null && memory.swapTotal > 0)
          StatTile(
            width: width,
            icon: LucideIcons.layers,
            label: 'Swap · ${formatPercent(memory.swapPercent ?? 0)}',
            value: formatBytes(memory.swapUsed),
            trend: [for (final x in recent) x.memory?.swapPercent],
            trendMin: 0,
            trendMax: 100,
          ),
        StatTile(
          width: width,
          icon: LucideIcons.gauge,
          label: 'Load (1 min)',
          value: r.load == null ? '—' : r.load!.one.toStringAsFixed(2),
          trend: [for (final x in recent) x.load?.one],
          trendMin: 0,
        ),
        StatTile(
          width: width,
          icon: LucideIcons.arrowDown,
          label: 'Received',
          value: r.rxPerSecond == null ? '—' : formatRate(r.rxPerSecond!),
          trend: [for (final x in recent) x.rxPerSecond],
          trendMin: 0,
        ),
        StatTile(
          width: width,
          icon: LucideIcons.arrowUp,
          label: 'Sent',
          value: r.txPerSecond == null ? '—' : formatRate(r.txPerSecond!),
          trend: [for (final x in recent) x.txPerSecond],
          trendMin: 0,
        ),
        if (r.uptime != null)
          StatTile(width: width, icon: LucideIcons.timer, label: 'Up for', value: _uptime(r.uptime!)),
      ],
    );
  }

  static String _uptime(Duration d) {
    if (d.inDays >= 1) return '${d.inDays} d ${d.inHours.remainder(24)} h';
    return formatDuration(d);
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

    final diskCard = SectionCard(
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
                    fraction: f.usedPercent == null ? null : f.usedPercent! / 100,
                    detail: [
                      '${formatBytes(f.usedBytes)} used, ${formatBytes(f.availableBytes)} free',
                      if (f.type.isNotEmpty) printable(f.type),
                    ].join(' · '),
                  ),
                  if ((f.inodesPercent ?? 0) >= 80)
                    UsageBar(
                      label: 'inodes',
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
    final netCard = SectionCard(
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
                              child: Text(printable(i.name), maxLines: 1, overflow: TextOverflow.ellipsis).small(),
                            ),
                            _rate('↓', i.rxPerSecond),
                            const SizedBox(width: Space.md),
                            _rate('↑', i.txPerSecond),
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
        : SectionCard(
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
                          const Padding(
                            padding: EdgeInsets.only(right: Space.xs),
                            child: Icon(LucideIcons.triangleAlert, size: 13, color: StatusColors.warning),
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

    final systemCard = _systemCard(r, widget.facts);
    final cores = r.corePercents;
    final coresCard = cores.isEmpty
        ? null
        : SectionCard(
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
            for (final (i, w) in cards.indexed) ...[if (i > 0) const SizedBox(height: Space.lg), w],
          ],
        );
        if (c.maxWidth < 900) return column([...left, ...right]);
        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(child: column(left)),
            const SizedBox(width: Space.lg),
            Expanded(child: column(right)),
          ],
        );
      },
    );
  }

  /// What the server is: names, system, processor, memory, hardware.
  static Widget _systemCard(ServerReading r, HostFacts? f) {
    final memory = r.memory;
    final uptime = r.uptime;
    final rows = <(String, String)>[
      if (f != null && f.hostname.isNotEmpty) ('Host name', f.hostname),
      if (f != null && f.systemLabel.isNotEmpty) ('Operating system', f.systemLabel),
      if (f != null && (f.cpuModel.isNotEmpty || f.cpuCount > 0))
        (
          'Processor',
          [
            if (f.cpuModel.isNotEmpty) f.cpuModel,
            if (f.cpuCount > 0) '${f.cpuCount} processor${f.cpuCount == 1 ? '' : 's'}',
          ].join(' · '),
        ),
      if (memory != null)
        (
          'Memory',
          [formatBytes(memory.total), if (memory.swapTotal > 0) '${formatBytes(memory.swapTotal)} swap'].join(' · '),
        ),
      if (f != null && f.hardwareLabel.isNotEmpty) ('Hardware', f.hardwareLabel),
      if (f != null && f.biosVersion.isNotEmpty) ('Firmware', f.biosVersion),
      if (uptime != null) ('Running since', formatDateTime(r.at.subtract(uptime))),
    ];
    return SectionCard(
      title: 'System',
      child: rows.isEmpty
          ? const Text('Nothing reported yet.').small().muted()
          : w.Table(
              columnWidths: const {0: w.IntrinsicColumnWidth(), 1: w.FlexColumnWidth()},
              children: [
                for (final (label, value) in rows)
                  w.TableRow(
                    children: [
                      Padding(
                        padding: const EdgeInsets.only(top: 3, bottom: 3, right: Space.lg),
                        child: Text(label).small().muted(),
                      ),
                      Padding(padding: const EdgeInsets.symmetric(vertical: 3), child: Text(printable(value)).small()),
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

  static Widget _rate(String arrow, double v) => SizedBox(
    width: 96,
    child: Text(
      '$arrow ${formatRate(v)}',
      textAlign: TextAlign.right,
      style: const TextStyle(fontSize: 13, fontFeatures: [FontFeature.tabularFigures()]),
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
    return SectionCard(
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
            child: Text(open ? 'Hide' : 'Show processes'),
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
