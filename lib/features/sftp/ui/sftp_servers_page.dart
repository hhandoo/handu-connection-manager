import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/platform/platform_info.dart';
import '../../../core/utilities/format.dart';
import '../../../domain/entities/entities.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/layout.dart';
import '../../../shared/widgets/app_select.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/responsive.dart';
import '../../../shared/widgets/skeleton.dart';
import '../../launch/launch_links.dart';
import '../../launch/launch_request.dart';
import '../../ssh/ssh_connector.dart' show ConnectCancellation;
import '../../ssh/ui/connection_test.dart';
import 'sftp_editor.dart';
import 'sftp_page.dart' show sftpOpenServerProvider;

enum SftpServerFilter {
  all('All'),
  favorites('Favorites'),
  recent('Recent');

  const SftpServerFilter(this.label);
  final String label;
}

/// Saved SFTP servers: create, edit, test, open. Independent of SSH
/// connections; "Copy from SSH connection" only prefills a new record.
class SftpServersPage extends ConsumerStatefulWidget {
  const SftpServersPage({super.key});

  @override
  ConsumerState<SftpServersPage> createState() => _SftpServersPageState();
}

class _SftpServersPageState extends ConsumerState<SftpServersPage> {
  final _search = TextEditingController();
  SftpServerFilter _filter = SftpServerFilter.all;
  String? _groupId;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  List<SftpProfile> _visible(List<SftpProfile> all) {
    final q = _search.text.trim().toLowerCase();
    var list = all.where((s) {
      if (_groupId != null && s.groupId != _groupId) return false;
      if (_filter == SftpServerFilter.favorites && !s.favorite) return false;
      if (_filter == SftpServerFilter.recent && s.lastConnectedAt == null) return false;
      if (q.isEmpty) return true;
      return s.name.toLowerCase().contains(q) ||
          s.host.toLowerCase().contains(q) ||
          s.username.toLowerCase().contains(q) ||
          s.tags.any((t) => t.toLowerCase().contains(q));
    }).toList();
    if (_filter == SftpServerFilter.recent) {
      list.sort((a, b) => b.lastConnectedAt!.compareTo(a.lastConnectedAt!));
      list = list.take(20).toList();
    }
    return list;
  }

