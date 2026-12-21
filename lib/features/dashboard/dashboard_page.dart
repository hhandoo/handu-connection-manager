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
import '../../shared/viz/stat_tile.dart';
import '../../shared/widgets/responsive.dart';
import '../connections/ui/connection_actions.dart';
import '../connections/ui/connection_editor.dart';
import '../connections/ui/import_dialogs.dart';
import '../connections/ui/quick_connect.dart';
import '../activity/activity_page.dart';
import '../sftp/ui/sftp_editor.dart';
import '../sftp/ui/sftp_page.dart';
import '../sftp/ui/sftp_servers_page.dart';

class DashboardPage extends ConsumerWidget {
  const DashboardPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // As used: a group's user, port and environment tag show here too.
    final connectionsRead = ref.watch(effectiveConnectionsProvider);
    final connections = connectionsRead.value ?? const <ConnectionProfile>[];
    final groups = ref.watch(groupsProvider).value ?? const <ConnectionGroup>[];
    final history = ref.watch(recentHistoryProvider).value ?? const <SessionHistoryEntry>[];
    final sftpRead = ref.watch(sftpProfilesProvider);
    final sftpServers = sftpRead.value ?? const <SftpProfile>[];
    final openSftp = ref.watch(sftpOpenServerProvider);
    // Only the count: a running transfer notifies many times a second.
    final activeTransfers = ref.watch(transferQueueProvider.select((q) => q.activeCount));
    final activity = ref.watch(_recentActivityProvider).value ?? const <ActivityEvent>[];
    final active = ref.watch(activeConnectionsProvider).value ?? const [];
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
    // On a phone the grid gives each tile its width.
    final tileWidth = phone ? double.infinity : 168.0;

    final recentSftp = sftpServers.where((s) => s.lastConnectedAt != null || s.favorite).toList()
      ..sort((a, b) {
        if (a.favorite != b.favorite) return a.favorite ? -1 : 1;
        final at = a.lastConnectedAt, bt = b.lastConnectedAt;
        if (at == null || bt == null) return at == null ? (bt == null ? 0 : 1) : -1;
        return bt.compareTo(at);
      });
    final sftpList = recentSftp.isEmpty ? (sftpServers.toList()..sort((a, b) => a.name.compareTo(b.name))) : recentSftp;

    if (connections.isEmpty && sftpServers.isEmpty) {
      // Nothing until both lists are read: the welcome page would otherwise
      // flash up for everyone as the app opens.
      bool read(AsyncValue<Object?> v) => v.hasValue || v.hasError;
      if (!read(connectionsRead) || !read(sftpRead)) return const SizedBox.shrink();
      return _Onboarding(paletteHint: keymap.labelFor(AppCommand.commandPalette));
    }

