import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../../app/providers.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/platform/platform_info.dart';
import '../../../../shared/dialogs/app_dialogs.dart';
import '../../terminal_session.dart';
import '../history_providers.dart';
import 'history_search_dialog.dart';

/// Turns "Remember commands on this server" on after saying what that
/// means; turns it off at once. Returns whether it changed.
Future<bool> toggleServerHistory(BuildContext context, WidgetRef ref, String connectionId, String label) async {
  final on = ref.read(settingsProvider).commandHistoryServers.contains(connectionId);
  if (on) {
    await setServerHistory(ref, connectionId, on: false);
    if (context.mounted) {
      showInfo(context, 'No longer remembering commands on $label. What was remembered stays until you clear it.');
    }
    return true;
  }
  if (!ref.read(secretStoreStatusProvider).isAvailable) {
    showInfo(
      context,
      'Command history needs ${PlatformInfo.credentialStoreName} to keep its key, and it is not available.',
    );
    return false;
  }
  final ok = await confirmDialog(
    context,
    title: 'Remember commands on $label?',
    message:
        'Commands you run at the shell prompt on this server are kept on this device, encrypted with a key held '
        'in ${PlatformInfo.credentialStoreName}, for command history and suggestions. '
        'Lines typed at password prompts, lines that start with a space and lines that look like they hold a '
        'password or token are never kept. Nothing is sent anywhere, and history is never put in backups or '
        'exports.\n\nYou can clear it at any time, here or in Settings → Terminal.',
    confirmLabel: 'Remember commands',
  );
  if (!ok) return false;
  await setServerHistory(ref, connectionId, on: true);
  return true;
}

/// The toolbar's history state for the focused session: Recording, Paused
/// or off, with its menu (search, turn on or off, clear).
class HistoryIndicator extends ConsumerWidget {
  const HistoryIndicator({super.key, required this.session});
  final TerminalSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = historyConnectionId(session);
    final state = ref.watch(historyStateProvider(id));
    if (state == HistoryState.unavailable) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final (label, color, tip) = switch (state) {
      HistoryState.recording => (
        'Recording',
        StatusColors.error,
        'Commands typed on this server are remembered, encrypted',
      ),
      HistoryState.paused => (
        'Paused',
        StatusColors.warning,
        'Turned on for this server, but command history is off in Settings or its key cannot be stored',
      ),
      _ => ('History off', theme.colorScheme.mutedForeground, 'Commands typed on this server are not remembered'),
    };
    void showMenu() => showDropdown<void>(
      context: context,
      builder: (_) => DropdownMenu(
        children: [
          MenuButton(
            leading: const Icon(LucideIcons.search, size: 14),
            onPressed: (_) => unawaited(showHistorySearch(context, ref, session)),
            child: const Text('Search command history…'),
          ),
          MenuButton(
            leading: Icon(state == HistoryState.off ? LucideIcons.circleDot : LucideIcons.circleOff, size: 14),
            onPressed: (_) => unawaited(toggleServerHistory(context, ref, id!, session.origin.label)),
            child: Text(state == HistoryState.off ? 'Remember commands on this server' : 'Stop remembering here'),
          ),
          MenuButton(
            leading: const Icon(LucideIcons.settings2, size: 14),
            onPressed: (_) => context.go('/settings?section=terminal'),
            child: const Text('History settings'),
          ),
        ],
      ),
    );
    // A quiet labelled button: the word says the state, the colour only
    // repeats it. Recording and paused are tinted; off stays muted.
    final textColor = state == HistoryState.off ? color : StatusColors.text(color, theme.brightness);
    return Tooltip(
      tooltip: (_) => TooltipContainer(child: Text(tip)),
      child: Semantics(
        button: true,
        label: 'Command history: $label',
        onTap: showMenu,
        excludeSemantics: true,
        child: GhostButton(
          size: ButtonSize.small,
          density: ButtonDensity.compact,
          onPressed: showMenu,
          leading: Icon(LucideIcons.history, size: 13, color: color),
          child: Text(
            label,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w400, color: textColor),
          ),
        ),
      ),
    );
  }
}