  Future<void> _copyFromSsh() async {
    final connections = ref.read(connectionsProvider).value ?? const <ConnectionProfile>[];
    if (connections.isEmpty) return showInfo(context, 'There are no saved SSH connections to copy from.');
    String? chosen;
    final ok = await showAppDialog<bool>(
      context,
      (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AppDialog(
          title: 'Copy from an SSH connection',
          icon: LucideIcons.copy,
          actions: [
            OutlineButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
            PrimaryButton(
              onPressed: chosen == null ? null : () => Navigator.of(ctx).pop(true),
              child: const Text('Next'),
            ),
          ],
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                'The host, user and sign-in settings are copied into a new SFTP server. The two are separate '
                'afterwards: changing or deleting one never changes the other.',
              ).small().muted(),
              const SizedBox(height: Space.md),
              AppSelect<String>(
                value: chosen,
                options: connections.map((c) => c.id).toList(),
                placeholder: 'Choose an SSH connection',
                label: (id) {
                  final c = connections.firstWhere((c) => c.id == id);
                  return '${c.name} (${c.displayAddress})';
                },
                onChanged: (v) => setLocal(() => chosen = v),
              ),
            ],
          ),
        ),
      ),
    );
    if (ok != true || chosen == null || !mounted) return;
    final source = connections.firstWhere((c) => c.id == chosen);
    await showSftpEditor(
      context,
      ref,
      template: SftpProfile.copiedFrom(source, id: const Uuid().v4(), now: DateTime.now()),
    );
  }

  @override
  Widget build(BuildContext context) {
    final async = ref.watch(sftpProfilesProvider);
    final all = async.value ?? const <SftpProfile>[];
    final groups = ref.watch(groupsProvider).value ?? const <ConnectionGroup>[];
    final tree = GroupTree(groups);
    final usedGroups = groups.where((g) => all.any((s) => s.groupId == g.id)).toList()
      ..sort((a, b) => tree.path(a.id).compareTo(tree.path(b.id)));
    final visible = _visible(all);
    final phone = Layout.isPhone(context);

    final filters = [
      for (final f in SftpServerFilter.values)
        Toggle(value: _filter == f, onChanged: (_) => setState(() => _filter = f), child: Text(f.label).small()),
    ];
    final toolbar = Padding(
      padding: EdgeInsets.fromLTRB(phone ? Space.lg : Space.xl, 0, phone ? Space.lg : Space.xl, Space.md),
      child: Wrap(
        spacing: Space.sm,
        runSpacing: Space.sm,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: phone ? double.infinity : 280,
            child: TextField(
              controller: _search,
              placeholder: const Text('Search name, host, user or tag'),
              features: const [InputFeature.leading(Icon(LucideIcons.search, size: 14))],
              onChanged: (_) => setState(() {}),
            ),
          ),
          // Joined while they fit; on a phone with large text the joined
          // group is wider than the screen, so the filters wrap apart.
          if (phone && MediaQuery.textScalerOf(context).scale(1) > 1.5)
            Wrap(spacing: Space.xs, runSpacing: Space.xs, children: filters)
          else
            ButtonGroup(children: filters),
          if (usedGroups.isNotEmpty)
            SizedBox(
              width: 200,
              child: AppSelect<String?>(
                value: _groupId,
                options: [null, ...usedGroups.map((g) => g.id)],
                label: (id) => id == null ? 'All groups' : tree.path(id),
                onChanged: (v) => setState(() => _groupId = v),
              ),
            ),
        ],
      ),
    );

    final body = switch (async) {
      AsyncError(:final error) => Padding(
        padding: const EdgeInsets.all(Space.xl),
        child: ErrorPanel(
          message: 'Could not read the saved SFTP connections.',
          hint: _hint(AppException.from(error)),
          onRetry: () => ref.invalidate(sftpProfilesProvider),
        ),
      ),
      _ when async.isLoading && all.isEmpty => const SkeletonList(),
      _ when all.isEmpty => EmptyState(
        icon: LucideIcons.hardDrive,
        title: 'No SFTP connections yet',
        message:
            'Save a server to browse and transfer files. You can start from the settings of an SSH connection; '
            'the two stay separate.',
        // Stacked, the same width and centred: side by side they don't fit
        // the empty state's width.
        action: IntrinsicWidth(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PrimaryButton(
                alignment: Alignment.center,
                leading: const Icon(LucideIcons.plus, size: 14),
                onPressed: () => showSftpEditor(context, ref, groupId: _groupId),
                child: const Text('New SFTP connection'),
              ),
              const SizedBox(height: Space.sm),
              OutlineButton(
                alignment: Alignment.center,
                onPressed: _copyFromSsh,
                child: const Text('Copy from SSH connection…'),
              ),
            ],
          ),
        ),
      ),
      _ when visible.isEmpty => const EmptyState(
        icon: LucideIcons.searchX,
        title: 'No SFTP connections match',
        message: 'Try another search or filter.',
      ),
      _ => ListView.builder(
        padding: EdgeInsets.fromLTRB(phone ? Space.lg : Space.xl, 0, phone ? Space.lg : Space.xl, Space.xl),
        itemCount: visible.length,
        itemBuilder: (context, i) => _ServerRow(server: visible[i], groupPath: _groupLabel(tree, visible[i])),
      ),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        PageHeader(
          title: 'SFTP connections',
          subtitle: 'Saved file servers, kept separate from SSH connections.',
          actions: [
            if (all.isNotEmpty) ...[
              OutlineButton(onPressed: _copyFromSsh, child: const Text('Copy from SSH…')),
              PrimaryButton(
                leading: const Icon(LucideIcons.plus, size: 14),
                onPressed: () => showSftpEditor(context, ref, groupId: _groupId),
                child: const Text('New SFTP connection'),
              ),
            ],
          ],
        ),
        if (all.isNotEmpty) toolbar,
        Expanded(child: body),
      ],
    );
  }

  /// The cause, redacted, and what to do about it when known.
  static String _hint(AppException e) => e.hint == null ? e.message : '${e.message} ${e.hint}';

  static String? _groupLabel(GroupTree tree, SftpProfile s) => s.groupId == null ? null : tree.path(s.groupId!);
}

