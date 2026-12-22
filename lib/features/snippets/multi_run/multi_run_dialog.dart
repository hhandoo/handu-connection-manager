import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/security/command_policy.dart';
import '../../../core/utilities/format.dart';
import '../../../domain/entities/entities.dart';
import '../../../domain/services/snippet_template.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/layout.dart';
import '../../../shared/widgets/common.dart';
import '../../activity/activity_recorder.dart';
import '../../remote/command_runner.dart';
import '../../remote/remote_access.dart';
import '../../remote/remote_providers.dart';
import '../../settings/app_lock.dart';
import '../snippet_runner.dart';
import 'multi_run_service.dart';

/// What the user chose in the server picker.
class MultiRunChoice {
  const MultiRunChoice(this.profiles, {this.elevation = Elevation.none});
  final List<ConnectionProfile> profiles;
  final Elevation elevation;
}

/// "Run on…": fills the snippet's placeholders, lets the user pick servers
/// (one by one, by group or by tag), shows what will run where and what
/// each server's policy allows, asks for confirmation (the number of
/// servers typed for a destructive command on three or more), then runs it
/// and shows each server's status and output.
Future<void> runSnippetOnServers(BuildContext context, WidgetRef ref, CommandSnippet snippet) async {
  final rendered = await renderSnippet(context, snippet);
  if (rendered == null || !context.mounted) return;
  final command = withoutControlCharacters(rendered).trim();
  if (command.isEmpty) return;
  // As they are used: a login, policy or address a server takes from its
  // group is what the picker shows and what the run checks.
  final connections = await ref
      .read(targetResolverProvider)
      .effectiveProfiles(await ref.read(connectionRepositoryProvider).getAll(), ref.read(settingsProvider));
  final groups = await ref.read(groupRepositoryProvider).getAll();
  if (!context.mounted) return;
  if (connections.isEmpty) {
    showInfo(context, 'Save a connection first.');
    return;
  }
  final choice = await showAppDialog<MultiRunChoice>(
    context,
    (_) => MultiRunPicker(snippet: snippet, command: command, connections: connections, groups: groups),
  );
  if (choice == null || choice.profiles.isEmpty || !context.mounted) return;
  final service = buildMultiRunService(ref, snippet: snippet, command: command, choice: choice);
  final confirmed = await showAppDialog<bool>(
    context,
    (_) => MultiRunConfirm(service: service, alwaysConfirm: snippet.alwaysConfirm),
    dismissible: false,
  );
  if (confirmed != true || !context.mounted) {
    service.dispose();
    return;
  }
  unawaited(ref.read(snippetRepositoryProvider).incrementUse(snippet.id));
  unawaited(service.start(approved: true));
  await showAppDialog<void>(context, (_) => MultiRunResults(service: service), dismissible: false);
  service.dispose();
}

/// The service for a run, wired to the app's connections, policy and
/// activity log.
MultiRunService buildMultiRunService(
  WidgetRef ref, {
  required CommandSnippet snippet,
  required String command,
  required MultiRunChoice choice,
}) => wireMultiRunService(
  snippetName: snippet.name,
  command: command,
  choice: choice,
  access: ref.read(remoteAccessProvider),
  loadStored: ref.read(connectionRepositoryProvider).getById,
  loadEffective: ref.read(effectiveProfileLoaderProvider),
  activity: ref.read(activityRecorderProvider),
);

/// [buildMultiRunService] without Riverpod.
///
/// [choice] holds the servers as they are used (group settings applied):
/// their policy, name, address and user are what the run checks and fills
/// in. Just before a command is sent, the policy is checked again with
/// [loadEffective]. The connection is opened from the server as stored
/// ([loadStored]): [RemoteAccess] resolves it with its group settings, so the
/// login, jump hosts and proxy are the group's where it gives them. A shared
/// connection carries neither agent forwarding nor environment variables.
MultiRunService wireMultiRunService({
  required String snippetName,
  required String command,
  required MultiRunChoice choice,
  required RemoteAccess access,
  required Future<ConnectionProfile?> Function(String id) loadStored,
  required Future<ConnectionProfile?> Function(String id) loadEffective,
  ActivityRecorder? activity,
}) => MultiRunService(
  snippetName: snippetName,
  template: command,
  profiles: choice.profiles,
  elevation: choice.elevation,
  activity: activity,
  loadProfile: loadEffective,
  connect: (profile) async {
    final stored = await loadStored(profile.id);
    if (stored == null) throw AppException(FailureKind.notFound, '${profile.name} is no longer saved.');
    final lease = await access.lease(stored);
    return MultiRunLink(lease.runner, lease.release);
  },
);

