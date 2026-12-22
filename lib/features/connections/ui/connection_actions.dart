import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/platform/platform_info.dart';
import '../../../core/utilities/format.dart';
import '../../../domain/entities/entities.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/layout.dart';
import '../../../shared/widgets/common.dart';
import '../../protocols/ui/reachability_dialog.dart';
import '../../terminal/workspace_controller.dart';
import '../../launch/launch_links.dart';
import '../../launch/launch_request.dart';
import 'connection_editor.dart';

Future<void> connectProfile(BuildContext context, WidgetRef ref, ConnectionProfile p) =>
    guarded(context, () => ref.read(workspaceProvider.notifier).openProfile(p));

/// Opens the editor on the connection as saved: [p] may be the effective
/// profile shown on screen, whose inherited values must not be saved as the
/// connection's own.
Future<void> editProfile(BuildContext context, WidgetRef ref, ConnectionProfile p) async {
  final stored = await ref.read(connectionRepositoryProvider).getById(p.id);
  if (stored == null || !context.mounted) return;
  await showConnectionEditor(context, ref, existing: stored);
}

/// The `ssh` command that reaches [p] as it is used (group settings
/// applied): port, user and jump hosts. Options the command line cannot
/// carry (a saved proxy, environment variables) are left out.
String sshCommandFor(ConnectionProfile p, {ConnectionProfile? savedJump}) {
  String hop(String user, String host, int port) =>
      '${user.isEmpty ? '' : '$user@'}${host.contains(':') ? '[$host]' : host}${port == 22 ? '' : ':$port'}';
  final jump = savedJump != null
      ? hop(savedJump.username, savedJump.host, savedJump.port)
      : p.proxyJump.trim().isEmpty
      ? null
      : p.proxyJump.trim();
  return [
    'ssh',
    if (p.port != 22) '-p ${p.port}',
    if (jump != null) '-J $jump',
    if (p.agentForwarding == AgentForwarding.on) '-A',
    '${p.username}@${p.host}',
  ].join(' ');
}

Future<void> copySshCommand(WidgetRef ref, ConnectionProfile p) async {
  final load = ref.read(effectiveProfileLoaderProvider);
  final effective = await load(p.id) ?? p;
  final jump = effective.jumpHostId == null ? null : await load(effective.jumpHostId!);
  await Clipboard.setData(ClipboardData(text: sshCommandFor(effective, savedJump: jump)));
}

Future<void> duplicateProfile(BuildContext context, WidgetRef ref, ConnectionProfile shown) async {
  final p = await ref.read(connectionRepositoryProvider).getById(shown.id) ?? shown;
  if (!context.mounted) return;
  final now = DateTime.now();
  await showConnectionEditor(
    context,
    ref,
    template: p.copyWith(
      id: const Uuid().v4(),
      name: '${p.name} (copy)',
      createdAt: now,
      updatedAt: now,
      lastConnectedAt: () => null,
      connectCount: 0,
      favorite: false,
    ),
  );
}

Future<void> deleteProfile(BuildContext context, WidgetRef ref, ConnectionProfile p) async {
  final ok = await confirmDialog(
    context,
    title: 'Delete "${p.name}"?',
    message:
        'The connection and its port-forwarding rules are removed. Its session history and activity stay, '
        'without the link; clear them in Settings → Backup & data. '
        'Saved passwords and keys stay under Credentials and SSH keys.',
    confirmLabel: 'Delete',
    destructive: true,
  );
  if (!ok || !context.mounted) return;
  final activity = ref.read(activityRecorderProvider);
  await guarded(context, () async {
    await ref.read(credentialVaultProvider).deleteConnection(p.id);
    await activity.record(
      ActivityCategory.configuration,
      'connection_deleted',
      outcome: ActivityOutcome.success,
      summary: 'Deleted the connection "${p.name}"',
      target: p.displayAddress,
    );
  });
}

