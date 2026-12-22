import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../app/configuration/app_identity.dart';
import '../../app/providers.dart';
import '../../app/theme/app_theme.dart';
import '../../core/errors/app_exception.dart';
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

    final recentSftp = sftpServers.where((s) => s.lastConnectedAt != null || s.favorite).toList()
      ..sort((a, b) {
        if (a.favorite != b.favorite) return a.favorite ? -1 : 1;
        final at = a.lastConnectedAt, bt = b.lastConnectedAt;
        if (at == null || bt == null) return at == null ? (bt == null ? 0 : 1) : -1;
        return bt.compareTo(at);
      });
    final sftpList = recentSftp.isEmpty ? (sftpServers.toList()..sort((a, b) => a.name.compareTo(b.name))) : recentSftp;

    // A failed read is not an empty list: the welcome page would invite
    // someone with saved servers to create them again.
    final readError = connectionsRead.error ?? sftpRead.error;
    if (readError != null) {
      return Padding(
        padding: EdgeInsets.all(phone ? Space.lg : Space.xl),
        child: Align(
          alignment: Alignment.topCenter,
          child: ErrorPanel(
            message: 'Could not read your saved connections.',
            hint: AppException.from(readError).message,
            onRetry: () {
              ref.invalidate(connectionsProvider);
              ref.invalidate(sftpProfilesProvider);
            },
          ),
        ),
      );
    }

    if (connections.isEmpty && sftpServers.isEmpty) {
      // Nothing until both lists are read: the welcome page would otherwise
      // flash up for everyone as the app opens.
      if (!connectionsRead.hasValue || !sftpRead.hasValue) return const SizedBox.shrink();
      return _Onboarding(paletteHint: keymap.labelFor(AppCommand.commandPalette));
    }

    // A finger needs a full-size target; a pointer gets the compact one.
    Widget viewAll(String route) => GhostButton(
      size: Layout.isTouch(context) ? ButtonSize.normal : ButtonSize.small,
      density: Layout.isTouch(context) ? ButtonDensity.normal : ButtonDensity.dense,
      onPressed: () => context.go(route),
      child: const Text('View all'),
    );

    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageSection(
          inset: Space.md,
          title: 'Recent connections',
          trailing: viewAll('/connections/recent'),
          child: recent.isEmpty
              ? const _EmptyLine('Connections you open appear here.')
              : Column(
                  children: [
                    for (final p in recent.take(6)) ConnectionRow(profile: p, showGroup: tree.path(p.groupId)),
                  ],
                ),
        ),
        const SizedBox(height: Space.xl),
        PageSection(
          inset: Space.md,
          title: 'Favorites',
          trailing: favorites.isEmpty ? null : viewAll('/connections/favorites'),
          child: favorites.isEmpty
              ? const _EmptyLine('Star a connection to keep it here.')
              : Column(
                  children: [
                    for (final p in favorites.take(8)) ConnectionRow(profile: p, showGroup: tree.path(p.groupId)),
                  ],
                ),
        ),
      ],
    );
    final secondary = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageSection(
          inset: Space.md,
          title: 'SFTP connections',
          trailing: sftpServers.isEmpty ? null : viewAll('/sftp/servers'),
          child: sftpServers.isEmpty
              ? Padding(
                  padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Save a file server to browse and transfer files.').small().muted(),
                      const SizedBox(height: Space.sm),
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
        const SizedBox(height: Space.xl),
        PageSection(
          inset: Space.md,
          title: 'Groups',
          child: groups.isEmpty
              ? const _EmptyLine('Put connections into groups to keep them in order.')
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
        const SizedBox(height: Space.xl),
        PageSection(
          inset: Space.md,
          title: 'Recent activity',
          trailing: viewAll('/activity'),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.md),
            child: activity.isEmpty
                ? (history.isEmpty
                      ? const _EmptyLine('Connections and transfers you make show up here.', padded: false)
                      : Column(children: [for (final h in history.take(8)) _HistoryLine(entry: h)]))
                : Column(children: [for (final e in activity.take(8)) _ActivityLine(event: e)]),
          ),
        ),
      ],
    );

    return ListView(
      padding: EdgeInsets.all(phone ? Space.lg : Space.xl),
      children: [
        ActionRow(
          actions: [
            OutlineButton(
              size: ButtonSize.small,
              leading: const Icon(LucideIcons.download, size: 14),
              onPressed: () => showSshConfigImport(context, ref),
              child: Text(phone || PlatformInfo.isAndroid ? 'Import SSH config' : 'Import ~/.ssh/config'),
            ),
            const SizedBox(width: Space.sm),
            OutlineButton(
              size: ButtonSize.small,
              leading: const Icon(LucideIcons.hardDrive, size: 14),
              onPressed: () => showSftpEditor(context, ref),
              child: const Text('New SFTP connection'),
            ),
            const SizedBox(width: Space.sm),
            PrimaryButton(
              size: ButtonSize.small,
              leading: const Icon(LucideIcons.plus, size: 14),
              onPressed: () => showConnectionEditor(context, ref),
              child: const Text('New SSH connection'),
            ),
          ],
          child: Semantics(header: true, child: const Text('Overview').large().semiBold()),
        ),
        const SizedBox(height: Space.sm),
        _Counts(
          ssh: connections.length,
          sftp: sftpServers.length,
          active: active.length,
          transfers: activeTransfers,
          favorites: favorites.length,
          failures: failures24h,
        ),
        const SizedBox(height: Space.xl),
        SectionCard(
          title: 'Quick connect',
          trailing: KeyHint(keymap.labelFor(AppCommand.quickConnect)),
          child: const QuickConnectForm(compact: true),
        ),
        const SizedBox(height: Space.xl),
        LayoutBuilder(
          builder: (context, c) {
            if (c.maxWidth <= 900) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  main,
                  const SizedBox(height: Space.xl),
                  secondary,
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 3, child: main),
                const SizedBox(width: Space.xl),
                Expanded(flex: 2, child: secondary),
              ],
            );
          },
        ),
        // Last, so it never pushes the page's own actions down.
        const UpdateCheckNote(top: Space.xl),
      ],
    );
  }
}