/// Picks the servers to run on.
class MultiRunPicker extends StatefulWidget {
  const MultiRunPicker({
    super.key,
    required this.snippet,
    required this.command,
    required this.connections,
    required this.groups,
  });

  final CommandSnippet snippet;
  final String command;
  final List<ConnectionProfile> connections;
  final List<ConnectionGroup> groups;

  @override
  State<MultiRunPicker> createState() => _MultiRunPickerState();
}

class _MultiRunPickerState extends State<MultiRunPicker> {
  final _selected = <String>{};
  final _query = TextEditingController();
  bool _sudo = false;
  late final _tree = GroupTree(widget.groups);
  late final _sorted = [...widget.connections]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  late final _tags = {for (final c in widget.connections) ...c.tags}.toList()..sort();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  List<ConnectionProfile> get _visible {
    final q = _query.text.trim().toLowerCase();
    if (q.isEmpty) return _sorted;
    return _sorted
        .where(
          (c) =>
              c.name.toLowerCase().contains(q) ||
              c.host.toLowerCase().contains(q) ||
              c.tags.any((t) => t.toLowerCase().contains(q)) ||
              _tree.path(c.groupId).toLowerCase().contains(q),
        )
        .toList();
  }

  void _addGroup(String groupId) {
    final ids = {groupId, ..._tree.descendants(groupId)};
    setState(() {
      for (final c in widget.connections) {
        if (c.groupId != null && ids.contains(c.groupId)) _selected.add(c.id);
      }
    });
  }