    return ListView(
      padding: EdgeInsets.all(phone ? Space.lg : Space.xl),
      children: [
        ActionRow(
          actions: [
            OutlineButton(
              size: ButtonSize.small,
              leading: const Icon(LucideIcons.download, size: 14),
              onPressed: () => showSshConfigImport(context, ref),
              child: Text(
                phone ? 'Import config' : (PlatformInfo.isAndroid ? 'Import SSH config' : 'Import ~/.ssh/config'),
              ),
            ),
            const SizedBox(width: Space.sm),
            OutlineButton(
              size: ButtonSize.small,
              leading: const Icon(LucideIcons.hardDrive, size: 14),
              onPressed: () => showSftpEditor(context, ref),
              child: Text(phone ? 'New SFTP' : 'New SFTP connection'),
            ),
            const SizedBox(width: Space.sm),
            PrimaryButton(
              size: ButtonSize.small,
              leading: const Icon(LucideIcons.plus, size: 14),
              onPressed: () => showConnectionEditor(context, ref),
              child: const Text('New SSH connection'),
            ),
          ],
          child: const Text('Overview').large().semiBold(),
        ),
        const SizedBox(height: Space.lg),
        _TileGrid(
          phone: phone,
          tiles: [
            StatTile(
              width: tileWidth,
              icon: LucideIcons.server,
              label: 'SSH connections',
              value: '${connections.length}',
              onTap: () => context.go('/connections'),
            ),
            StatTile(
              width: tileWidth,
              icon: LucideIcons.hardDrive,
              label: 'SFTP connections',
              value: '${sftpServers.length}',
              onTap: () => context.go('/sftp/servers'),
            ),
            StatTile(
              width: tileWidth,
              icon: LucideIcons.activity,
              label: 'Active sessions',
              value: '${active.length}',
              accent: active.isEmpty ? null : StatusColors.online,
              onTap: () => context.go('/terminal'),
            ),
            StatTile(
              width: tileWidth,
              icon: LucideIcons.arrowUpDown,
              label: 'Transfers running',
              value: '$activeTransfers',
              accent: activeTransfers == 0 ? null : StatusColors.online,
              onTap: () => context.go('/sftp'),
            ),
            StatTile(
              width: tileWidth,
              icon: LucideIcons.star,
              label: 'Favorites',
              value: '${favorites.length}',
              onTap: () => context.go('/connections/favorites'),
            ),
            StatTile(
              width: tileWidth,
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
                  title: 'SFTP connections',
                  trailing: GhostButton(
                    size: ButtonSize.small,
                    onPressed: () => context.go('/sftp/servers'),
                    child: const Text('View all'),
                  ),
                  padding: const EdgeInsets.all(Space.xs),
                  child: sftpServers.isEmpty
                      ? Padding(
                          padding: const EdgeInsets.all(Space.lg),
                          child: Row(
                            children: [
                              const Expanded(child: Text('Save a file server to browse and transfer files.')),
                              OutlineButton(
                                size: ButtonSize.small,
                                onPressed: () => showSftpEditor(context, ref),
                                child: const Text('New SFTP connection'),
                              ),
                            ],
                          ),
                        )
                      : Column(
                          children: [for (final s in sftpList.take(5)) _SftpLine(server: s, open: openSftp == s.id)],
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
                  title: 'Recent activity',
                  trailing: GhostButton(
                    size: ButtonSize.small,
                    onPressed: () => context.go('/activity'),
                    child: const Text('View all'),
                  ),
                  child: activity.isEmpty
                      ? (history.isEmpty
                            ? const Text('Nothing has happened yet.').small().muted()
                            : Column(children: [for (final h in history.take(8)) _HistoryLine(entry: h)]))
                      : Column(children: [for (final e in activity.take(8)) _ActivityLine(event: e)]),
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

const _recentActivity = ActivityFilter(limit: 8);

/// Kept while the app runs (one small query), so coming back to the
/// overview shows the recent activity at once instead of loading it again.
final _recentActivityProvider = StreamProvider<List<ActivityEvent>>(
  (ref) => ref.watch(activityRepositoryProvider).watch(_recentActivity),
);

class _SftpLine extends ConsumerWidget {
  const _SftpLine({required this.server, required this.open});
  final SftpProfile server;
  final bool open;

  @override
  Widget build(BuildContext context, WidgetRef ref) => GestureDetector(
    onTap: () => context.go('/sftp?server=${server.id}'),
    onSecondaryTapUp: (d) => showDropdown<void>(
      context: context,
      position: d.globalPosition,
      builder: (_) => DropdownMenu(children: sftpServerMenu(context, ref, server)),
    ),
    child: MouseRegion(
      cursor: SystemMouseCursors.click,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
        child: Row(
          children: [
            StatusDot(color: open ? StatusColors.online : StatusColors.offline, size: 7),
            const SizedBox(width: Space.sm),
            if (server.favorite) ...[
              const Icon(LucideIcons.star, size: 12, color: StatusColors.warning),
              const SizedBox(width: Space.xs),
            ],
            Expanded(child: Text(server.name, maxLines: 1, overflow: TextOverflow.ellipsis).small().medium()),
            const SizedBox(width: Space.sm),
            Flexible(child: Text(server.address, maxLines: 1, overflow: TextOverflow.ellipsis).xSmall().muted()),
            if (server.lastConnectedAt != null) ...[
              const SizedBox(width: Space.md),
              Text(formatRelative(server.lastConnectedAt!)).xSmall().muted(),
            ],
          ],
        ),
      ),
    ),
  );
}

class _ActivityLine extends StatelessWidget {
  const _ActivityLine({required this.event});
  final ActivityEvent event;

  @override
  Widget build(BuildContext context) {
    final color = switch (event.outcome) {
      ActivityOutcome.success => StatusColors.online,
      ActivityOutcome.failure => StatusColors.error,
      ActivityOutcome.cancelled => StatusColors.warning,
      ActivityOutcome.info => StatusColors.offline,
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(activityIcon(event.category), size: 12, color: color),
          ),
          const SizedBox(width: Space.sm),
          Expanded(child: Text(event.summary, maxLines: 2, overflow: TextOverflow.ellipsis).xSmall()),
          const SizedBox(width: Space.sm),
          Text(formatRelative(event.at)).xSmall().muted(),
        ],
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
              const Text('Welcome to handuLINK').large().semiBold(),
              const SizedBox(height: Space.xs),
              const Text('Connect to a server, or bring in the hosts you already use.').small().muted(),
              const SizedBox(height: Space.xl),
              const SectionCard(title: 'Quick connect', child: QuickConnectForm(compact: true)),
              const SizedBox(height: Space.lg),
              FieldRow(
                children: [
                  _ActionCard(
                    icon: LucideIcons.plus,
                    title: 'New SSH connection',
                    body: 'Save a server with its authentication, jump host and terminal settings.',
                    onTap: () => showConnectionEditor(context, ref),
                  ),
                  _ActionCard(
                    icon: LucideIcons.hardDrive,
                    title: 'New SFTP connection',
                    body: 'Save a file server of its own, with start folders and transfer preferences.',
                    onTap: () => showSftpEditor(context, ref),
                  ),
                ],
              ),
              if (!Layout.isPhone(context)) const SizedBox(height: Space.md),
              FieldRow(
                children: [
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
          height: Layout.isPhone(context) ? null : 150,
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

/// Figures in a wrapping row on a desktop; on a phone two a row, each pair
/// the same height so the grid lines up.
class _TileGrid extends StatelessWidget {
  const _TileGrid({required this.phone, required this.tiles});
  final bool phone;
  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) {
    if (!phone) return Wrap(spacing: Space.md, runSpacing: Space.md, children: tiles);
    return Column(
      children: [
        for (var i = 0; i < tiles.length; i += 2) ...[
          if (i > 0) const SizedBox(height: Space.md),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: tiles[i]),
                const SizedBox(width: Space.md),
                Expanded(child: i + 1 < tiles.length ? tiles[i + 1] : const SizedBox()),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