List<MenuItem> connectionMenu(BuildContext context, WidgetRef ref, ConnectionProfile p) => [
  MenuButton(
    leading: const Icon(LucideIcons.plug, size: 14),
    onPressed: (_) => connectProfile(context, ref, p),
    child: const Text('Connect'),
  ),
  MenuButton(
    leading: const Icon(LucideIcons.hardDrive, size: 14),
    onPressed: (_) => context.go('/sftp?profile=${p.id}'),
    child: const Text('Browse files'),
  ),
  MenuButton(
    leading: const Icon(LucideIcons.radar, size: 14),
    onPressed: (_) => showReachabilityCheck(context, p),
    child: const Text('Check reachability'),
  ),
  MenuButton(
    leading: const Icon(LucideIcons.activity, size: 14),
    onPressed: (_) => context.go('/monitor?server=${p.id}'),
    child: const Text('Monitor'),
  ),
  const MenuDivider(),
  MenuButton(
    leading: const Icon(LucideIcons.pencil, size: 14),
    onPressed: (_) => editProfile(context, ref, p),
    child: const Text('Edit…'),
  ),
  MenuButton(
    leading: const Icon(LucideIcons.copy, size: 14),
    onPressed: (_) => duplicateProfile(context, ref, p),
    child: const Text('Duplicate…'),
  ),
  MenuButton(
    leading: Icon(p.favorite ? LucideIcons.starOff : LucideIcons.star, size: 14),
    onPressed: (_) => guarded(
      context,
      () => ref.read(connectionRepositoryProvider).setFavorite(p.id, !p.favorite),
      errorTitle: p.favorite ? 'Could not remove from favorites' : 'Could not add to favorites',
    ),
    child: Text(p.favorite ? 'Remove from favorites' : 'Add to favorites'),
  ),
  MenuButton(
    leading: const Icon(LucideIcons.clipboard, size: 14),
    onPressed: (_) => guarded(context, () async {
      await copySshCommand(ref, p);
      if (context.mounted) showSuccess(context, 'ssh command copied');
    }, errorTitle: 'Could not copy the ssh command'),
    child: const Text('Copy ssh command'),
  ),
  if (!PlatformInfo.isAndroid && ref.read(settingsProvider).launchLinksCommandLine)
    MenuButton(
      leading: const Icon(LucideIcons.squareTerminal, size: 14),
      onPressed: (_) => _copy(context, launchCommandLine(p.id), 'Command line copied'),
      child: const Text('Copy command line'),
    ),
  if (ref.read(settingsProvider).launchLinksUrls && (PlatformInfo.isLinux || PlatformInfo.isWindows))
    MenuButton(
      leading: const Icon(LucideIcons.link, size: 14),
      onPressed: (_) => _copy(context, LaunchRequestParser.linkFor(LaunchKind.ssh, p.id), 'Launch link copied'),
      child: const Text('Copy launch link'),
    ),
  const MenuDivider(),
  MenuButton(
    leading: const Icon(LucideIcons.trash2, size: 14),
    onPressed: (_) => deleteProfile(context, ref, p),
    child: const Text('Delete…'),
  ),
];

Future<void> _copy(BuildContext context, String text, String done) async {
  await Clipboard.setData(ClipboardData(text: text));
  if (context.mounted) showSuccess(context, done);
}

/// Dense list row for a connection.
class ConnectionRow extends ConsumerStatefulWidget {
  const ConnectionRow({
    super.key,
    required this.profile,
    this.selected = false,
    this.onTap,
    this.showGroup,
    this.health,
  });
  final ConnectionProfile profile;
  final bool selected;
  final VoidCallback? onTap;
  final String? showGroup;
  final ConnectionHealth? health;

  @override
  ConsumerState<ConnectionRow> createState() => _ConnectionRowState();
}

class _ConnectionRowState extends ConsumerState<ConnectionRow> {
  final _focusNode = FocusNode(debugLabel: 'connection row');
  bool _hover = false;
  bool _focused = false;

  /// Focus is on one of the row's own buttons (reached with Tab).
  bool _focusWithin = false;