List<MenuItem> sftpServerMenu(BuildContext context, WidgetRef ref, SftpProfile s) => [
  MenuButton(
    leading: const Icon(LucideIcons.folderOpen, size: 14),
    onPressed: (_) => context.go('/sftp?server=${s.id}'),
    child: const Text('Open'),
  ),
  MenuButton(
    leading: const Icon(LucideIcons.pencil, size: 14),
    onPressed: (_) => showSftpEditor(context, ref, existing: s),
    child: const Text('Edit…'),
  ),
  if (_tests[s.id] case final running?)
    MenuButton(
      leading: const Icon(LucideIcons.x, size: 14),
      onPressed: (_) => running.cancel(),
      child: const Text('Stop testing'),
    )
  else
    MenuButton(
      leading: const Icon(LucideIcons.plugZap, size: 14),
      onPressed: (_) => unawaited(_test(context, ref, s)),
      child: const Text('Test connection'),
    ),
  MenuButton(
    leading: const Icon(LucideIcons.copyPlus, size: 14),
    onPressed: (_) => showSftpEditor(
      context,
      ref,
      template: SftpProfile.fromJson({
        ...s.toJson(),
        'id': const Uuid().v4(),
        'name': '${s.name} (copy)',
        'favorite': false,
        'lastConnectedAt': null,
        'connectCount': 0,
      }),
    ),
    child: const Text('Duplicate…'),
  ),
  MenuButton(
    leading: Icon(s.favorite ? LucideIcons.starOff : LucideIcons.star, size: 14),
    onPressed: (_) => _setFavorite(context, ref, s),
    child: Text(s.favorite ? 'Remove from favorites' : 'Add to favorites'),
  ),
  if (!PlatformInfo.isAndroid && ref.read(settingsProvider).launchLinksCommandLine)
    MenuButton(
      leading: const Icon(LucideIcons.squareTerminal, size: 14),
      onPressed: (_) => copyText(context, launchCommandLine(s.id, kind: LaunchKind.sftp), 'Command line copied'),
      child: const Text('Copy command line'),
    ),
  if (ref.read(settingsProvider).launchLinksUrls && (PlatformInfo.isLinux || PlatformInfo.isWindows))
    MenuButton(
      leading: const Icon(LucideIcons.link, size: 14),
      onPressed: (_) => copyText(context, LaunchRequestParser.linkFor(LaunchKind.sftp, s.id), 'Launch link copied'),
      child: const Text('Copy launch link'),
    ),
  const MenuDivider(),
  MenuButton(
    leading: const Icon(LucideIcons.trash2, size: 14),
    onPressed: (_) => unawaited(_delete(context, ref, s)),
    child: const Text('Delete…'),
  ),
];

/// The connection tests running now, by SFTP connection id, so a second
/// request for the same one is not started alongside it.
final _tests = <String, ConnectCancellation>{};

Future<void> _test(BuildContext context, WidgetRef ref, SftpProfile s) async {
  if (_tests.containsKey(s.id)) return showInfo(context, 'Already testing ${s.name}…');
  final cancel = _tests[s.id] = ConnectCancellation();
  // Connecting can take until the timeout: say at once that it has started.
  showInfo(context, 'Testing ${s.name}…');
  final ConnectionTestResult? result;
  try {
    result = await guarded(context, () async {
      final target = await ref.read(targetResolverProvider).resolveSftp(s, ref.read(settingsProvider));
      return testConnection(ref, target, sftp: true, cancellation: cancel);
    });
  } finally {
    _tests.remove(s.id);
  }
  if (result == null || !context.mounted) return;
  if (result.error?.kind == FailureKind.cancelled) {
    showInfo(context, 'Stopped testing ${s.name}');
  } else if (result.ok) {
    showSuccess(context, '${s.name}: connected in ${formatLatency(result.latency!)}, SFTP available');
  } else {
    showError(context, result.error!, title: 'Could not connect to ${s.name}');
  }
}

