import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../app/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../domain/entities/entities.dart';
import '../../domain/services/snippet_template.dart';
import '../../shared/dialogs/app_dialogs.dart';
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
