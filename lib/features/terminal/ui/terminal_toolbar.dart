import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/platform/platform_info.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/shell/app_shell.dart' show sessionColor;
import '../../../shared/shell/app_shortcuts.dart';
import '../../../shared/widgets/common.dart';
import '../../snippets/multi_run/multi_run_dialog.dart';
import '../history/ui/history_indicator.dart';
import '../terminal_clipboard.dart';
import '../terminal_session.dart';
import '../workspace_controller.dart';
import 'terminal_workspace.dart';

/// The compact bar above the terminals. Every action applies to the
/// focused pane; buttons that cannot apply right now are disabled rather
/// than hidden, so the bar does not jump around.
class TerminalToolbar extends ConsumerWidget {
  const TerminalToolbar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(workspaceProvider);
    final session = ref.read(workspaceProvider.notifier).focusedSession;
    if (session == null) return const SizedBox.shrink();
    return ListenableBuilder(
      listenable: Listenable.merge([session, session.controller]),
      builder: (context, _) => _bar(context, ref, session),
    );
  }

  Widget _bar(BuildContext context, WidgetRef ref, TerminalSession s) {
    final theme = Theme.of(context);
    final keymap = ref.read(keymapProvider);
    final dispatcher = ref.read(commandDispatcherProvider);
    final settings = ref.watch(settingsProvider);
    final apple = PlatformInfo.isMacOS;
    String clip(TerminalClipboardAction a) =>
        TerminalClipboardKeys.label(a, apple: apple, ctrlVPastes: settings.ctrlVPastes);
    String tip(String label, String keys) => keys.isEmpty ? label : '$label ($keys)';
    final live = s.status == TerminalStatus.connected;
    final hasSelection = s.controller.selection != null;

    Widget action(IconData icon, String tooltip, VoidCallback? onPressed) =>
        IconAction(icon: icon, tooltip: tooltip, size: 14, onPressed: onPressed);
    Widget divider() => Container(
      width: 1,
      height: 16,
      margin: const EdgeInsets.symmetric(horizontal: Space.xs),
      color: theme.colorScheme.border,
    );

    return Container(
      height: 32,
      padding: const EdgeInsets.symmetric(horizontal: Space.sm),
      decoration: BoxDecoration(
        color: theme.colorScheme.card,
        border: Border(bottom: BorderSide(color: theme.colorScheme.border)),
      ),
      child: Row(
        children: [
          StatusDot(color: sessionColor(s.status), size: 7),
          const SizedBox(width: Space.sm),
          Flexible(
            child: Text(
              '${s.displayTitle}  ·  ${switch (s.status) {
                TerminalStatus.connected => 'Connected',
                TerminalStatus.connecting => 'Connecting',
                TerminalStatus.exited => s.statusMessage ?? 'Ended',
                TerminalStatus.disconnected => s.isReconnecting ? 'Reconnecting' : 'Disconnected',
                TerminalStatus.failed => 'Failed',
              }}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ).xSmall().muted(),
          ),
          const Spacer(),
          HistoryIndicator(session: s),
          divider(),
          action(
            LucideIcons.copy,
            tip('Copy', clip(TerminalClipboardAction.copy)),
            hasSelection
                ? () async {
                    if (await copyTerminalSelection(s) && context.mounted) showSuccess(context, 'Copied');
                  }
                : null,
          ),
          action(
            LucideIcons.clipboardPaste,
            tip('Paste', clip(TerminalClipboardAction.paste)),
            live ? () => unawaited(pasteIntoTerminal(context, ref, s)) : null,
          ),
          action(
            LucideIcons.textSelect,
            tip('Select all', clip(TerminalClipboardAction.selectAll)),
            () => selectAllInTerminal(s),
          ),
          divider(),
          action(LucideIcons.search, tip('Find', keymap.labelFor(AppCommand.find)), () {
            dispatcher.run(AppCommand.find);
          }),
          action(LucideIcons.eraser, tip('Clear', keymap.labelFor(AppCommand.clearTerminal)), s.clear),
          action(LucideIcons.arrowDownToLine, 'Scroll to bottom', () => scrollTerminalToBottom(s)),
          divider(),
          action(
            LucideIcons.plus,
            tip('New tab on this connection', keymap.labelFor(AppCommand.duplicateTab)),
            s.canSplit ? () => dispatcher.run(AppCommand.duplicateTab) : null,
          ),
          action(
            LucideIcons.refreshCw,
            tip('Reconnect', keymap.labelFor(AppCommand.reconnect)),
            s.status == TerminalStatus.connecting ? null : () => unawaited(s.reconnect()),
          ),
          action(
            LucideIcons.unplug,
            'Disconnect',
            live || s.status == TerminalStatus.connecting || s.isReconnecting ? () => unawaited(s.disconnect()) : null,
          ),
          divider(),
          if (!PlatformInfo.isAndroid)
            action(
              LucideIcons.maximize,
              tip('Full screen', keymap.labelFor(AppCommand.toggleFullscreen)),
              () => dispatcher.run(AppCommand.toggleFullscreen),
            ),
          action(
            LucideIcons.serverCog,
            'Run a snippet on several servers',
            () => unawaited(pickSnippetAndRunOnServers(context, ref)),
          ),
          action(LucideIcons.settings2, 'Terminal settings', () => context.go('/settings?section=terminal')),
        ],
      ),
    );
  }
}