  @override
  void dispose() {
    _focusNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // Shown as used: the environment badge, user and port a group gives.
    final p = ref.watch(effectiveConnectionProvider(widget.profile.id)) ?? widget.profile;
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final active =
        ref.watch(activeConnectionsProvider).value?.any((c) => c.target.profileId == p.id && c.isConnected) ?? false;
    final touch = Layout.isTouch(context);
    final h = widget.health;
    final failed =
        !active &&
        h != null &&
        h.attempts > 0 &&
        h.lastFailure != null &&
        (h.lastSuccess == null || h.lastFailure!.isAfter(h.lastSuccess!));
    final healthColor = active
        ? StatusColors.online
        : failed
        ? StatusColors.error
        : StatusColors.offline;
    // Selects (or opens) the connection; Enter and Space do the same.
    final open = widget.onTap ?? () => context.go('/connections?id=${p.id}');
    // The row's actions show on hover and, for the keyboard, while the row
    // or one of its buttons has focus.
    final showActions =
        _hover ||
        _focused ||
        (_focusWithin &&
            !_focusNode.hasPrimaryFocus &&
            FocusManager.instance.highlightMode == FocusHighlightMode.traditional);
    void showMenu() => showDropdown<void>(
      context: context,
      builder: (_) => DropdownMenu(children: connectionMenu(context, ref, p)),
    );
    return ContextMenu(
      items: connectionMenu(context, ref, p),
      // One node for screen readers: the name and the state the dot shows by
      // colour. The buttons inside stay separate.
      child: Focus(
        canRequestFocus: false,
        skipTraversal: true,
        onFocusChange: (v) => setState(() => _focusWithin = v),
        child: Semantics(
          container: true,
          button: true,
          selected: widget.selected,
          label: [
            p.name,
            active ? 'Connected' : (failed ? 'Last attempt failed' : 'Not connected'),
            p.displayAddress,
            if (p.environment != EnvironmentTag.none) '${p.environment.label} environment',
            if (p.favorite) 'Favorite',
          ].join(', '),
          // Not shadcn's Clickable: its double tap needs two clicks within
          // 40 ms. The detector gives focus, Enter/Space and the menu keys.
          child: FocusableActionDetector(
            focusNode: _focusNode,
            mouseCursor: SystemMouseCursors.click,
            onShowHoverHighlight: (v) => setState(() => _hover = v),
            onShowFocusHighlight: (v) => setState(() => _focused = v),
            shortcuts: const {
              SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
              SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
              SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
              // The keyboard's way to the right-click menu.
              SingleActivator(LogicalKeyboardKey.f10, shift: true): _ShowMenuIntent(),
              SingleActivator(LogicalKeyboardKey.contextMenu): _ShowMenuIntent(),
            },
            actions: {
              ActivateIntent: CallbackAction<ActivateIntent>(
                onInvoke: (_) {
                  open();
                  return null;
                },
              ),
              _ShowMenuIntent: CallbackAction<_ShowMenuIntent>(
                onInvoke: (_) {
                  showMenu();
                  return null;
                },
              ),
            },
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTapDown: (_) => _focusNode.requestFocus(),
              onTap: widget.onTap ?? (touch ? open : null),
              onDoubleTap: touch ? null : () => connectProfile(context, ref, p),
              child: Container(
                // A minimum, not a fixed height: large text sizes grow the row.
                constraints: BoxConstraints(minHeight: touch ? 58 : 48),
                padding: const EdgeInsets.fromLTRB(Space.xs, Space.xs, Space.md, Space.xs),
                decoration: BoxDecoration(
                  color: widget.selected ? cs.muted : (_hover || _focused ? cs.muted.withValues(alpha: 0.45) : null),
                  borderRadius: BorderRadius.circular(theme.radiusMd),
                  border: _focused ? Border.all(color: cs.ring, width: Targets.focusRingWidth) : null,
                ),
                child: Row(
                  children: [
                    // The environment, on the leading edge; the row's label says it in words.
                    ExcludeSemantics(
                      child: EnvironmentRail(environment: p.environment, height: touch ? 40 : 32),
                    ),
                    const SizedBox(width: Space.sm + 2),
                    // A failed attempt changes shape as well as color; the
                    // row's label says it in words.
                    ExcludeSemantics(
                      child: failed
                          ? const SizedBox.square(
                              dimension: 7,
                              child: OverflowBox(
                                maxWidth: 12,
                                maxHeight: 12,
                                child: Icon(LucideIcons.circleAlert, size: 12, color: StatusColors.error),
                              ),
                            )
                          : StatusDot(color: healthColor, size: 7),
                    ),
                    const SizedBox(width: Space.md),
                    Expanded(
                      child: ExcludeSemantics(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            LayoutBuilder(
                              builder: (context, constraints) {
                                // The name comes first: show only the tags that leave it some room.
                                const tagWidth = 90.0, nameAndEnvironment = 230.0;
                                final tags = ((constraints.maxWidth - nameAndEnvironment) ~/ (tagWidth + Space.sm))
                                    .clamp(0, 3);
                                return Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        p.name,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                                      ),
                                    ),
                                    if (p.favorite) ...[
                                      const SizedBox(width: Space.xs),
                                      Icon(LucideIcons.star, size: 12, color: cs.mutedForeground),
                                    ],
                                    if (p.environment != EnvironmentTag.none) ...[
                                      const SizedBox(width: Space.sm),
                                      Pill(
                                        label: p.environment.label,
                                        color: AppTheme.environmentColor(p.environment.name),
                                      ),
                                    ],
                                    for (final t in p.tags.take(tags)) ...[
                                      const SizedBox(width: Space.sm),
                                      _QuietTag(t, maxWidth: tagWidth),
                                    ],
                                  ],
                                );
                              },
                            ),
                            const SizedBox(height: Space.xxs),
                            Row(
                              children: [
                                // The address matters more than the group: on a
                                // narrow row it keeps most of the width.
                                Flexible(
                                  flex: 3,
                                  child: Text(
                                    p.displayAddress,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(fontSize: 12, color: cs.mutedForeground, fontFamily: monoFont),
                                  ),
                                ),
                                if (widget.showGroup case final group? when group.isNotEmpty) ...[
                                  const SizedBox(width: Space.md),
                                  Icon(LucideIcons.folder, size: 12, color: cs.mutedForeground),
                                  const SizedBox(width: Space.xs),
                                  Flexible(
                                    child: Text(
                                      group,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(fontSize: 12, color: cs.mutedForeground),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: Space.sm),
                    if (p.lastConnectedAt != null && !showActions)
                      Text(
                        formatRelative(p.lastConnectedAt!),
                        style: TextStyle(fontSize: 12, color: cs.mutedForeground),
                      ),
                    if (touch)
                      IconAction(
                        icon: LucideIcons.plug,
                        tooltip: 'Connect to ${p.name}',
                        color: AppTheme.accentText(context),
                        onPressed: () => connectProfile(context, ref, p),
                      )
                    else if (showActions) ...[
                      IconAction(
                        icon: LucideIcons.hardDrive,
                        tooltip: 'Browse files on ${p.name}',
                        onPressed: () => context.go('/sftp?profile=${p.id}'),
                      ),
                      IconAction(
                        icon: LucideIcons.pencil,
                        tooltip: 'Edit ${p.name}',
                        onPressed: () => editProfile(context, ref, p),
                      ),
                      const SizedBox(width: Space.xs),
                      PrimaryButton(
                        size: ButtonSize.small,
                        density: ButtonDensity.dense,
                        onPressed: () => connectProfile(context, ref, p),
                        child: const Text('Connect'),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A tag beside a connection's name: quiet text, so that the environment
/// pill stays the only coloured label in the row.
class _QuietTag extends StatelessWidget {
  const _QuietTag(this.tag, {required this.maxWidth});
  final String tag;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => ConstrainedBox(
    constraints: BoxConstraints(maxWidth: maxWidth),
    child: Text(
      '#$tag',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(fontSize: 12, color: Theme.of(context).colorScheme.mutedForeground),
    ),
  );
}

class _ShowMenuIntent extends Intent {
  const _ShowMenuIntent();
}
