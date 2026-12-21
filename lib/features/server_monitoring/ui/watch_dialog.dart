import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../domain/entities/entities.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/widgets/app_select.dart';

/// Adds a saved server to the overview. Returns its id, or null.
Future<String?> showWatchServerDialog(BuildContext context, WidgetRef ref) async {
  final settings = ref.read(settingsProvider);
  final watched = settings.monitoredServers.toSet();
  // As used: a server whose group turns app commands off shows so.
  final all = resolveConnections(
    await ref.read(connectionRepositoryProvider).getAll(),
    groups: await ref.read(groupRepositoryProvider).getAll(),
    defaults: await ref.read(groupSettingsRepositoryProvider).getAll(),
    settings: settings,
  );
  if (!context.mounted) return null;
  final choices = [
    for (final p in all)
      if (!watched.contains(p.id)) p,
  ]..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
  final id = await showAppDialog<String>(
    context,
    (ctx) => _WatchDialog(choices: choices, intervalSeconds: settings.monitorIntervalSeconds),
  );
  if (id == null) return null;
  await ref.read(settingsProvider.notifier).update((s) {
    final list = [...s.monitoredServers.where((x) => x != id), id];
    return s.copyWith(monitoredServers: list.take(AppSettings.maxMonitoredServers).toList());
  });
  return id;
}

class _WatchDialog extends StatefulWidget {
  const _WatchDialog({required this.choices, required this.intervalSeconds});
  final List<ConnectionProfile> choices;
  final int intervalSeconds;

  @override
  State<_WatchDialog> createState() => _WatchDialogState();
}

class _WatchDialogState extends State<_WatchDialog> {
  String? _id;

  @override
  Widget build(BuildContext context) {
    final names = {for (final p in widget.choices) p.id: p.name};
    final chosen = widget.choices.where((p) => p.id == _id).firstOrNull;
    return AppDialog(
      title: 'Watch a server',
      icon: LucideIcons.activity,
      actions: [
        OutlineButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        PrimaryButton(
          onPressed: _id == null || chosen?.executionPolicy == ExecutionPolicy.off
              ? null
              : () => Navigator.of(context).pop(_id),
          child: const Text('Watch'),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          if (widget.choices.isEmpty)
            const Text('Every saved server is already watched.').small()
          else
            AppSelect<String>(
              value: _id,
              options: [for (final p in widget.choices) p.id],
              label: (id) => names[id] ?? id,
              placeholder: 'Choose a server…',
              onChanged: (v) => setState(() => _id = v),
            ),
          if (chosen?.executionPolicy == ExecutionPolicy.off) ...[
            const SizedBox(height: Space.sm),
            const Text(
              'Commands from the app are off for this server. Edit the connection to allow read-only commands '
              'before watching it.',
            ).xSmall().muted(),
          ],
          const SizedBox(height: Space.md),
          Text(
            'While the monitor is open, the app connects to watched servers over SSH and runs read-only commands '
            'every ${widget.intervalSeconds} seconds: it reads /proc, /sys and df, and never changes anything. '
            'Nothing runs while the monitor is closed or the app is hidden.',
          ).xSmall().muted(),
        ],
      ),
    );
  }
}