/// The figures as one quiet line under the title; each opens its page.
/// Failures show only when there are some, and then say so in words.
class _Counts extends StatelessWidget {
  const _Counts({
    required this.ssh,
    required this.sftp,
    required this.active,
    required this.transfers,
    required this.favorites,
    required this.failures,
  });
  final int ssh;
  final int sftp;
  final int active;
  final int transfers;
  final int favorites;
  final int failures;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final error = StatusColors.text(StatusColors.error, theme.brightness);
    return Wrap(
      spacing: Space.lg,
      runSpacing: Space.xs,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _CountLink(count: ssh, one: 'SSH connection', many: 'SSH connections', route: '/connections'),
        _CountLink(count: sftp, one: 'SFTP connection', many: 'SFTP connections', route: '/sftp/servers'),
        _CountLink(count: active, one: 'active session', many: 'active sessions', route: '/terminal'),
        _CountLink(count: transfers, one: 'transfer running', many: 'transfers running', route: '/sftp'),
        _CountLink(count: favorites, one: 'favorite', many: 'favorites', route: '/connections/favorites'),
        if (failures > 0)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(LucideIcons.circleAlert, size: 14, color: error),
              const SizedBox(width: Space.xs),
              Text(
                '${plural(failures, 'failed connection')} in the last 24 hours',
                style: TextStyle(fontSize: 14, color: error, fontWeight: FontWeight.w500),
              ),
            ],
          ),
      ],
    );
  }
}

class _CountLink extends StatefulWidget {
  const _CountLink({required this.count, required this.one, required this.many, required this.route});
  final int count;
  final String one;
  final String many;
  final String route;

  @override
  State<_CountLink> createState() => _CountLinkState();
}

