import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../app/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../core/errors/app_exception.dart';
import '../../core/utilities/format.dart';
import '../../domain/entities/entities.dart';
import '../../domain/services/execution_gate.dart';
import '../../shared/dialogs/app_dialogs.dart';
import '../../shared/files/user_files.dart';
import '../../shared/layout.dart';
import '../../shared/widgets/command_risk.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/skeleton.dart';
import 'job_engine.dart';
import 'job_providers.dart';
import 'run_command_job.dart';

Color _stateColor(JobState s, ThemeData theme) => switch (s) {
  JobState.queued => theme.colorScheme.mutedForeground,
  JobState.running => StatusColors.info,
  JobState.completed => StatusColors.success,
  JobState.failed => StatusColors.danger,
  JobState.cancelled || JobState.interrupted => StatusColors.warning,
};

IconData _stateIcon(JobState s) => switch (s) {
  JobState.queued => LucideIcons.clock,
  JobState.running => LucideIcons.loaderCircle,
  JobState.completed => LucideIcons.circleCheck,
  JobState.failed => LucideIcons.circleX,
  JobState.cancelled => LucideIcons.circleSlash,
  JobState.interrupted => LucideIcons.circleAlert,
};

/// Background jobs started from this computer, with their logs.
class JobsPage extends ConsumerStatefulWidget {
  const JobsPage({super.key, this.selectId});
  final String? selectId;

  @override
  ConsumerState<JobsPage> createState() => _JobsPageState();
}

class _JobsPageState extends ConsumerState<JobsPage> {
  late String? _selected = widget.selectId;

  @override
  void didUpdateWidget(JobsPage old) {
    super.didUpdateWidget(old);
    if (widget.selectId != old.selectId && widget.selectId != null) _selected = widget.selectId;
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(recentJobsProvider);
    ref.watch(jobEngineChangesProvider);
    final jobs = async.value ?? const <JobRecord>[];
    final engine = ref.watch(jobEngineProvider);
    final names = {for (final c in ref.watch(connectionsProvider).value ?? const <ConnectionProfile>[]) c.id: c.name};
    final phone = Layout.isPhone(context);
    final selected = jobs.where((j) => j.id == _selected).firstOrNull;

    final list = switch (async) {
      AsyncError(:final error) => Padding(
        padding: const EdgeInsets.all(Space.xl),
        child: ErrorPanel(message: 'Could not read the jobs.', hint: '$error'),
      ),
      _ when async.isLoading && jobs.isEmpty => const SkeletonList(),
      _ when jobs.isEmpty => const EmptyState(
        icon: LucideIcons.listChecks,
        title: 'No jobs yet',
        message: 'Work you start in the background, such as a snippet run on a server, is listed here with its output.',
      ),
      _ => ListView.builder(
        padding: EdgeInsets.fromLTRB(phone ? Space.lg : Space.xl, Space.md, phone ? Space.lg : Space.md, Space.xl),
        itemCount: jobs.length,
        itemBuilder: (context, i) => _JobRow(
          job: jobs[i],
          serverName: names[jobs[i].connectionId],
          selected: jobs[i].id == _selected,
          waiting: jobs[i].state == JobState.queued && !engine.isScheduled(jobs[i].id),
          onTap: () => setState(() => _selected = jobs[i].id),
        ),
      ),
    };

    const header = PageHeader(
      title: 'Jobs',
      subtitle: 'Background work started from this computer. A job stops when the app closes.',
    );

    if (phone && selected != null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.sm, Space.sm, Space.lg, 0),
            child: Row(
              children: [
                GhostButton(
                  size: ButtonSize.small,
                  leading: const Icon(LucideIcons.arrowLeft, size: 14),
                  onPressed: () => setState(() => _selected = null),
                  child: const Text('All jobs'),
                ),
              ],
            ),
          ),
          Expanded(
            child: _JobDetail(job: selected, serverName: names[selected.connectionId]),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Expanded(
          child: phone
              ? list
              : Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(width: 400, child: list),
                    VerticalDivider(width: 1, color: Theme.of(context).colorScheme.border),
                    Expanded(
                      child: selected == null
                          ? const EmptyState(icon: LucideIcons.mousePointerClick, title: 'Select a job')
                          : _JobDetail(
                              key: ValueKey(selected.id),
                              job: selected,
                              serverName: names[selected.connectionId],
                            ),
                    ),
                  ],
                ),
        ),
      ],
    );
  }
}

