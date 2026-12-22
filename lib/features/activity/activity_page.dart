import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../app/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../core/errors/app_exception.dart';
import '../../core/security/private_files.dart';
import '../../core/utilities/format.dart';
import '../../domain/entities/entities.dart';
import '../../shared/dialogs/app_dialogs.dart';
import '../../shared/files/user_files.dart';
import '../../shared/layout.dart';
import '../../shared/widgets/app_select.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/skeleton.dart';
import 'activity_export.dart';

/// Events matching a filter, newest first.
final activityEventsProvider = StreamProvider.autoDispose.family<List<ActivityEvent>, ActivityFilter>(
  (ref, filter) => ref.watch(activityRepositoryProvider).watch(filter),
);

enum _Range {
  day('Last 24 hours', Duration(days: 1)),
  week('Last 7 days', Duration(days: 7)),
  month('Last 30 days', Duration(days: 30)),
  all('All time', null);

  const _Range(this.label, this.span);
  final String label;
  final Duration? span;
}

IconData activityIcon(ActivityCategory c) => switch (c) {
  ActivityCategory.connection => LucideIcons.plug,
  ActivityCategory.authentication => LucideIcons.lockKeyhole,
  ActivityCategory.security => LucideIcons.shieldCheck,
  ActivityCategory.transfer => LucideIcons.arrowUpDown,
  ActivityCategory.tunnel => LucideIcons.arrowLeftRight,
  ActivityCategory.command => LucideIcons.squareTerminal,
  ActivityCategory.service => LucideIcons.cog,
  ActivityCategory.container => LucideIcons.container,
  ActivityCategory.database => LucideIcons.database,
  ActivityCategory.automation => LucideIcons.workflow,
  ActivityCategory.credential => LucideIcons.keyRound,
  ActivityCategory.configuration => LucideIcons.slidersHorizontal,
  ActivityCategory.job => LucideIcons.listChecks,
  ActivityCategory.system => LucideIcons.monitor,
};

/// The categories the filter offers: those the app records. Jobs were removed
/// after 0.3.0, and commands, services, containers, databases and automation
/// belong to modules that don't exist yet. Old events of any category still
/// show under "All categories".
final List<ActivityCategory> activityFilterCategories = ActivityCategory.values
    .where(
      (c) => !const {
        ActivityCategory.job,
        ActivityCategory.command,
        ActivityCategory.service,
        ActivityCategory.container,
        ActivityCategory.database,
        ActivityCategory.automation,
      }.contains(c),
    )
    .toList(growable: false);

Color _outcomeColor(ActivityOutcome o, ThemeData theme) => switch (o) {
  ActivityOutcome.success => StatusColors.success,
  ActivityOutcome.failure => StatusColors.danger,
  ActivityOutcome.cancelled => StatusColors.warning,
  ActivityOutcome.info => theme.colorScheme.mutedForeground,
};

/// The local activity history: search, filters, details and export.
class ActivityPage extends ConsumerStatefulWidget {
  const ActivityPage({super.key, this.connectionId});

  /// Shows only this server's events at first.
  final String? connectionId;

  @override
  ConsumerState<ActivityPage> createState() => _ActivityPageState();
}

class _ActivityPageState extends ConsumerState<ActivityPage> {
  final _search = TextEditingController();
  ActivityCategory? _category;
  ActivityOutcome? _outcome;
  _Range _range = _Range.week;
  late String? _connectionId = widget.connectionId;

  /// Fixed when the range is chosen, so the query does not change on every
  /// rebuild.
  DateTime? _from = DateTime.now().subtract(_Range.week.span!);

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  ActivityFilter get _filter => ActivityFilter(
    text: _search.text,
    categories: {?_category},
    outcomes: {?_outcome},
    connectionId: _connectionId,
    from: _from,
  );

  void _setRange(_Range r) => setState(() {
    _range = r;
    _from = r.span == null ? null : DateTime.now().subtract(r.span!);
  });