  void _addTag(String tag) => setState(() {
    for (final c in widget.connections) {
      if (c.tags.contains(tag)) _selected.add(c.id);
    }
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final visible = _visible;
    final tooMany = _selected.length > MultiRunService.maxTargets;
    final groups = [...widget.groups]..sort((a, b) => _tree.path(a.id).compareTo(_tree.path(b.id)));
    final count = Text(
      tooMany
          ? 'At most ${MultiRunService.maxTargets} servers at once.'
          : '${_selected.length} server${_selected.length == 1 ? '' : 's'} chosen',
    ).xSmall().muted();
    return AppDialog(
      title: 'Run "${widget.snippet.name}" on…',
      subtitle: 'Choose the servers. Nothing runs until you confirm on the next step.',
      icon: LucideIcons.play,
      width: 640,
      actions: [
        // On a phone the actions wrap, where Expanded cannot be used.
        if (Layout.isPhone(context)) count else Expanded(child: count),
        OutlineButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        PrimaryButton(
          onPressed: _selected.isEmpty || tooMany
              ? null
              : () => Navigator.of(context).pop(
                  MultiRunChoice([
                    for (final c in _sorted)
                      if (_selected.contains(c.id)) c,
                  ], elevation: _sudo ? Elevation.sudo : Elevation.none),
                ),
          child: const Text('Review…'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _CommandBox(text: widget.command),
          const SizedBox(height: Space.sm),
          Wrap(
            spacing: Space.xs,
            runSpacing: Space.xs,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (groups.isNotEmpty) ...[
                const Text('Add a group').xSmall().muted(),
                for (final g in groups)
                  OutlineButton(
                    size: ButtonSize.small,
                    density: ButtonDensity.dense,
                    leading: const Icon(LucideIcons.folder, size: 12),
                    onPressed: () => _addGroup(g.id),
                    child: Text(_tree.path(g.id)),
                  ),
              ],
              if (_tags.isNotEmpty) ...[
                const Text('Add a tag').xSmall().muted(),
                for (final t in _tags.take(24))
                  OutlineButton(
                    size: ButtonSize.small,
                    density: ButtonDensity.dense,
                    leading: const Icon(LucideIcons.tag, size: 12),
                    onPressed: () => _addTag(t),
                    child: Text(t),
                  ),
              ],
              if (_selected.isNotEmpty)
                GhostButton(
                  size: ButtonSize.small,
                  density: ButtonDensity.dense,
                  onPressed: () => setState(_selected.clear),
                  child: const Text('Clear choice'),
                ),
            ],
          ),
          const SizedBox(height: Space.sm),
          TextField(
            controller: _query,
            placeholder: const Text('Filter servers'),
            features: const [InputFeature.leading(Icon(LucideIcons.search, size: 14))],
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: Space.xs),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 280),
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final c in visible)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Checkbox(
                      state: _selected.contains(c.id) ? CheckboxState.checked : CheckboxState.unchecked,
                      onChanged: (v) => setState(() {
                        if (v == CheckboxState.checked) {
                          _selected.add(c.id);
                        } else {
                          _selected.remove(c.id);
                        }
                      }),
                      trailing: Expanded(
                        child: Row(
                          children: [
                            EnvironmentRail(environment: c.environment, height: 16),
                            const SizedBox(width: Space.sm),
                            Flexible(child: Text(c.name, overflow: TextOverflow.ellipsis).small()),
                            const SizedBox(width: Space.sm),
                            Flexible(
                              child: Text(
                                c.displayAddress,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontFamily: monoFont,
                                  fontSize: 12,
                                  color: theme.colorScheme.mutedForeground,
                                ),
                              ),
                            ),
                            if (c.groupId != null) ...[
                              const SizedBox(width: Space.sm),
                              Flexible(
                                child: Text(_tree.path(c.groupId), overflow: TextOverflow.ellipsis).xSmall().muted(),
                              ),
                            ],
                            if (c.executionPolicy != ExecutionPolicy.approval) ...[
                              const SizedBox(width: Space.sm),
                              Pill(
                                label: c.executionPolicy.label,
                                color: c.executionPolicy == ExecutionPolicy.off
                                    ? StatusColors.error
                                    : StatusColors.warning,
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: Space.sm),
          Container(height: 1, color: theme.colorScheme.border),
          SettingRow(
            title: 'Run with sudo',
            description:
                'As root through sudo. A password is asked for only when a server needs one, and kept in memory '
                'until that connection closes.',
            control: Switch(value: _sudo, onChanged: (v) => setState(() => _sudo = v)),
          ),
        ],
      ),
    );
  }
}

/// Shows what will run where, what each server's policy allows, and asks
/// for confirmation. Pops true to run.
class MultiRunConfirm extends StatefulWidget {
  const MultiRunConfirm({super.key, required this.service, this.alwaysConfirm = false});
  final MultiRunService service;
  final bool alwaysConfirm;

  @override
  State<MultiRunConfirm> createState() => _MultiRunConfirmState();
}

class _MultiRunConfirmState extends State<MultiRunConfirm> {
  late final _checks = widget.service.check();
  final _typed = TextEditingController();

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  int get _runnable => _checks.where((c) => !c.refused).length;

  List<String> get _destructive => CommandPolicy.destructiveReasons(widget.service.template);

  /// The number of servers must be typed: a destructive command on three
  /// or more.
  bool get _needsTyping => _destructive.isNotEmpty && _runnable >= MultiRunService.typedConfirmationFrom;

  bool get _canRun => _runnable > 0 && (!_needsTyping || _typed.text.trim() == '$_runnable');

  @override
  Widget build(BuildContext context) {
    final s = widget.service;
    final refused = _checks.where((c) => c.refused).toList();
    final approval = _checks.where((c) => c.needsApproval).toList();
    final perServer = MultiRunService.hasPerServerValues(s.template);
    final destructive = _destructive;
    return AppDialog(
      title: 'Run "${s.snippetName}" on $_runnable server${_runnable == 1 ? '' : 's'}?',
      subtitle: 'At most ${s.concurrency} at a time. You can stop it while it runs.',
      icon: destructive.isEmpty ? LucideIcons.play : LucideIcons.triangleAlert,
      width: 640,
      actions: [
        OutlineButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
        (destructive.isEmpty
            ? PrimaryButton(
                onPressed: _canRun ? () => Navigator.of(context).pop(true) : null,
                child: Text('Run on $_runnable'),
              )
            : DestructiveButton(
                onPressed: _canRun ? () => Navigator.of(context).pop(true) : null,
                child: Text('Run on $_runnable'),
              )),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (destructive.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.sm),
              child: Text('Potentially destructive: ${destructive.join(', ')}.').small().semiBold(),
            ),
          _CommandBox(text: perServer ? _checks.first.command : s.template),
          if (perServer)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('As it runs on ${_checks.first.profile.name}; each server gets its own values.')
                  .xSmall()
                  .muted(),
            ),
          if (s.elevation == Elevation.sudo)
            Padding(
              padding: const EdgeInsets.only(top: Space.xs),
              child: const Text('Runs as root through sudo.').xSmall().semiBold(),
            ),
          const SizedBox(height: Space.sm),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 220),
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final c in _checks)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          c.refused
                              ? LucideIcons.ban
                              : c.needsApproval
                              ? LucideIcons.shieldQuestion
                              : LucideIcons.check,
                          size: 14,
                          color: c.refused
                              ? StatusColors.error
                              : c.needsApproval
                              ? StatusColors.warning
                              : StatusColors.success,
                        ),
                        const SizedBox(width: Space.sm),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: Space.sm,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(c.profile.name).small(),
                                  Text(
                                    c.profile.displayAddress,
                                    style: TextStyle(
                                      fontFamily: monoFont,
                                      fontSize: 12,
                                      color: Theme.of(context).colorScheme.mutedForeground,
                                    ),
                                  ),
                                  if (c.profile.environment != EnvironmentTag.none)
                                    Pill(
                                      label: c.profile.environment.label,
                                      color: AppTheme.environmentColor(c.profile.environment.name),
                                    ),
                                ],
                              ),
                              if (c.refusal != null) Text('Will not run: ${c.refusal}').xSmall().muted(),
                              if (c.needsApproval)
                                const Text('Asks before changes: running it here is your approval.').xSmall().muted(),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if (refused.isNotEmpty || approval.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Space.sm),
              child: Text(
                [
                  if (refused.isNotEmpty) '${refused.length} will be skipped: their policy refuses this command.',
                  if (approval.isNotEmpty)
                    '${approval.length} ask before changes; confirming approves the command on them.',
                ].join(' '),
              ).xSmall().muted(),
            ),
          if (_needsTyping) ...[
            const SizedBox(height: Space.md),
            Text('Type $_runnable, the number of servers, to confirm.').small(),
            const SizedBox(height: Space.xs),
            TextField(
              key: const ValueKey('multi-run-count'),
              controller: _typed,
              autofocus: true,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _canRun ? Navigator.of(context).pop(true) : null,
            ),
          ],
        ],
      ),
    );
  }
}

