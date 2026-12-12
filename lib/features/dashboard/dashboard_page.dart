import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../app/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../core/platform/platform_info.dart';
import '../../core/utilities/format.dart';
import '../../domain/entities/entities.dart';
import '../../shared/shell/app_shortcuts.dart';
import '../../shared/layout.dart';
import '../../shared/widgets/common.dart';
import '../../shared/widgets/responsive.dart';
import '../connections/ui/connection_actions.dart';
import '../connections/ui/connection_editor.dart';
import '../connections/ui/import_dialogs.dart';
import '../connections/ui/quick_connect.dart';

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connections = ref.watch(connectionsProvider).value ?? const <ConnectionProfile>[];
    final groups = ref.watch(groupsProvider).value ?? const <ConnectionGroup>[];
    final history = ref.watch(recentHistoryProvider).value ?? const <SessionHistoryEntry>[];
    final active = ref.watch(activeConnectionsProvider).value ?? const [];
    final keys = ref.watch(sshKeysProvider).value ?? const [];
    final hosts = ref.watch(knownHostsProvider).value ?? const [];
    final keymap = ref.watch(keymapProvider);
    final tree = GroupTree(groups);

    final recent = connections.where((c) => c.lastConnectedAt != null).toList()
      ..sort((a, b) => b.lastConnectedAt!.compareTo(a.lastConnectedAt!));
    final favorites = connections.where((c) => c.favorite).toList()
      ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));
    final failures24h = history
        .where((h) => h.outcome == SessionOutcome.failed && DateTime.now().difference(h.startedAt).inHours < 24)
        .length;

    final phone = Layout.isPhone(context);

    if (connections.isEmpty) return _Onboarding(paletteHint: keymap.labelFor(AppCommand.commandPalette));

    return ListView(
      padding: EdgeInsets.all(phone ? Space.lg : Space.xl),
      children: [
        ActionRow(
          actions: [
            OutlineButton(
              size: ButtonSize.small,
              leading: const Icon(LucideIcons.download, size: 14),
              onPressed: () => showSshConfigImport(context, ref),
              child: Text(PlatformInfo.isAndroid ? 'Import SSH config' : 'Import ~/.ssh/config'),
            ),
            const SizedBox(width: Space.sm),
            PrimaryButton(
              size: ButtonSize.small,
              leading: const Icon(LucideIcons.plus, size: 14),
              onPressed: () => showConnectionEditor(context, ref),
              child: const Text('New connection'),
            ),
          ],
          child: const Text('Dashboard').large().semiBold(),
        ),
        const SizedBox(height: Space.lg),
        Wrap(
          spacing: Space.md,
          runSpacing: Space.md,
          children: [
            _Stat(
              icon: LucideIcons.server,
              label: 'Connections',
              value: '${connections.length}',
              onTap: () => context.go('/connections'),
            ),
            _Stat(
              icon: LucideIcons.activity,
              label: 'Active sessions',
              value: '${active.length}',
              accent: active.isEmpty ? null : StatusColors.online,
              onTap: () => context.go('/terminal'),
            ),
            _Stat(
              icon: LucideIcons.star,
              label: 'Favorites',
              value: '${favorites.length}',
              onTap: () => context.go('/connections/favorites'),
            ),
            _Stat(icon: LucideIcons.key, label: 'SSH keys', value: '${keys.length}', onTap: () => context.go('/keys')),
            _Stat(
              icon: LucideIcons.fingerprint,
              label: 'Known hosts',
              value: '${hosts.length}',
              onTap: () => context.go('/known-hosts'),
            ),
            _Stat(
              icon: LucideIcons.circleAlert,
              label: 'Failures (24 h)',
              value: '$failures24h',
              accent: failures24h == 0 ? null : StatusColors.error,
            ),
          ],
        ),
        const SizedBox(height: Space.lg),
        SectionCard(
          title: 'Quick connect',
          trailing: KeyHint(keymap.labelFor(AppCommand.quickConnect)),
          child: const QuickConnectForm(compact: true),
        ),
        const SizedBox(height: Space.lg),
        LayoutBuilder(
          builder: (context, c) {
            final wide = c.maxWidth > 900;
            final left = Column(
              children: [
                SectionCard(
                  title: 'Recent',
                  trailing: GhostButton(
                    size: ButtonSize.small,
                    onPressed: () => context.go('/connections/recent'),
                    child: const Text('View all'),
                  ),
                  padding: const EdgeInsets.all(Space.xs),
                  child: recent.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(Space.lg),
                          child: Text('Connections you open appear here.'),
                        )
                      : Column(
                          children: [
                            for (final p in recent.take(6)) ConnectionRow(profile: p, showGroup: tree.path(p.groupId)),
                          ],
                        ),
                ),
                const SizedBox(height: Space.lg),
                SectionCard(
                  title: 'Favorites',
                  padding: const EdgeInsets.all(Space.xs),
                  child: favorites.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(Space.lg),
                          child: Text('Star a connection to pin it here.'),
                        )
                      : Column(
                          children: [
                            for (final p in favorites.take(8))
                              ConnectionRow(profile: p, showGroup: tree.path(p.groupId)),
                          ],
                        ),
                ),
              ],
            );
            final right = Column(
              children: [
                SectionCard(
                  title: 'Groups',
                  padding: const EdgeInsets.all(Space.xs),
                  child: groups.isEmpty
                      ? const Padding(
                          padding: EdgeInsets.all(Space.lg),
                          child: Text('Organise connections into nested groups.'),
                        )
                      : Column(
                          children: [
                            for (final g in groups.where((g) => g.parentId == null))
                              _GroupLine(
                                group: g,
                                count: connections
                                    .where(
                                      (c) =>
                                          c.groupId == g.id ||
                                          (c.groupId != null && tree.ancestors(c.groupId!).any((a) => a.id == g.id)),
                                    )
                                    .length,
                              ),
                          ],
                        ),
                ),
                const SizedBox(height: Space.lg),
                SectionCard(
                  title: 'Activity',
                  child: history.isEmpty
                      ? const Text('No sessions yet.').small().muted()
                      : Column(children: [for (final h in history.take(8)) _HistoryLine(entry: h)]),
                ),
              ],
            );
            if (!wide) {
              return Column(
                children: [
                  left,
                  const SizedBox(height: Space.lg),
                  right,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: left),
                const SizedBox(width: Space.lg),
                Expanded(flex: 2, child: right),
              ],
            );
          },
        ),
      ],
    );
  }
}