  Future<void> _export(List<ActivityEvent> events, Map<String, String> names) async {
    final format = await showAppDialog<String>(
      context,
      (ctx) => AppDialog(
        title: 'Export activity',
        subtitle: '${events.length} event${events.length == 1 ? '' : 's'} as shown',
        icon: LucideIcons.fileDown,
        actions: [
          OutlineButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          OutlineButton(onPressed: () => Navigator.of(ctx).pop('json'), child: const Text('JSON')),
          PrimaryButton(onPressed: () => Navigator.of(ctx).pop('csv'), child: const Text('CSV')),
        ],
        child: const Text(
          'The file is saved where you choose and stays on this computer. Secrets were removed when the '
          'events were recorded; summaries can still contain host names, user names and paths.',
        ).small(),
      ),
    );
    if (format == null || !mounted) return;
    final stamp = DateTime.now().toIso8601String().replaceAll(':', '-').substring(0, 19);
    final saved = await guarded(context, () async {
      final where = await saveTextAs(
        fileName: 'handu-activity-$stamp.$format',
        title: 'Save activity',
        content: format == 'csv'
            ? ActivityExport.toCsv(events, serverNames: names)
            : ActivityExport.toJson(events, serverNames: names),
      );
      await PrivateFiles.restrictSaved(where);
      return where;
    }, errorTitle: 'Export failed');
    if (saved != null && mounted) showSuccess(context, 'Saved to $saved');
  }

  Future<void> _clear() async {
    final ok = await confirmDialog(
      context,
      title: 'Clear the activity history?',
      message: 'Every recorded event is deleted from this computer. This cannot be undone.',
      confirmLabel: 'Clear history',
      destructive: true,
    );
    if (ok && mounted) await guarded(context, () => ref.read(activityRepositoryProvider).clear());
  }

  @override
  Widget build(BuildContext context) {
    final filter = _filter;
    final async = ref.watch(activityEventsProvider(filter));
    final events = async.value ?? const <ActivityEvent>[];
    final connections = ref.watch(connectionsProvider).value ?? const <ConnectionProfile>[];
    final names = {for (final c in connections) c.id: c.name};
    final recording = ref.watch(settingsProvider.select((s) => s.recordActivity));
    final retention = ref.watch(settingsProvider.select((s) => s.activityRetentionDays));
    final filtered = !filter.isEmpty || _range != _Range.all;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'Activity',
          subtitle: recording
              ? 'What was done from this computer. Kept here for $retention ${retention == 1 ? 'day' : 'days'}; never sent anywhere.'
              : 'Recording is turned off. Turn it on in Settings, under Backup and data.',
          actions: [
            OutlineButton(
              size: ButtonSize.small,
              leading: const Icon(LucideIcons.fileDown, size: 14),
              onPressed: events.isEmpty ? null : () => _export(events, names),
              child: const Text('Export…'),
            ),
            OutlineButton(
              size: ButtonSize.small,
              leading: const Icon(LucideIcons.trash2, size: 14),
              onPressed: events.isEmpty && !filtered ? null : _clear,
              child: const Text('Clear history…'),
            ),
          ],
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            Layout.isPhone(context) ? Space.lg : Space.xl,
            Space.md,
            Layout.isPhone(context) ? Space.lg : Space.xl,
            Space.sm,
          ),
          child: Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: Layout.isPhone(context) ? double.infinity : 260,
                child: TextField(
                  controller: _search,
                  placeholder: const Text('Search summary, target or action'),
                  features: const [InputFeature.leading(Icon(LucideIcons.search, size: 14))],
                  onChanged: (_) => setState(() {}),
                ),
              ),
              AppSelect<_Range>(
                value: _range,
                options: _Range.values,
                label: (r) => r.label,
                onChanged: (r) => _setRange(r ?? _Range.week),
              ),
              AppSelect<ActivityCategory?>(
                value: _category,
                options: [null, ...activityFilterCategories],
                label: (c) => c?.label ?? 'All categories',
                onChanged: (c) => setState(() => _category = c),
              ),
              AppSelect<ActivityOutcome?>(
                value: _outcome,
                options: [null, ...ActivityOutcome.values],
                label: (o) => o?.label ?? 'Any outcome',
                onChanged: (o) => setState(() => _outcome = o),
              ),
              if (connections.isNotEmpty)
                AppSelect<String?>(
                  value: _connectionId,
                  options: [null, ...connections.map((c) => c.id)],
                  label: (id) => id == null ? 'All servers' : names[id] ?? 'Removed server',
                  onChanged: (id) => setState(() => _connectionId = id),
                ),
            ],
          ),
        ),
        Expanded(
          child: switch (async) {
            // Errors first: while Riverpod retries a failed read the state is
            // also "loading", which would otherwise keep the skeleton up.
            _ when async.hasError => Padding(
              padding: const EdgeInsets.all(Space.xl),
              // The cause goes through AppException, which redacts secrets.
              child: ErrorPanel(
                message: 'Could not read the activity history.',
                hint: _cause(async.error!),
                onRetry: () => ref.invalidate(activityEventsProvider(filter)),
              ),
            ),
            _ when async.isLoading && events.isEmpty => const SkeletonList(),
            _ when events.isEmpty => EmptyState(
              icon: LucideIcons.history,
              title: filtered ? 'Nothing matches' : 'No activity yet',
              message: !recording
                  ? 'Nothing new is listed while recording is off.'
                  : filtered
                  ? 'Try a longer time range or fewer filters.'
                  : 'Connections, transfers and changes you make are listed here.',
              action: !recording
                  ? OutlineButton(
                      onPressed: () => context.go('/settings?section=data'),
                      child: const Text('Open settings'),
                    )
                  : null,
            ),
            _ => ListView.builder(
              padding: EdgeInsets.fromLTRB(
                Layout.isPhone(context) ? Space.lg : Space.xl,
                0,
                Layout.isPhone(context) ? Space.lg : Space.xl,
                Space.xl,
              ),
              itemCount: events.length + (events.length >= filter.limit ? 1 : 0),
              itemBuilder: (context, i) => i == events.length
                  ? Padding(
                      padding: const EdgeInsets.all(Space.md),
                      child: Text(
                        'Showing the newest ${filter.limit} events. Narrow the filters or export to see more.',
                      ).xSmall().muted(),
                    )
                  : _EventRow(event: events[i], serverName: names[events[i].connectionId]),
            ),
          },
        ),
      ],
    );
  }
}

