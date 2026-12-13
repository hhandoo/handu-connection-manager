import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../app/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../core/security/command_policy.dart';
import '../../domain/entities/entities.dart';
import '../../domain/services/execution_gate.dart';
import '../../domain/services/snippet_template.dart';
import '../../shared/dialogs/app_dialogs.dart';
import '../../shared/widgets/app_select.dart';
import '../../shared/widgets/command_risk.dart';
import '../jobs/job_providers.dart';
import '../jobs/run_command_job.dart';
import '../remote/command_runner.dart';
import '../terminal/terminal_session.dart';
import '../terminal/workspace_controller.dart';

/// Fills placeholders, confirms destructive commands, then types the
/// command into the focused terminal followed by Enter.
Future<void> runSnippetInActiveTerminal(
  BuildContext context,
  WidgetRef ref,
  CommandSnippet snippet, {
  bool execute = true,
}) async {
  final session = ref.read(workspaceProvider.notifier).focusedSession;
  if (session == null || session.status != TerminalStatus.connected) {
    showInfo(context, 'Open a connected terminal first.');
    return;
  }
  final command = await _render(context, snippet);
  if (command == null || !context.mounted) return;
  final reasons = SnippetTemplate.destructiveReasons(command);
  if (execute && (reasons.isNotEmpty || snippet.alwaysConfirm)) {
    final ok = await confirmDialog(
      context,
      title: reasons.isNotEmpty ? 'Run a potentially destructive command?' : 'Run "${snippet.name}"?',
      message:
          '${reasons.isEmpty ? '' : 'Detected: ${reasons.join(', ')}.\n\n'}'
          'Target: ${session.target.address}\n\n$command',
      confirmLabel: 'Run',
      destructive: reasons.isNotEmpty,
    );
    if (!ok) return;
  }
  final multiline = command.contains('\n');
  // Bracketed paste keeps multi-line snippets from executing line by line
  // in shells that support it; a final newline runs the whole block.
  session.sendText(command, paste: multiline);
  if (execute) session.sendText('\r');
  await ref.read(snippetRepositoryProvider).incrementUse(snippet.id);
}

/// The snippet's command with its placeholders filled in by the user, or
/// null when they cancel.
Future<String?> _render(BuildContext context, CommandSnippet snippet) async {
  final placeholders = SnippetTemplate.placeholders(snippet.command);
  if (placeholders.isEmpty) return snippet.command;
  final values = await showAppDialog<Map<String, String>>(
    context,
    (_) => _PlaceholderDialog(snippet: snippet, placeholders: placeholders),
    dismissible: false,
  );
  return values == null ? null : SnippetTemplate.render(snippet.command, values);
}

/// Fills placeholders, lets the user choose one saved server, confirms
/// destructive commands, then starts a background job that runs the command
/// on that server. Returns the job's id, or null when nothing was started.
///
/// Only the one server the user picks is touched; the output is kept in the
/// job's log under Jobs. The server's execution policy decides whether the
/// command may run there at all and whether the user's "Approve and run"
/// is needed; the job checks the policy again before it sends the command.
Future<String?> runSnippetInBackground(BuildContext context, WidgetRef ref, CommandSnippet snippet) async {
  // From the database, not the live list: that list is loaded only once a
  // page showing connections has been opened (a phone started on Snippets).
  final servers = [...await ref.read(connectionRepositoryProvider).getAll()]
    ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  if (!context.mounted) return null;
  if (servers.isEmpty) {
    showInfo(context, 'Save a connection first.');
    return null;
  }
  final command = await _render(context, snippet);
  if (command == null || !context.mounted) return null;
  final choice = await showAppDialog<_BackgroundChoice>(
    context,
    (_) => _BackgroundRunDialog(snippet: snippet, command: command, servers: servers),
  );
  if (choice == null || !context.mounted) return null;
  final server = servers.firstWhere((c) => c.id == choice.serverId);
  final reasons = SnippetTemplate.destructiveReasons(command);
  if (reasons.isNotEmpty || snippet.alwaysConfirm) {
    final ok = await confirmDialog(
      context,
      title: reasons.isNotEmpty ? 'Run a potentially destructive command?' : 'Run "${snippet.name}"?',
      message:
          '${reasons.isEmpty ? '' : 'Detected: ${reasons.join(', ')}.\n\n'}'
          'Server: ${server.name} (${server.username}@${server.host})'
          '${choice.elevation == Elevation.sudo ? ', as root through sudo' : ''}\n\n$command',
      confirmLabel: 'Run',
      destructive: reasons.isNotEmpty,
    );
    if (!ok || !context.mounted) return null;
  }
  final id = await guarded(
    context,
    () => ref
        .read(jobEngineProvider)
        .submit(
          kind: RunCommandJob.id,
          title: '${snippet.name} on ${server.name}',
          mode: JobExecutionMode.sshSession,
          connectionId: server.id,
          params: RunCommandJob.params(
            command: command,
            elevation: choice.elevation,
            timeout: choice.timeout,
            approved: choice.approved,
          ),
          // Room to connect and answer prompts before the command's own limit.
          timeout: choice.timeout + const Duration(minutes: 2),
        ),
    errorTitle: 'Could not start the job',
  );
  if (id == null) return null;
  await ref.read(snippetRepositoryProvider).incrementUse(snippet.id);
  if (context.mounted) showSuccess(context, 'Running "${snippet.name}" on ${server.name}. Its output is under Jobs.');
  return id;
}

class _BackgroundChoice {
  const _BackgroundChoice(this.serverId, this.elevation, this.timeout, {required this.approved});
  final String serverId;
  final Elevation elevation;
  final Duration timeout;