/// The live results: each server's status, exit code and output, with Stop
/// all and Re-run failed. Output is dropped when it closes or the app
/// locks.
class MultiRunResults extends ConsumerStatefulWidget {
  const MultiRunResults({super.key, required this.service});
  final MultiRunService service;

  @override
  ConsumerState<MultiRunResults> createState() => _MultiRunResultsState();
}

class _MultiRunResultsState extends ConsumerState<MultiRunResults> {
  String? _open;

  MultiRunService get s => widget.service;

  @override
  void initState() {
    super.initState();
    ref.listenManual(appLockProvider.select((l) => l.locked), (_, locked) {
      if (locked) s.clearOutput();
    });
  }

  Future<void> _close() async {
    if (s.running) {
      final ok = await confirmDialog(
        context,
        title: 'Stop the run?',
        message: 'Commands still running are stopped, and the ones waiting are skipped.',
        confirmLabel: 'Stop and close',
        destructive: true,
      );
      if (!ok) return;
      s.stopAll();
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: s,
      builder: (context, _) {
        final anyFailed = s.targets.any(
          (t) => t.status == MultiRunStatus.failed || t.status == MultiRunStatus.cancelled,
        );
        return AppDialog(
          title: s.running ? 'Running "${s.snippetName}"' : 'Ran "${s.snippetName}"',
          subtitle: s.summary,
          icon: LucideIcons.listChecks,
          width: 720,
          actions: [
            if (s.running)
              DestructiveButton(onPressed: s.stopAll, child: const Text('Stop all'))
            else if (anyFailed)
              OutlineButton(
                onPressed: () => unawaited(s.rerunFailed(approved: true)),
                child: const Text('Re-run failed'),
              ),
            const Spacer(),
            PrimaryButton(onPressed: () => unawaited(_close()), child: const Text('Close')),
          ],
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 460),
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final t in s.targets) ...[
                  Semantics(
                    button: true,
                    expanded: _open == t.profile.id,
                    label: '${t.profile.name}: ${t.status.label}',
                    child: Clickable(
                      onPressed: () => setState(() => _open = _open == t.profile.id ? null : t.profile.id),
                      mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.click),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(vertical: 5),
                        child: Row(
                          children: [
                            _StatusIcon(status: t.status),
                            const SizedBox(width: Space.sm),
                            EnvironmentRail(environment: t.profile.environment, height: 16),
                            const SizedBox(width: Space.sm),
                            Expanded(child: Text(t.profile.name, overflow: TextOverflow.ellipsis).small()),
                            Text(t.status.label).xSmall().muted(),
                            if (t.exitCode != null) ...[
                              const SizedBox(width: Space.md),
                              Text(
                                'Exit ${t.exitCode}',
                                style: TextStyle(
                                  fontFamily: monoFont,
                                  fontSize: 12,
                                  color: theme.colorScheme.mutedForeground,
                                ),
                              ),
                            ],
                            if (t.duration != null && t.status.finished) ...[
                              const SizedBox(width: Space.md),
                              Text(formatDuration(t.duration!)).xSmall().muted(),
                            ],
                            const SizedBox(width: Space.sm),
                            Icon(_open == t.profile.id ? LucideIcons.chevronUp : LucideIcons.chevronDown, size: 14),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (_open == t.profile.id)
                    Container(
                      margin: const EdgeInsets.only(left: 22, bottom: Space.sm),
                      padding: const EdgeInsets.all(Space.sm),
                      decoration: BoxDecoration(
                        color: theme.colorScheme.muted,
                        borderRadius: BorderRadius.circular(theme.radiusMd),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (t.message != null) Text(t.message!).xSmall().semiBold(),
                          SelectableText(
                            t.output.isEmpty
                                ? (t.status.finished ? '(no output)' : '…')
                                : t.output.split('\n').map((l) => printable(l.replaceAll('\t', '    '))).join('\n'),
                            style: const TextStyle(fontFamily: monoFont, fontSize: TypeScale.chip),
                          ),
                          if (t.truncated) const Text('Output was cut at 1 MiB.').xSmall().muted(),
                          if (t.output.isNotEmpty)
                            Align(
                              alignment: Alignment.centerRight,
                              child: GhostButton(
                                size: ButtonSize.small,
                                leading: const Icon(LucideIcons.copy, size: 12),
                                onPressed: () async {
                                  await Clipboard.setData(ClipboardData(text: t.output));
                                  if (context.mounted) showSuccess(context, 'Output copied');
                                },
                                child: const Text('Copy output'),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

class _StatusIcon extends StatelessWidget {
  const _StatusIcon({required this.status});
  final MultiRunStatus status;

  @override
  Widget build(BuildContext context) {
    final (icon, color) = switch (status) {
      MultiRunStatus.pending => (LucideIcons.clock, Theme.of(context).colorScheme.mutedForeground),
      MultiRunStatus.running => (LucideIcons.loader, StatusColors.info),
      MultiRunStatus.succeeded => (LucideIcons.circleCheck, StatusColors.success),
      MultiRunStatus.failed => (LucideIcons.circleX, StatusColors.error),
      MultiRunStatus.refused => (LucideIcons.ban, StatusColors.warning),
      MultiRunStatus.cancelled => (LucideIcons.circleSlash, Theme.of(context).colorScheme.mutedForeground),
    };
    return Semantics(
      label: status.label,
      child: Icon(icon, size: 14, color: color),
    );
  }
}

class _CommandBox extends StatelessWidget {
  const _CommandBox({required this.text});
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(Space.sm),
      decoration: BoxDecoration(color: theme.colorScheme.muted, borderRadius: BorderRadius.circular(theme.radiusMd)),
      child: Text(
        text,
        maxLines: 8,
        overflow: TextOverflow.ellipsis,
        style: const TextStyle(fontFamily: monoFont, fontSize: 12),
      ),
    );
  }
}

/// Picks a snippet to run on several servers (from the terminal toolbar).
Future<void> pickSnippetAndRunOnServers(BuildContext context, WidgetRef ref) async {
  final snippets = await ref.read(snippetRepositoryProvider).getAll();
  if (!context.mounted) return;
  if (snippets.isEmpty) {
    showInfo(context, 'Save a snippet first (Snippets page).');
    return;
  }
  final chosen = await showAppDialog<CommandSnippet>(context, (_) => _SnippetChooser(snippets: snippets));
  if (chosen == null || !context.mounted) return;
  await runSnippetOnServers(context, ref, chosen);
}

class _SnippetChooser extends StatefulWidget {
  const _SnippetChooser({required this.snippets});
  final List<CommandSnippet> snippets;

  @override
  State<_SnippetChooser> createState() => _SnippetChooserState();
}

class _SnippetChooserState extends State<_SnippetChooser> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final q = _query.text.trim().toLowerCase();
    final list = widget.snippets
        .where((s) => q.isEmpty || s.name.toLowerCase().contains(q) || s.command.toLowerCase().contains(q))
        .toList();
    return AppDialog(
      title: 'Run a snippet on several servers',
      icon: LucideIcons.code,
      width: 560,
      actions: [OutlineButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel'))],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _query,
            autofocus: true,
            placeholder: const Text('Search snippets'),
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) => list.isEmpty ? null : Navigator.of(context).pop(list.first),
          ),
          const SizedBox(height: Space.sm),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 320),
            child: ListView(
              shrinkWrap: true,
              children: [
                for (final s in list)
                  GhostButton(
                    onPressed: () => Navigator.of(context).pop(s),
                    child: Row(
                      children: [
                        Expanded(child: Text(s.name, overflow: TextOverflow.ellipsis).small()),
                        if (SnippetTemplate.destructiveReasons(s.command).isNotEmpty)
                          const Pill(label: 'Destructive', color: StatusColors.error),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