Future<void> _delete(BuildContext context, WidgetRef ref, SftpProfile s) async {
  final ok = await confirmDialog(
    context,
    title: 'Delete "${s.name}"?',
    message:
        'The SFTP server is removed from this app. SSH connections, saved passwords and keys are not touched, '
        'and nothing changes on the server.',
    confirmLabel: 'Delete',
    destructive: true,
  );
  if (!ok || !context.mounted) return;
  // A failure is shown, not only logged: otherwise the server stays in the
  // list with no word why.
  await guarded(context, () async {
    await ref.read(sftpProfileRepositoryProvider).delete(s.id);
    await ref
        .read(activityRecorderProvider)
        .record(
          ActivityCategory.configuration,
          'sftp_server_deleted',
          outcome: ActivityOutcome.success,
          summary: 'Deleted the SFTP server "${s.name}"',
          target: s.address,
        );
  });
}

Future<void> _setFavorite(BuildContext context, WidgetRef ref, SftpProfile s) =>
    guarded(context, () => ref.read(sftpProfileRepositoryProvider).setFavorite(s.id, !s.favorite));

class _ServerRow extends ConsumerWidget {
  const _ServerRow({required this.server, this.groupPath});
  final SftpProfile server;
  final String? groupPath;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final s = server;
    final cs = Theme.of(context).colorScheme;
    final phone = Layout.isPhone(context);
    final open = ref.watch(sftpOpenServerProvider) == s.id;
    final opened = s.lastConnectedAt == null ? 'Never opened' : 'Opened ${formatRelative(s.lastConnectedAt!)}';
    return ContextMenu(
      items: sftpServerMenu(context, ref, s),
      child: GestureDetector(
        onDoubleTap: () => context.go('/sftp?server=${s.id}'),
        child: Container(
          // A minimum, not a fixed height: large text sizes grow the row.
          constraints: BoxConstraints(minHeight: phone ? 60 : 48),
          padding: const EdgeInsets.symmetric(horizontal: Space.xs, vertical: Space.xs),
          decoration: BoxDecoration(
            border: Border(bottom: BorderSide(color: cs.border)),
          ),
          child: Row(
            children: [
              IconAction(
                // A filled star for a favorite, an outline otherwise, so the
                // state does not rest on lightness. Quiet either way: the gold
                // is for the selection, and amber would read as it. The
                // outline is full-strength muted text, at least 3:1.
                icon: s.favorite ? RadixIcons.starFilled : LucideIcons.star,
                color: s.favorite ? cs.foreground : cs.mutedForeground,
                tooltip: s.favorite ? 'Remove from favorites' : 'Add to favorites',
                size: 14,
                onPressed: () => _setFavorite(context, ref, s),
              ),
              const SizedBox(width: Space.xs),
              StatusDot(
                color: open ? StatusColors.online : StatusColors.offline,
                size: 7,
                semanticLabel: open ? 'Open' : 'Not open',
              ),
              const SizedBox(width: Space.md),
              Expanded(
                flex: 3,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(s.name, maxLines: 1, overflow: TextOverflow.ellipsis).small().medium(),
                    Text(
                      s.address,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontFamily: monoFont, fontSize: 12, color: cs.mutedForeground),
                    ),
                    if (phone) Text(opened, maxLines: 1, overflow: TextOverflow.ellipsis).xSmall().muted(),
                  ],
                ),
              ),
              if (!phone) ...[
                const SizedBox(width: Space.md),
                Expanded(
                  flex: 2,
                  child: Text(groupPath ?? '', maxLines: 1, overflow: TextOverflow.ellipsis).xSmall().muted(),
                ),
                SizedBox(
                  width: 130,
                  child: Text(opened, maxLines: 1, overflow: TextOverflow.ellipsis).xSmall().muted(),
                ),
              ],
              OutlineButton(
                size: ButtonSize.small,
                density: ButtonDensity.compact,
                leading: const Icon(LucideIcons.folderOpen, size: 13),
                onPressed: () => context.go('/sftp?server=${s.id}'),
                child: Semantics(label: 'Open ${s.name}', excludeSemantics: true, child: const Text('Open')),
              ),
              MenuIconButton(items: () => sftpServerMenu(context, ref, s), tooltip: 'More actions for ${s.name}'),
            ],
          ),
        ),
      ),
    );
  }
}