class _CountLinkState extends State<_CountLink> {
  bool _hover = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final label = widget.count == 1 ? widget.one : widget.many;
    final decoration = _hover ? TextDecoration.underline : TextDecoration.none;
    return Semantics(
      link: true,
      label: '${widget.count} $label',
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (v) => setState(() => _hover = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              context.go(widget.route);
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => context.go(widget.route),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: Space.xxs, vertical: Space.xxs),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(theme.radiusSm),
              border: Border.all(color: _focused ? cs.ring : const Color(0x00000000), width: 1.5),
            ),
            child: ExcludeSemantics(
              child: Text.rich(
                TextSpan(
                  children: [
                    TextSpan(
                      text: '${widget.count}',
                      style: TextStyle(fontWeight: FontWeight.w600, color: cs.foreground, decoration: decoration),
                    ),
                    TextSpan(
                      text: ' $label',
                      style: TextStyle(color: cs.mutedForeground, decoration: decoration),
                    ),
                  ],
                ),
                style: const TextStyle(fontSize: 14),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _EmptyLine extends StatelessWidget {
  const _EmptyLine(this.text, {this.padded = true});
  final String text;
  final bool padded;

  @override
  Widget build(BuildContext context) => Padding(
    padding: padded
        ? const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm)
        : const EdgeInsets.symmetric(vertical: Space.sm),
    child: Text(text).small().muted(),
  );
}

/// A row that can be clicked or reached and opened with the keyboard,
/// lit on hover and ringed on focus like a connection row.
class _RowButton extends StatefulWidget {
  const _RowButton({required this.label, required this.onTap, required this.child, this.onSecondaryTapUp});
  final String label;
  final VoidCallback onTap;
  final GestureTapUpCallback? onSecondaryTapUp;
  final Widget child;

  @override
  State<_RowButton> createState() => _RowButtonState();
}

class _RowButtonState extends State<_RowButton> {
  bool _hover = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Semantics(
      container: true,
      button: true,
      label: widget.label,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (v) => setState(() => _hover = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        shortcuts: const {
          SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
          SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
        },
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onTap();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onTap,
          onSecondaryTapUp: widget.onSecondaryTapUp,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: Space.sm),
            decoration: BoxDecoration(
              color: _hover || _focused ? cs.muted.withValues(alpha: 0.45) : null,
              borderRadius: BorderRadius.circular(theme.radiusMd),
              border: Border.all(color: _focused ? cs.ring : const Color(0x00000000), width: 1.5),
            ),
            child: ExcludeSemantics(child: widget.child),
          ),
        ),
      ),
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
  Widget build(BuildContext context, WidgetRef ref) {
    final cs = Theme.of(context).colorScheme;
    return _RowButton(
      label: '${server.name}, ${open ? 'Open' : 'Not open'}${server.favorite ? ', Favorite' : ''}, ${server.address}',
      onTap: () => context.go('/sftp?server=${server.id}'),
      onSecondaryTapUp: (d) => showDropdown<void>(
        context: context,
        position: d.globalPosition,
        builder: (_) => DropdownMenu(children: sftpServerMenu(context, ref, server)),
      ),
      child: Row(
        children: [
          StatusDot(color: open ? StatusColors.online : StatusColors.offline, size: 7),
          const SizedBox(width: Space.md),
          // Name and address share what the time leaves, each taking only
          // the width it needs, so the time stays at the row's end.
          Expanded(
            child: Row(
              children: [
                Flexible(child: Text(server.name, maxLines: 1, overflow: TextOverflow.ellipsis).small().medium()),
                if (server.favorite) ...[
                  const SizedBox(width: Space.xs),
                  // Muted, as on SSH rows: orange means the staging environment.
                  Icon(LucideIcons.star, size: 11, color: cs.mutedForeground),
                ],
                const SizedBox(width: Space.sm),
                Flexible(
                  flex: 2,
                  child: Text(
                    server.address,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontFamily: monoFont, fontSize: 12, color: cs.mutedForeground),
                  ),
                ),
              ],
            ),
          ),
          if (server.lastConnectedAt != null) ...[
            const SizedBox(width: Space.sm),
            Text(formatRelative(server.lastConnectedAt!)).xSmall().muted(),
          ],
        ],
      ),
    );
  }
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
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Icon(
              activityIcon(event.category),
              size: 12,
              color: StatusColors.text(color, Theme.of(context).brightness),
            ),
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
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return _RowButton(
      label: '${group.name}, ${plural(count, 'connection')}',
      onTap: () => context.go('/connections/groups?group=${group.id}'),
      child: Row(
        children: [
          Icon(LucideIcons.folder, size: 14, color: group.color == null ? cs.mutedForeground : Color(group.color!)),
          const SizedBox(width: Space.sm),
          Expanded(child: Text(group.name, maxLines: 1, overflow: TextOverflow.ellipsis).small()),
          const SizedBox(width: Space.sm),
          Text('$count').xSmall().muted(),
        ],
      ),
    );
  }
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
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 5),
            child: StatusDot(
              color: color,
              size: 6,
              semanticLabel: entry.outcome == SessionOutcome.failed ? 'Failed' : null,
            ),
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${entry.username}@${entry.host}',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: monoFont,
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: cs.foreground,
                  ),
                ),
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

