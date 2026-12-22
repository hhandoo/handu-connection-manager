import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../domain/entities/entities.dart';
import '../../../shared/layout.dart';
import '../../../shared/widgets/app_select.dart';
import '../../../shared/widgets/common.dart';
import 'compare_view.dart';
import 'server_card.dart';
import 'server_detail.dart';
import 'watch_dialog.dart';

/// Live figures from the servers the user watches.
///
/// Servers are polled only while this page shows them: the overview polls
/// the watched servers, a server's page polls that server, and comparing
/// reads saved figures without connecting. Leaving the page stops it all.
class MonitorPage extends ConsumerWidget {
  const MonitorPage({super.key, this.server, this.compare});

  /// A server to show in full.
  final String? server;

  /// Servers to compare, from the address.
  final List<String>? compare;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final id = server;
    if (id != null) {
      return ServerDetail(key: ValueKey(id), connectionId: id, onBack: () => context.go('/monitor'));
    }
    final settings = ref.watch(settingsProvider);
    final compare = this.compare;
    if (compare != null) {
      return CompareView(
        initial: compare.isEmpty ? settings.monitoredServers.take(CompareView.maxServers).toList() : compare,
        onBack: () => context.go('/monitor'),
      );
    }

    final profiles = ref.watch(connectionsProvider).value;
    final byId = {for (final p in profiles ?? const <ConnectionProfile>[]) p.id: p};
    final watched = settings.monitoredServers;
    final phone = Layout.isPhone(context);
    final full = watched.length >= AppSettings.maxMonitoredServers;

    final header = PageHeader(
      title: 'Server monitor',
      subtitle: 'Live figures from the servers you watch, read over SSH while this page is open.',
      icon: LucideIcons.activity,
      actions: [
        SizedBox(
          width: 140,
          child: AppSelect<int>(
            value: settings.monitorIntervalSeconds,
            options: AppSettings.monitorIntervals,
            label: (s) => 'Every $s s',
            onChanged: (v) {
              if (v == null) return;
              ref.read(settingsProvider.notifier).update((s) => s.copyWith(monitorIntervalSeconds: v));
            },
          ),
        ),
        OutlineButton(
          size: ButtonSize.small,
          leading: const Icon(LucideIcons.chartLine, size: 14),
          onPressed: () => context.go('/monitor?compare='),
          child: const Text('Compare servers'),
        ),
        PrimaryButton(
          size: ButtonSize.small,
          leading: const Icon(LucideIcons.plus, size: 14),
          onPressed: full ? null : () => showWatchServerDialog(context, ref),
          child: const Text('Watch a server'),
        ),
      ],
    );

    final Widget body;
    if (watched.isEmpty) {
      body = EmptyState(
        icon: LucideIcons.activity,
        title: 'No servers watched',
        message:
            'Watch a saved Linux server to see its CPU, memory, disks and network here. Servers are read '
            'only while this page is open, with read-only commands.',
        action: PrimaryButton(
          leading: const Icon(LucideIcons.plus, size: 14),
          onPressed: () => showWatchServerDialog(context, ref),
          child: const Text('Watch a server'),
        ),
      );
    } else {
      final pad = phone ? Space.lg : Space.xl;
      body = LayoutBuilder(
        builder: (context, c) {
          final width = phone ? c.maxWidth - pad * 2 : 360.0;
          return SingleChildScrollView(
            padding: EdgeInsets.all(pad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: Space.lg,
                  runSpacing: Space.lg,
                  children: [
                    for (final id in watched)
                      ServerCard(
                        key: ValueKey(id),
                        connectionId: id,
                        profile: profiles == null ? null : byId[id],
                        width: width,
                        onOpen: () => context.go('/monitor?server=$id'),
                        onRemove: () => ref
                            .read(settingsProvider.notifier)
                            .update((s) => s.copyWith(monitoredServers: [...s.monitoredServers.where((x) => x != id)])),
                      ),
                  ],
                ),
                if (full) ...[
                  const SizedBox(height: Space.lg),
                  const Text(
                    'You are watching the most servers the monitor polls at once '
                    '(${AppSettings.maxMonitoredServers}). Stop watching one to add another.',
                  ).xSmall().muted(),
                ],
              ],
            ),
          );
        },
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Expanded(child: profiles == null && watched.isNotEmpty ? const LoadingState() : body),
      ],
    );
  }
}
