import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/providers.dart';
import '../../../domain/entities/connection_profile.dart' show EnvironmentTag;
import '../../../app/theme/app_theme.dart';
import '../../../core/platform/platform_info.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/shell/app_shortcuts.dart';
import '../../../shared/widgets/common.dart';
import '../../snippets/multi_run/multi_run_dialog.dart';
import '../history/ui/history_indicator.dart';
import '../session_origin.dart';
import '../terminal_clipboard.dart';
import '../terminal_session.dart';
import '../workspace_controller.dart';
import 'terminal_workspace.dart';

/// The compact bar above the terminals. Every action applies to the
/// focused pane; buttons that cannot apply right now are disabled rather
/// than hidden, so the bar does not jump around.
class TerminalToolbar extends ConsumerWidget {
  const TerminalToolbar({super.key});

  /// Runs a serial line action on [s], showing what went wrong, then
  /// redraws so a toggle shows the line's new state.
  static Future<void> _guard(BuildContext context, TerminalSession s, Future<void> Function() action) async {
    try {
      await action();
    } on Object catch (e) {
      if (context.mounted) showError(context, e);
    }
    s.refresh();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(workspaceProvider);
    final session = ref.read(workspaceProvider.notifier).focusedSession;
    if (session == null) return const SizedBox.shrink();
    // Split panes name their environment in their own headers.
    final split = (state.activeTab?.leaves.length ?? 1) > 1;
    return ListenableBuilder(
      listenable: Listenable.merge([session, session.controller]),
      builder: (context, _) => _bar(context, ref, session, nameEnvironment: !split),
    );
  }

  Widget _bar(BuildContext context, WidgetRef ref, TerminalSession s, {required bool nameEnvironment}) {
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
    final serial = s.serialControls;
    final profileId = switch (s.origin) {
      SshOrigin(:final target) => target.profileId,
      _ => null,
    };

    Widget action(IconData icon, String tooltip, VoidCallback? onPressed) =>
        IconAction(icon: icon, tooltip: tooltip, size: 14, onPressed: onPressed);
    Widget divider() => Container(
      width: 1,
      height: 16,
      margin: const EdgeInsets.symmetric(horizontal: Space.sm),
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
          Flexible(
            child: TerminalSessionTitle(
              session: s,
              environment: nameEnvironment ? ref.watch(connectionEnvironmentProvider(profileId)) : EnvironmentTag.none,
            ),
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
          if (serial != null) ...[
            action(LucideIcons.zap, 'Send break', () => unawaited(_guard(context, s, serial.sendBreak))),
            _LineToggle(
              label: 'DTR',
              on: serial.dtr,
              onPressed: () => unawaited(_guard(context, s, () async => serial.setDtr(!serial.dtr))),
            ),
            _LineToggle(
              label: 'RTS',
              on: serial.rts,
              tooltip: serial.rtsControllable ? null : 'RTS follows hardware flow control on this line',
              onPressed: serial.rtsControllable
                  ? () => unawaited(_guard(context, s, () async => serial.setRts(!serial.rts)))
                  : null,
            ),
            divider(),
          ],
          action(
            LucideIcons.plus,
            s.splitBlockedReason ?? tip(AppCommand.duplicateTab.label, keymap.labelFor(AppCommand.duplicateTab)),
            s.canSplit ? () => dispatcher.run(AppCommand.duplicateTab) : null,
          ),
          action(
            LucideIcons.refreshCw,
            tip(s.awaitingConnect ? 'Connect' : 'Reconnect', keymap.labelFor(AppCommand.reconnect)),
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

/// A DTR or RTS button that shows whether the line is raised.
class _LineToggle extends StatelessWidget {
  const _LineToggle({required this.label, required this.on, this.tooltip, this.onPressed});
  final String label;
  final bool on;
  final String? tooltip;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tip = tooltip ?? '${on ? 'Lower' : 'Raise'} $label';
    return Semantics(
      button: true,
      toggled: on,
      label: '$label ${on ? 'raised' : 'lowered'}',
      excludeSemantics: true,
      child: Tooltip(
        tooltip: (_) => TooltipContainer(child: Text(tip)),
        child: GhostButton(
          size: ButtonSize.small,
          density: ButtonDensity.compact,
          onPressed: onPressed,
          child: Text(
            label,
            style: TextStyle(
              fontSize: TypeScale.chip,
              fontWeight: FontWeight.w600,
              color: on ? AppTheme.accentText(context) : theme.colorScheme.mutedForeground,
            ),
          ),
        ),
      ),
    );
  }
}