class _JobRow extends StatelessWidget {
  const _JobRow({
    required this.job,
    required this.serverName,
    required this.selected,
    required this.waiting,
    required this.onTap,
  });
  final JobRecord job;
  final String? serverName;
  final bool selected;

  /// Queued in an earlier session; waits for the user.
  final bool waiting;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = _stateColor(job.state, theme);
    return Semantics(
      button: true,
      selected: selected,
      label: '${job.title}, ${job.state.label}',
      child: Clickable(
        onPressed: onTap,
        mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.click),
        child: Container(
          margin: const EdgeInsets.only(bottom: Space.xs),
          padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm + 2),
          decoration: BoxDecoration(
            color: selected ? theme.colorScheme.accent : null,
            borderRadius: BorderRadius.circular(theme.radiusMd),
          ),
          child: Row(
            children: [
              Icon(_stateIcon(job.state), size: 15, color: color),
              const SizedBox(width: Space.md),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(job.title, maxLines: 1, overflow: TextOverflow.ellipsis).small().medium(),
                    Text(
                      [
                        waiting ? 'waiting for you' : job.state.label.toLowerCase(),
                        ?serverName,
                        formatRelative(job.createdAt),
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ).xSmall().muted(),
                    if (job.state == JobState.running) ...[
                      const SizedBox(height: Space.xs),
                      LinearProgressIndicator(value: job.progress),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _JobDetail extends ConsumerStatefulWidget {
  const _JobDetail({super.key, required this.job, required this.serverName});
  final JobRecord job;
  final String? serverName;

  @override
  ConsumerState<_JobDetail> createState() => _JobDetailState();
}

class _JobDetailState extends ConsumerState<_JobDetail> {
  final _scroll = ScrollController();
  bool _follow = true;

  @override
  void initState() {
    super.initState();
    _scroll.addListener(() {
      if (!_scroll.hasClients) return;
      _follow = _scroll.position.pixels >= _scroll.position.maxScrollExtent - 24;
    });
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  JobEngine get _engine => ref.read(jobEngineProvider);

  Future<void> _runAgain() async {
    final job = widget.job;
    Map<String, Object?>? params;
    if (job.kind == RunCommandJob.id) {
      final command = '${job.params['command'] ?? ''}';
      final connectionId = job.connectionId;
      final server = connectionId == null ? null : await ref.read(connectionRepositoryProvider).getById(connectionId);
      if (!mounted) return;
      if (server == null) {
        return showError(context, AppException(FailureKind.notFound, 'The server of this job is no longer saved.'));
      }
      // The policy may have changed since the job first ran; ask it afresh.
      final decision = ExecutionGate.decide(policy: server.executionPolicy, command: command, server: server.name);
      if (decision case ExecutionRefused(:final reason)) {
        return showError(context, AppException(FailureKind.notAllowed, reason));
      }
      final needsApproval = decision is ExecutionNeedsApproval;
      final assessment = decision.assessment;
      if (needsApproval || assessment.isDestructive || job.state == JobState.interrupted) {
        final ok = await confirmDialog(
          context,
          title: 'Run this command again?',
          message: [
            if (job.state == JobState.interrupted)
              'The previous run was interrupted; it may have finished on the server.',
            [
              '${assessment.risk.label}${assessment.reasons.isEmpty ? '' : ': ${assessment.reasons.take(3).join('; ')}'}.',
              if (needsApproval) '${server.name} asks before commands that may change the system.',
            ].join(' '),
            'Server: ${server.name} (${server.username}@${server.host})\n\n$command',
          ].join('\n\n'),
          confirmLabel: CommandRiskNote.actionLabel(decision, run: 'Run again'),
          destructive: assessment.isDestructive,
        );
        if (!ok || !mounted) return;
      }
      // An approval covers this run only, so an earlier one is not carried over.
      params = {...job.params}..remove('approved');
      if (needsApproval) params['approved'] = true;
    }
    await guarded(context, () => _engine.resume(job.id, params: params));
  }

  Future<String> _fullLog() async {
    final lines = await ref.read(jobRepositoryProvider).log(widget.job.id);
    return lines.map((l) => '${formatDateTime(l.at)} ${l.level.name.padRight(7)} ${l.message}').join('\n');
  }

  Future<void> _copyLog() async {
    await guarded(context, () async {
      await Clipboard.setData(ClipboardData(text: await _fullLog()));
      if (mounted) showSuccess(context, 'Copied');
    });
  }

  Future<void> _saveLog() async {
    await guarded(context, () async {
      final stamp = formatDateTime(widget.job.createdAt).replaceAll(RegExp(r'[^0-9A-Za-z]+'), '-');
      await saveTextAs(fileName: 'job-$stamp.log', content: await _fullLog(), title: 'Save the job log');
    });
  }

  Future<void> _remove() async {
    final ok = await confirmDialog(
      context,
      title: 'Remove this job?',
      message: 'The job and its log are deleted from this computer.',
      confirmLabel: 'Remove',
      destructive: true,
    );
    if (ok && mounted) {
      await guarded(context, () => _engine.delete(widget.job.id));
    }
  }

  @override
  Widget build(BuildContext context) {
    final job = widget.job;
    final theme = Theme.of(context);
    final engine = ref.watch(jobEngineProvider);
    ref.watch(jobEngineChangesProvider);
    final scheduled = engine.isScheduled(job.id);
    final log = ref.watch(jobLogProvider(job.id)).value ?? const <JobLogEntry>[]; // newest _shownLines
    if (_follow && job.state == JobState.running) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
      });
    }
    final serverGone = job.executionMode == JobExecutionMode.sshSession && widget.serverName == null;
    final canRunAgain = !scheduled && job.state != JobState.completed && engine.kinds.contains(job.kind) && !serverGone;
    final pad = Layout.isPhone(context) ? Space.lg : Space.xl;

    final facts = <(String, String)>[
      ('Server', widget.serverName ?? (job.connectionId == null ? 'This computer' : 'Removed server')),
      ('Created', formatDateTime(job.createdAt)),
      if (job.startedAt != null) ('Started', formatDateTime(job.startedAt!)),
      if (job.finishedAt != null) ('Finished', formatDateTime(job.finishedAt!)),
      if (job.duration != null) ('Duration', formatDuration(job.duration!)),
      ('Attempts', '${job.attempts} of ${job.maxAttempts}'),
      if (job.kind == RunCommandJob.id) ('Command', '${job.params['command'] ?? ''}'),
      if (job.result != null)
        for (final e in job.result!.entries) (e.key, '${e.value}'),
    ];

    return ListView(
      padding: EdgeInsets.fromLTRB(pad, Space.lg, pad, Space.xl),
      children: [
        Row(
          children: [
            Icon(_stateIcon(job.state), size: 18, color: _stateColor(job.state, theme)),
            const SizedBox(width: Space.sm),
            Expanded(child: Text(job.title, maxLines: 2, overflow: TextOverflow.ellipsis).semiBold()),
            const SizedBox(width: Space.sm),
            Pill(
              label: job.state == JobState.queued && !scheduled ? 'waiting for you' : job.state.label.toLowerCase(),
              color: _stateColor(job.state, theme),
            ),
          ],
        ),
        const SizedBox(height: Space.md),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            if (scheduled)
              OutlineButton(
                size: ButtonSize.small,
                leading: const Icon(LucideIcons.circleStop, size: 14),
                onPressed: () => guarded(context, () => _engine.cancel(job.id)),
                child: const Text('Cancel'),
              ),
            if (canRunAgain)
              OutlineButton(
                size: ButtonSize.small,
                leading: const Icon(LucideIcons.play, size: 14),
                onPressed: _runAgain,
                child: Text(job.state == JobState.queued ? 'Start' : 'Run again'),
              ),
            if (job.state == JobState.queued && !scheduled)
              OutlineButton(
                size: ButtonSize.small,
                onPressed: () => guarded(context, () => _engine.cancel(job.id)),
                child: const Text('Cancel'),
              ),
            OutlineButton(
              size: ButtonSize.small,
              leading: const Icon(LucideIcons.copy, size: 14),
              onPressed: log.isEmpty ? null : _copyLog,
              child: const Text('Copy log'),
            ),
            OutlineButton(
              size: ButtonSize.small,
              leading: const Icon(LucideIcons.download, size: 14),
              onPressed: log.isEmpty ? null : _saveLog,
              child: const Text('Save log…'),
            ),
            if (!scheduled)
              OutlineButton(
                size: ButtonSize.small,
                leading: const Icon(LucideIcons.trash2, size: 14),
                onPressed: _remove,
                child: const Text('Remove'),
              ),
          ],
        ),
        if (job.state == JobState.queued && !scheduled) ...[
          const SizedBox(height: Space.md),
          const NoticePanel(
            message: 'This job was waiting when the app closed.',
            hint: 'Nothing runs on your servers at start-up without you. Start it or cancel it.',
          ),
        ],
        if (job.errorMessage != null && job.state != JobState.running) ...[
          const SizedBox(height: Space.md),
          ErrorPanel(message: job.errorMessage!),
        ],
        if (job.state == JobState.running && job.progressLabel.isNotEmpty) ...[
          const SizedBox(height: Space.md),
          Text(job.progressLabel).small().muted(),
        ],
        const SizedBox(height: Space.md),
        SectionCard(
          title: 'Details',
          child: Column(
            children: [
              for (final (k, v) in facts)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.xs),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(width: 100, child: Text(k).xSmall().muted()),
                      Expanded(
                        child: SelectableText(
                          v,
                          style: k == 'Command'
                              ? const TextStyle(fontFamily: monoFont, package: monoPackage, fontSize: 12)
                              : const TextStyle(fontSize: 12.5),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        SectionCard(
          title: 'Log',
          trailing: Text(
            log.length >= _shownLines ? 'last $_shownLines lines' : '${log.length} line${log.length == 1 ? '' : 's'}',
          ).xSmall().muted(),
          child: log.isEmpty
              ? const Text('Nothing logged yet.').xSmall().muted()
              : Container(
                  constraints: const BoxConstraints(maxHeight: 420),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.muted,
                    borderRadius: BorderRadius.circular(theme.radiusMd),
                  ),
                  child: ListView.builder(
                    controller: _scroll,
                    shrinkWrap: true,
                    padding: const EdgeInsets.all(Space.sm),
                    itemCount: log.length,
                    itemBuilder: (context, i) => _LogLine(entry: log[i]),
                  ),
                ),
        ),
      ],
    );
  }
}

/// How many of the newest log lines the page shows; Copy and Save take all.
const _shownLines = 2000;

class _LogLine extends StatelessWidget {
  const _LogLine({required this.entry});
  final JobLogEntry entry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = switch (entry.level) {
      JobLogLevel.error => StatusColors.danger,
      JobLogLevel.warning => StatusColors.warning,
      JobLogLevel.info => theme.colorScheme.mutedForeground,
      JobLogLevel.output => theme.colorScheme.foreground,
    };
    return Text(
      entry.message,
      style: TextStyle(fontFamily: monoFont, package: monoPackage, fontSize: 12, color: color, height: 1.35),
    );
  }
}

/// Opens the Jobs page on [jobId].
void showJob(BuildContext context, String jobId) =>
    GoRouter.of(context).go('/jobs?id=${Uri.encodeQueryComponent(jobId)}');