  /// The user approved a command that the server's policy asks about.
  final bool approved;
}

class _BackgroundRunDialog extends StatefulWidget {
  const _BackgroundRunDialog({required this.snippet, required this.command, required this.servers});
  final CommandSnippet snippet;
  final String command;
  final List<ConnectionProfile> servers;

  @override
  State<_BackgroundRunDialog> createState() => _BackgroundRunDialogState();
}

class _BackgroundRunDialogState extends State<_BackgroundRunDialog> {
  static const _limits = [
    Duration(minutes: 1),
    Duration(minutes: 10),
    Duration(minutes: 30),
    Duration(hours: 1),
    Duration(hours: 4),
  ];

  // No server is chosen for the user: the command runs only where they say.
  String? _server;
  bool _sudo = false;
  Duration _limit = const Duration(minutes: 10);
  late final CommandAssessment _assessment = CommandPolicy.assess(widget.command);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final names = {
      for (final c in widget.servers)
        c.id: [
          '${c.name} (${c.username}@${c.host})',
          if (c.executionPolicy != ExecutionPolicy.standard) c.executionPolicy.label.toLowerCase(),
        ].join(' · '),
    };
    final server = widget.servers.where((c) => c.id == _server).firstOrNull;
    final decision = server == null
        ? null
        : ExecutionGate.decide(policy: server.executionPolicy, command: widget.command, server: server.name);
    return AppDialog(
      title: 'Run in the background',
      subtitle: widget.snippet.name,
      icon: LucideIcons.listChecks,
      width: 560,
      actions: [
        OutlineButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        PrimaryButton(
          onPressed: server == null || decision is ExecutionRefused
              ? null
              : () => Navigator.of(context).pop(
                  _BackgroundChoice(
                    server.id,
                    _sudo ? Elevation.sudo : Elevation.none,
                    _limit,
                    approved: decision is ExecutionNeedsApproval,
                  ),
                ),
          child: Text(CommandRiskNote.actionLabel(decision)),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Text('Server').small().medium(),
          const SizedBox(height: Space.xs),
          AppSelect<String>(
            value: _server,
            options: [for (final c in widget.servers) c.id],
            label: (id) => names[id] ?? id,
            placeholder: 'Choose a server…',
            onChanged: (v) => setState(() => _server = v),
          ),
          const SizedBox(height: Space.md),
          const Text('Time limit').small().medium(),
          const SizedBox(height: Space.xs),
          AppSelect<Duration>(
            value: _limit,
            options: _limits,
            label: (d) => d.inHours >= 1 ? '${d.inHours} hour${d.inHours == 1 ? '' : 's'}' : '${d.inMinutes} min',
            onChanged: (v) => setState(() => _limit = v ?? _limit),
          ),
          const SizedBox(height: Space.md),
          Checkbox(
            state: _sudo ? CheckboxState.checked : CheckboxState.unchecked,
            onChanged: (v) => setState(() => _sudo = v == CheckboxState.checked),
            trailing: Flexible(child: const Text('Run as root with sudo').small()),
          ),
          const SizedBox(height: Space.xs),
          const Text(
            'The command runs without a terminal. It is stopped when the time limit passes, '
            'when you cancel the job, or when the app closes. Output is kept in the job log on this computer.',
          ).xSmall().muted(),
          const SizedBox(height: Space.md),
          Container(
            padding: const EdgeInsets.all(Space.sm),
            decoration: BoxDecoration(
              color: theme.colorScheme.muted,
              borderRadius: BorderRadius.circular(theme.radiusMd),
            ),
            child: Text(
              widget.command,
              maxLines: 12,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontFamily: monoFont, package: monoPackage, fontSize: 12),
            ),
          ),
          const SizedBox(height: Space.sm),
          CommandRiskNote(assessment: _assessment, decision: decision, server: server?.name),
        ],
      ),
    );
  }
}

class _PlaceholderDialog extends StatefulWidget {
  const _PlaceholderDialog({required this.snippet, required this.placeholders});
  final CommandSnippet snippet;
  final List<SnippetPlaceholder> placeholders;
  @override
  State<_PlaceholderDialog> createState() => _PlaceholderDialogState();
}

class _PlaceholderDialogState extends State<_PlaceholderDialog> {
  late final _controllers = {for (final p in widget.placeholders) p.name: TextEditingController(text: p.defaultValue)};

  @override
  void dispose() {
    for (final c in _controllers.values) {
      c.dispose();
    }
    super.dispose();
  }

  Map<String, String> get _values => {for (final e in _controllers.entries) e.key: e.value.text};

  void _submit() => Navigator.of(context).pop(_values);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppDialog(
      title: widget.snippet.name,
      subtitle: 'Fill in the placeholders',
      icon: LucideIcons.code,
      width: 520,
      actions: [
        OutlineButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        PrimaryButton(onPressed: _submit, child: const Text('Continue')),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final (i, p) in widget.placeholders.indexed) ...[
            Text(p.name).small().medium(),
            const SizedBox(height: Space.xs),
            TextField(
              controller: _controllers[p.name],
              autocorrect: false,
              enableSuggestions: false,
              autofocus: i == 0,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => i == widget.placeholders.length - 1 ? _submit() : null,
            ),
            const SizedBox(height: Space.md),
          ],
          Container(
            padding: const EdgeInsets.all(Space.sm),
            decoration: BoxDecoration(
              color: theme.colorScheme.muted,
              borderRadius: BorderRadius.circular(theme.radiusMd),
            ),
            child: Text(
              SnippetTemplate.render(widget.snippet.command, _values),
              style: const TextStyle(fontFamily: monoFont, package: monoPackage, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }
}