/// Says once that the update check, on by default, contacts GitHub; gone
/// for good when dismissed, and while the check is off.
class UpdateCheckNote extends ConsumerWidget {
  const UpdateCheckNote({super.key, this.top = 0});

  /// Space above the note, when it shows.
  final double top;

  static const message =
      '${AppIdentity.name} checks GitHub for new versions once a day. Turn this off in Settings → About.';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final show = ref.watch(settingsProvider.select((s) => s.checkForUpdates && !s.updateCheckNoticeSeen));
    if (!show) return const SizedBox.shrink();
    return Padding(
      padding: EdgeInsets.only(top: top),
      child: NoticePanel(
        message: message,
        action: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            GhostButton(
              size: ButtonSize.small,
              onPressed: () => context.go('/settings?section=about'),
              child: const Text('Open settings'),
            ),
            IconAction(
              icon: LucideIcons.x,
              tooltip: 'Dismiss note',
              onPressed: () =>
                  ref.read(settingsProvider.notifier).update((s) => s.copyWith(updateCheckNoticeSeen: true)),
            ),
          ],
        ),
      ),
    );
  }
}

class _Onboarding extends ConsumerWidget {
  const _Onboarding({required this.paletteHint});
  final String paletteHint;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final android = PlatformInfo.isAndroid;
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.all(Layout.isPhone(context) ? Space.lg : Space.xl),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 620),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(header: true, child: const Text('Welcome to handuLINK').large().semiBold()),
              const SizedBox(height: Space.xs),
              const Text('Type an address below to connect now, or save the servers you use.').small().muted(),
              const SizedBox(height: Space.xl),
              const SectionCard(title: 'Quick connect', child: QuickConnectForm(compact: true)),
              const SizedBox(height: Space.xl),
              PageSection(
                inset: Space.md,
                title: 'Save your servers',
                child: Column(
                  children: [
                    _StartLine(
                      icon: LucideIcons.plus,
                      title: 'New SSH connection',
                      body: 'Save a server with its sign-in, jump host and terminal settings.',
                      onTap: () => showConnectionEditor(context, ref),
                    ),
                    _StartLine(
                      icon: LucideIcons.hardDrive,
                      title: 'New SFTP connection',
                      body: 'Save a file server with its start folders and transfer preferences.',
                      onTap: () => showSftpEditor(context, ref),
                    ),
                    _StartLine(
                      icon: LucideIcons.fileCode,
                      title: android ? 'Import SSH config' : 'Import ~/.ssh/config',
                      body: 'Create connections from your OpenSSH config. You see what will be imported first.',
                      onTap: () => showSshConfigImport(context, ref),
                    ),
                    _StartLine(
                      icon: LucideIcons.key,
                      title: 'Add an SSH key',
                      body: 'Import a private key you have, or generate a new Ed25519 key.',
                      onTap: () => context.go('/keys'),
                    ),
                  ],
                ),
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
              const UpdateCheckNote(top: Space.xl),
            ],
          ),
        ),
      ),
    );
  }
}

/// One way to start, as a row: what it does, in a line, and where it leads.
class _StartLine extends StatelessWidget {
  const _StartLine({required this.icon, required this.title, required this.body, required this.onTap});
  final IconData icon;
  final String title;
  final String body;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return _RowButton(
      label: '$title. $body',
      onTap: onTap,
      child: Row(
        children: [
          Icon(icon, size: 16, color: AppTheme.accentText(context)),
          const SizedBox(width: Space.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title).small().medium(),
                const SizedBox(height: Space.xxs),
                Text(body).xSmall().muted(),
              ],
            ),
          ),
          const SizedBox(width: Space.sm),
          Icon(LucideIcons.chevronRight, size: 14, color: cs.mutedForeground),
        ],
      ),
    );
  }
}