class _Stat extends StatelessWidget {
  const _Stat({required this.icon, required this.label, required this.value, this.accent, this.onTap});
  final IconData icon;
  final String label;
  final String value;
  final Color? accent;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: MouseRegion(
        cursor: onTap == null ? MouseCursor.defer : SystemMouseCursors.click,
        child: Container(
          // Two per row on a phone.
          width: Layout.isPhone(context) ? (MediaQuery.sizeOf(context).width - Space.lg * 2 - Space.md) / 2 - 0.5 : 168,
          padding: const EdgeInsets.all(Space.md),
          decoration: BoxDecoration(
            color: theme.colorScheme.card,
            border: Border.all(color: theme.colorScheme.border),
            borderRadius: BorderRadius.circular(theme.radiusLg),
          ),
          child: Row(
            children: [
              Icon(icon, size: 16, color: accent ?? theme.colorScheme.mutedForeground),
              const SizedBox(width: Space.md),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    value,
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: accent ?? theme.colorScheme.foreground,
                    ),
                  ),
                  Text(label).xSmall().muted(),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GroupLine extends StatelessWidget {
  const _GroupLine({required this.group, required this.count});
  final ConnectionGroup group;
  final int count;

  @override
  Widget build(BuildContext context) => GestureDetector(
    onTap: () => context.go('/connections/groups?group=${group.id}'),
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
        child: Row(
          children: [
            Icon(LucideIcons.folder, size: 14, color: group.color == null ? null : Color(group.color!)),
            const SizedBox(width: Space.sm),
            Expanded(child: Text(group.name).small()),
            Text('$count').xSmall().muted(),
          ],
        ),
      ),
    ),
  );
}

class _HistoryLine extends StatelessWidget {
  const _HistoryLine({required this.entry});
  final SessionHistoryEntry entry;