class _EventRow extends StatelessWidget {
  const _EventRow({required this.event, required this.serverName});
  final ActivityEvent event;
  final String? serverName;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final e = event;
    final color = _outcomeColor(e.outcome, theme);
    return Semantics(
      button: true,
      label: '${e.category.label}, ${e.outcome.label}: ${e.summary}',
      child: Clickable(
        onPressed: () => showActivityDetails(context, e, serverName: serverName),
        mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.click),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: Space.md),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: theme.colorScheme.border)),
          ),
          child: Row(
            children: [
              // The category is in the icon, and in its tooltip and the row's label.
              Tooltip(
                tooltip: (_) => TooltipContainer(child: Text(e.category.label)),
                child: Icon(activityIcon(e.category), size: 15, color: color),
              ),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(e.summary, maxLines: 2, overflow: TextOverflow.ellipsis).small(),
                    const SizedBox(height: Space.xxs),
                    Wrap(
                      spacing: Space.md,
                      children: [
                        if (serverName != null) Text(serverName!, overflow: TextOverflow.ellipsis).xSmall().muted(),
                        if (e.target.isNotEmpty && e.target != serverName)
                          Text(
                            e.target,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: monoFont,
                              fontSize: 12,
                              color: theme.colorScheme.mutedForeground,
                            ),
                          ),
                        if (e.duration != null) Text(formatDuration(e.duration!)).xSmall().muted(),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Space.sm),
              if (e.outcome != ActivityOutcome.success && e.outcome != ActivityOutcome.info)
                Padding(
                  padding: const EdgeInsets.only(right: Space.sm),
                  child: Pill(label: e.outcome.label, color: color),
                ),
              Tooltip(
                tooltip: (_) => TooltipContainer(child: Text(formatDateTime(e.at))),
                child: Text(formatRelative(e.at)).xSmall().muted(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows every field of an event, with a button to copy it as text.
Future<void> showActivityDetails(BuildContext context, ActivityEvent e, {String? serverName}) {
  final rows = <(String, String)>[
    ('Time', formatDateTime(e.at)),
    ('Category', e.category.label),
    ('Action', e.action),
    ('Outcome', e.outcome.label),
    if (serverName != null || e.connectionId != null) ('Server', serverName ?? 'Removed server'),
    if (e.target.isNotEmpty) ('Target', e.target),
    if (e.duration != null) ('Duration', formatDuration(e.duration!)),
    for (final d in e.details.entries) (d.key, d.value),
  ];
  final text = [e.summary, for (final (k, v) in rows) '$k: $v'].join('\n');
  return showAppDialog<void>(
    context,
    (ctx) => AppDialog(
      title: e.summary,
      icon: activityIcon(e.category),
      width: 560,
      actions: [
        OutlineButton(
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: text));
            if (ctx.mounted) showSuccess(ctx, 'Event details copied');
          },
          leading: const Icon(LucideIcons.copy, size: 14),
          child: const Text('Copy'),
        ),
        PrimaryButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Close')),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (k, v) in rows)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.xs),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(width: 110, child: Text(k).xSmall().muted()),
                  Expanded(
                    child: SelectableText(v, style: const TextStyle(fontSize: TypeScale.body)),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

/// A failed read's cause, redacted, with its hint when there is one.
String _cause(Object error) {
  final e = AppException.from(error);
  return e.hint == null ? e.message : '${e.message} ${e.hint}';
}
