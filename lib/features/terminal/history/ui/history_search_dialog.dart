import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../../app/theme/app_theme.dart';
import '../../../../core/utilities/format.dart';
import '../../../../shared/dialogs/app_dialogs.dart';
import '../../../snippets/snippet_runner.dart' show withoutControlCharacters;
import '../../terminal_session.dart';
import '../command_history_repository.dart';
import '../history_providers.dart';
import 'history_indicator.dart' show toggleServerHistory;

/// Searches the commands remembered on the session's server and puts the
/// chosen one on the command line, without running it.
Future<void> showHistorySearch(BuildContext context, WidgetRef ref, TerminalSession session) async {
  final id = historyConnectionId(session);
  if (id == null) {
    showInfo(context, 'Commands are remembered only for saved connections.');
    return;
  }
  final repo = ref.read(commandHistoryProvider);
  final List<HistoryEntry> entries;
  try {
    entries = await repo.load(id);
  } on Object catch (e) {
    if (context.mounted) showError(context, e, title: 'Could not read command history');
    return;
  }
  if (!context.mounted) return;
  final chosen = await showAppDialog<String>(context, (_) => HistorySearchDialog(session: session, entries: entries));
  if (chosen == null) return;
  insertCommand(session, chosen);
}

/// Types [command] at the prompt without Enter. Control characters are
/// dropped and a command with a line break is not inserted at all.
bool insertCommand(TerminalSession session, String command) {
  final text = withoutControlCharacters(command);
  if (text.isEmpty || text.contains('\n') || session.status != TerminalStatus.connected) return false;
  session.sendText(text);
  return true;
}

class HistorySearchDialog extends ConsumerStatefulWidget {
  const HistorySearchDialog({super.key, required this.session, required this.entries});
  final TerminalSession session;
  final List<HistoryEntry> entries;

  @override
  ConsumerState<HistorySearchDialog> createState() => _HistorySearchDialogState();
}

class _HistorySearchDialogState extends ConsumerState<HistorySearchDialog> {
  final _query = TextEditingController();
  late List<HistoryEntry> _all = widget.entries;
  int _index = 0;

  String? get _id => historyConnectionId(widget.session);

  List<HistoryEntry> get _results {
    final q = _query.text.trim().toLowerCase();
    if (q.isEmpty) return _all;
    return _all.where((e) => e.command.toLowerCase().contains(q)).toList();
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  void _submit() {
    final r = _results;
    if (r.isEmpty) return;
    Navigator.of(context).pop(r[_index.clamp(0, r.length - 1)].command);
  }

  Future<void> _clear() async {
    final id = _id;
    if (id == null) return;
    final ok = await confirmDialog(
      context,
      title: "Clear this server's command history?",
      message:
          'Every command remembered for ${widget.session.origin.label} is deleted from the database. '
          'Other servers keep theirs. This cannot be undone.',
      confirmLabel: 'Clear history',
      destructive: true,
    );
    if (!ok || !mounted) return;
    await guarded(context, () => ref.read(commandHistoryProvider).clearConnection(id));
    if (mounted) setState(() => _all = const []);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final id = _id;
    final state = ref.watch(historyStateProvider(id));
    final results = _results;
    final live = widget.session.status == TerminalStatus.connected;
    final label = widget.session.origin.label;
    return AppDialog(
      title: 'Command history',
      subtitle: switch (state) {
        HistoryState.recording => 'Remembering new commands on $label',
        HistoryState.paused => 'Paused on $label: command history is off in Settings',
        HistoryState.off => 'Not remembering new commands on $label',
        HistoryState.unavailable => '$label is not a saved connection',
      },
      icon: LucideIcons.history,
      width: 640,
      actions: [
        if (id != null)
          GhostButton(
            onPressed: () => unawaited(toggleServerHistory(context, ref, id, widget.session.origin.label)),
            child: Text(state == HistoryState.off ? 'Remember commands on this server' : 'Stop remembering here'),
          ),
        if (_all.isNotEmpty) DestructiveButton(onPressed: _clear, child: const Text('Clear history')),
        const Spacer(),
        OutlineButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        PrimaryButton(onPressed: results.isEmpty || !live ? null : _submit, child: const Text('Insert')),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Focus(
            onKeyEvent: (_, e) {
              if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
              final n = results.length;
              if (e.logicalKey == LogicalKeyboardKey.arrowDown && n > 0) {
                setState(() => _index = (_index + 1).clamp(0, n - 1));
                return KeyEventResult.handled;
              }
              if (e.logicalKey == LogicalKeyboardKey.arrowUp && n > 0) {
                setState(() => _index = (_index - 1).clamp(0, n - 1));
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: TextField(
              controller: _query,
              autofocus: true,
              placeholder: const Text('Search commands'),
              features: const [InputFeature.leading(Icon(LucideIcons.search, size: 14))],
              onChanged: (_) => setState(() => _index = 0),
              onSubmitted: (_) => live ? _submit() : null,
            ),
          ),
          const SizedBox(height: Space.sm),
          if (_all.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.lg),
              child: Text(
                state == HistoryState.recording
                    ? 'Nothing remembered yet. Commands you run at the prompt appear here.'
                    : 'Nothing remembered for this server. Command history is opt-in: turn it on for this '
                          'server to remember the commands you run here, encrypted on this device.',
              ).small().muted(),
            )
          else if (results.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.lg),
              child: const Text('No remembered command matches. Try a shorter search.').small().muted(),
            )
          else
            for (final (i, e) in results.take(200).indexed)
              GestureDetector(
                onTap: () => setState(() => _index = i),
                onDoubleTap: live ? () => Navigator.of(context).pop(e.command) : null,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 5),
                  decoration: BoxDecoration(
                    color: i == _index ? theme.colorScheme.primary.withValues(alpha: 0.15) : null,
                    borderRadius: BorderRadius.circular(theme.radiusSm),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          e.command,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontFamily: monoFont, fontSize: 12),
                        ),
                      ),
                      const SizedBox(width: Space.md),
                      Semantics(
                        label: e.useCount == 1 ? 'used once' : 'used ${e.useCount} times',
                        excludeSemantics: true,
                        child: Text('${e.useCount}×').xSmall().muted(),
                      ),
                      const SizedBox(width: Space.md),
                      SizedBox(
                        width: 88,
                        child: Text(formatRelative(e.lastUsedAt), textAlign: TextAlign.end).xSmall().muted(),
                      ),
                    ],
                  ),
                ),
              ),
          if (!live)
            Padding(
              padding: const EdgeInsets.only(top: Space.sm),
              child: const Text('Reconnect to insert a command.').xSmall().muted(),
            ),
        ],
      ),
    );
  }
}