  @override
  Widget build(BuildContext context) {
    final color = switch (entry.outcome) {
      SessionOutcome.connected => StatusColors.online,
      SessionOutcome.failed => StatusColors.error,
      _ => StatusColors.offline,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: StatusDot(color: color, size: 6),
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('${entry.username}@${entry.host}', overflow: TextOverflow.ellipsis).xSmall().medium(),
                if (entry.errorMessage != null)
                  Text(entry.errorMessage!, maxLines: 2, overflow: TextOverflow.ellipsis).xSmall().muted(),
                if (entry.endedAt != null && entry.outcome != SessionOutcome.failed)
                  Text('Session ${formatDuration(entry.endedAt!.difference(entry.startedAt))}').xSmall().muted(),
              ],
            ),
          ),
          Text(formatRelative(entry.startedAt)).xSmall().muted(),
        ],
      ),
    );
  }
}

class _Onboarding extends ConsumerWidget {
  const _Onboarding({required this.paletteHint});
  final String paletteHint;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Space.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text('Welcome to Handu Connection Manager').large().semiBold(),
              const SizedBox(height: Space.xs),
              const Text('Connect to a server, or bring in the hosts you already use.').small().muted(),
              const SizedBox(height: Space.xl),
              const SectionCard(title: 'Quick connect', child: QuickConnectForm(compact: true)),
              const SizedBox(height: Space.lg),
              FieldRow(
                children: [
                  _ActionCard(
                    icon: LucideIcons.plus,
                    title: 'New connection',
                    body: 'Save a server with its authentication, jump host and terminal settings.',
                    onTap: () => showConnectionEditor(context, ref),
                  ),
                  _ActionCard(
                    icon: LucideIcons.fileCode,
                    title: PlatformInfo.isAndroid ? 'Import SSH config' : 'Import ~/.ssh/config',
                    body: 'Create connections from your OpenSSH config, with a preview of anything unsupported.',
                    onTap: () => showSshConfigImport(context, ref),
                  ),
                  _ActionCard(
                    icon: LucideIcons.key,
                    title: 'Add an SSH key',
                    body: 'Import an existing private key or generate a new Ed25519 key.',
                    onTap: () => context.go('/keys'),
                  ),
                ],
              ),
              const SizedBox(height: Space.xl),
              if (!Layout.isTouch(context))
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Text('Press ').xSmall().muted(),
                    KeyHint(paletteHint),
                    const Text(' anywhere to search and run commands.').xSmall().muted(),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  const _ActionCard({required this.icon, required this.title, required this.body, required this.onTap});
  final IconData icon;
  final String title;
  final String body;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return GestureDetector(
      onTap: onTap,
      child: MouseRegion(
        cursor: SystemMouseCursors.click,
        child: Container(
          height: Layout.isPhone(context) ? null : 160,
          margin: Layout.isPhone(context) ? const EdgeInsets.only(bottom: Space.md) : null,
          padding: const EdgeInsets.all(Space.lg),
          decoration: BoxDecoration(
            color: theme.colorScheme.card,
            border: Border.all(color: theme.colorScheme.border),
            borderRadius: BorderRadius.circular(theme.radiusLg),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon, size: 18, color: theme.colorScheme.primary),
              const SizedBox(height: Space.md),
              Text(title).small().semiBold(),
              const SizedBox(height: Space.xs),
              Text(body).xSmall().muted(),
            ],
          ),
        ),
      ),
    );
  }
}
