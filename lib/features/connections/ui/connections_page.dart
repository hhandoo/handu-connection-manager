import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:uuid/uuid.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/platform/platform_info.dart';
import '../../../app/configuration/app_identity.dart';
import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/utilities/format.dart';
import '../../../domain/entities/entities.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/widgets/app_select.dart';
import '../../../shared/layout.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/responsive.dart';
import '../../../shared/widgets/skeleton.dart';
import 'connection_actions.dart';
import 'connection_editor.dart';
import 'group_editor.dart';
import 'import_dialogs.dart';
import '../../cloud/ui/cloud_import_dialog.dart';

enum ConnectionFilter { all, favorites, recent, groups }

enum ConnectionSort {
  name('Name'),
  recent('Last connected'),
  mostUsed('Most used'),
  host('Host'),
  created('Date added');

  const ConnectionSort(this.label);
  final String label;
}

final _historyForProvider = FutureProvider.family<List<SessionHistoryEntry>, String>((ref, id) {
  ref.watch(recentHistoryProvider);
  return ref.watch(historyRepositoryProvider).forConnection(id, limit: 30);
});

class ConnectionsPage extends ConsumerStatefulWidget {
  const ConnectionsPage({super.key, required this.filter, this.groupId, this.selectId});
  final ConnectionFilter filter;
  final String? groupId;
  final String? selectId;

  @override
  ConsumerState<ConnectionsPage> createState() => _ConnectionsPageState();
}

class _ConnectionsPageState extends ConsumerState<ConnectionsPage> {
  final _search = TextEditingController();
  ConnectionSort _sort = ConnectionSort.name;
  String? _tag;
  EnvironmentTag? _env;
  late String? _groupId = widget.groupId;
  late String? _selected = widget.selectId;

  @override
  void didUpdateWidget(ConnectionsPage old) {
    super.didUpdateWidget(old);
    if (old.groupId != widget.groupId) _groupId = widget.groupId;
    if (old.filter != widget.filter) _selected = null;
    if (widget.selectId != null && old.selectId != widget.selectId) _selected = widget.selectId;
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String get _title => switch (widget.filter) {
    ConnectionFilter.all => 'SSH connections',
    ConnectionFilter.favorites => 'Favorites',
    ConnectionFilter.recent => 'Recent',
    ConnectionFilter.groups => 'Groups',
  };

  List<ConnectionProfile> _apply(List<ConnectionProfile> all, GroupTree tree) {
    Iterable<ConnectionProfile> list = all;
    switch (widget.filter) {
      case ConnectionFilter.favorites:
        list = list.where((c) => c.favorite);
      case ConnectionFilter.recent:
        list = list.where((c) => c.lastConnectedAt != null);
      case ConnectionFilter.groups || ConnectionFilter.all:
        if (_groupId != null) {
          final ids = {_groupId!, ...tree.descendants(_groupId!)};
          list = list.where((c) => c.groupId != null && ids.contains(c.groupId));
        }
    }
    if (_tag != null) list = list.where((c) => c.tags.contains(_tag));
    if (_env != null) list = list.where((c) => c.environment == _env);
    final q = _search.text.trim().toLowerCase();
    if (q.isNotEmpty) {
      list = list.where(
        (c) =>
            c.name.toLowerCase().contains(q) ||
            c.host.toLowerCase().contains(q) ||
            c.username.toLowerCase().contains(q) ||
            c.description.toLowerCase().contains(q) ||
            c.tags.any((t) => t.toLowerCase().contains(q)) ||
            tree.path(c.groupId).toLowerCase().contains(q),
      );
    }
    final sorted = list.toList();
    final sort = widget.filter == ConnectionFilter.recent ? ConnectionSort.recent : _sort;
    int byName(ConnectionProfile a, ConnectionProfile b) => a.name.toLowerCase().compareTo(b.name.toLowerCase());
    sorted.sort(switch (sort) {
      ConnectionSort.name => byName,
      ConnectionSort.recent => (a, b) => (b.lastConnectedAt ?? DateTime(0)).compareTo(a.lastConnectedAt ?? DateTime(0)),
      ConnectionSort.mostUsed => (a, b) => b.connectCount.compareTo(a.connectCount),
      ConnectionSort.host => (a, b) => a.host.compareTo(b.host),
      ConnectionSort.created => (a, b) => b.createdAt.compareTo(a.createdAt),
    });
    return sorted;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // As used: filters and details show what a group gives.
    final asyncConnections = ref.watch(effectiveConnectionsProvider);
    final groups = ref.watch(groupsProvider).value ?? const <ConnectionGroup>[];
    final history = ref.watch(recentHistoryProvider).value ?? const <SessionHistoryEntry>[];
    final tree = GroupTree(groups);
    final all = asyncConnections.value ?? const <ConnectionProfile>[];
    final list = _apply(all, tree);
    final tags = {for (final c in all) ...c.tags}.toList()..sort();
    final selected = all.where((c) => c.id == _selected).firstOrNull;
    final showTree = widget.filter == ConnectionFilter.groups || widget.filter == ConnectionFilter.all;

    final header = PageHeader(
      title: _title,
      subtitle: '${list.length} of ${all.length} connections',
      actions: [
        OutlineButton(
          size: ButtonSize.small,
          leading: const Icon(LucideIcons.download, size: 14),
          onPressed: () => _importMenu(context),
          child: const Text('Import'),
        ),
        OutlineButton(
          size: ButtonSize.small,
          leading: const Icon(LucideIcons.upload, size: 14),
          onPressed: () => showExportDialog(context, ref),
          child: const Text('Export'),
        ),
        PrimaryButton(
          size: ButtonSize.small,
          leading: const Icon(LucideIcons.plus, size: 14),
          onPressed: () => showConnectionEditor(context, ref, groupId: _groupId),
          child: const Text('New SSH connection'),
        ),
      ],
    );

    final search = TextField(
      controller: _search,
      placeholder: const Text('Search name, host, user, tag, group…'),
      features: const [InputFeature.leading(Icon(LucideIcons.search, size: 14))],
      onChanged: (_) => setState(() {}),
    );
    final filters = [
      if (tags.isNotEmpty) ...[
        SizedBox(
          width: 150,
          child: AppSelect<String?>(
            value: _tag,
            options: [null, ...tags],
            label: (t) => t == null ? 'All tags' : '#$t',
            onChanged: (v) => setState(() => _tag = v),
          ),
        ),
        const SizedBox(width: Space.sm),
      ],
      SizedBox(
        width: 170,
        child: AppSelect<EnvironmentTag?>(
          value: _env,
          options: [null, ...EnvironmentTag.values.where((e) => e != EnvironmentTag.none)],
          label: (e) => e == null ? 'All environments' : e.label,
          icon: (e) =>
              e == null ? const SizedBox(width: 7) : StatusDot(color: AppTheme.environmentColor(e.name), size: 7),
          onChanged: (v) => setState(() => _env = v),
        ),
      ),
      if (widget.filter != ConnectionFilter.recent) ...[
        const SizedBox(width: Space.sm),
        SizedBox(
          width: 150,
          child: AppSelect<ConnectionSort>(
            value: _sort,
            options: ConnectionSort.values,
            label: (s) => s.label,
            icon: (_) => const Icon(LucideIcons.arrowUpDown, size: 12),
            onChanged: (v) => setState(() => _sort = v ?? ConnectionSort.name),
          ),
        ),
      ],
    ];
    final phone = Layout.isPhone(context);
    // Below this the search field would be squeezed out by the filters.
    final toolbar = LayoutBuilder(
      builder: (context, constraints) => phone || constraints.maxWidth < 660
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.sm), child: search),
                SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.fromLTRB(Space.lg, 0, Space.lg, Space.sm),
                  child: Row(
                    children: [
                      if (phone && showTree) ...[
                        OutlineButton(
                          leading: const Icon(LucideIcons.folder, size: 14),
                          onPressed: () => _chooseGroup(context),
                          child: Text(_groupId == null ? 'All groups' : tree.path(_groupId)),
                        ),
                        const SizedBox(width: Space.sm),
                      ],
                      ...filters,
                    ],
                  ),
                ),
              ],
            )
          : Padding(
              padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, Space.sm),
              child: Row(
                children: [
                  Expanded(child: search),
                  const SizedBox(width: Space.sm),
                  ...filters,
                ],
              ),
            ),
    );

    Widget listView;
    // Errors first: while Riverpod retries a failed read the value is also
    // "loading", which would otherwise keep the skeleton up for half a minute.
    if (asyncConnections.hasError) {
      listView = Padding(
        padding: const EdgeInsets.all(Space.lg),
        // A plain headline; the cause goes through AppException, which redacts secrets.
        child: ErrorPanel(
          message: 'Could not read the connections.',
          hint: AppException.from(asyncConnections.error!).message,
          onRetry: () => ref.invalidate(connectionsProvider),
        ),
      );
    } else if (asyncConnections.isLoading && all.isEmpty) {
      listView = const SkeletonList();
    } else if (list.isEmpty) {
      listView = _emptyList(all.isEmpty, tree);
    } else {
      listView = ListView.builder(
        padding: const EdgeInsets.fromLTRB(Space.sm, 0, Space.sm, Space.lg),
        itemCount: list.length,
        itemBuilder: (context, i) {
          final p = list[i];
          return ConnectionRow(
            key: ValueKey(p.id),
            profile: p,
            selected: p.id == _selected,
            // Not when the list is that group already: the tree shows it.
            showGroup: p.groupId == null || p.groupId == _groupId ? null : tree.path(p.groupId),
            health: ConnectionHealth.fromHistory(history.where((h) => h.connectionId == p.id).toList()),
            onTap: () => setState(() => _selected = p.id),
          );
        },
      );
    }

    if (phone) {
      if (selected != null) {
        // The details take the whole page; "back" returns to the list.
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) setState(() => _selected = null);
          },
          child: _ConnectionDetails(profile: selected, tree: tree, onClose: () => setState(() => _selected = null)),
        );
      }
      final groupsOnly = widget.filter == ConnectionFilter.groups;
      if (groupsOnly && _groupId == null) {
        return _GroupTreePanel(
          groups: groups,
          connections: all,
          selected: null,
          onSelect: (id) => id == null ? context.go('/connections') : setState(() => _groupId = id),
        );
      }
      return PopScope(
        canPop: !groupsOnly,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) setState(() => _groupId = null);
        },
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            header,
            toolbar,
            Expanded(child: listView),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        header,
        Expanded(
          // Laid out by the room the page has, not the window: with a
          // connection open on a narrow page the tree steps aside so the list
          // keeps a usable width, and the details narrow down to a floor.
          child: LayoutBuilder(
            builder: (context, constraints) {
              final narrow = constraints.maxWidth < 900;
              final withTree = showTree && !(narrow && selected != null);
              final detailsWidth = (constraints.maxWidth * 0.35).clamp(280.0, 340.0);
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (withTree) ...[
                    SizedBox(
                      width: 230,
                      child: _GroupTreePanel(
                        groups: groups,
                        connections: all,
                        selected: _groupId,
                        onSelect: (id) => setState(() => _groupId = id),
                      ),
                    ),
                    Container(width: 1, color: theme.colorScheme.border),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        toolbar,
                        Expanded(child: listView),
                      ],
                    ),
                  ),
                  if (selected != null) ...[
                    Container(width: 1, color: theme.colorScheme.border),
                    SizedBox(
                      width: detailsWidth,
                      child: _ConnectionDetails(
                        profile: selected,
                        tree: tree,
                        onClose: () => setState(() => _selected = null),
                      ),
                    ),
                  ],
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  bool get _filtering => _search.text.trim().isNotEmpty || _tag != null || _env != null;

  void _clearFilters() => setState(() {
    _search.clear();
    _tag = null;
    _env = null;
  });

  /// What an empty list says, by why it is empty: no connections at all, a
  /// search or filter that leaves nothing, or a view with nothing in it yet.
  Widget _emptyList(bool none, GroupTree tree) {
    if (none) {
      return EmptyState(
        icon: LucideIcons.server,
        title: 'No connections yet',
        message: PlatformInfo.isAndroid
            ? 'Create a connection or import an SSH config file.'
            : 'Create a connection or import your ~/.ssh/config.',
        action: PrimaryButton(
          leading: const Icon(LucideIcons.plus, size: 14),
          onPressed: () => showConnectionEditor(context, ref),
          child: const Text('New SSH connection'),
        ),
      );
    }
    if (_filtering) {
      return EmptyState(
        icon: LucideIcons.searchX,
        title: 'Nothing matches',
        message: 'Try another search, or clear the filters.',
        action: OutlineButton(
          leading: const Icon(LucideIcons.x, size: 14),
          onPressed: _clearFilters,
          child: const Text('Clear filters'),
        ),
      );
    }
    switch (widget.filter) {
      case ConnectionFilter.favorites:
        return const EmptyState(
          icon: LucideIcons.star,
          title: 'No favorites yet',
          message: 'Add a connection to your favorites from its menu to see it here.',
        );
      case ConnectionFilter.recent:
        return const EmptyState(
          icon: LucideIcons.history,
          title: 'No recent connections',
          message: 'Connections you open appear here.',
        );
      case ConnectionFilter.all || ConnectionFilter.groups:
        return EmptyState(
          icon: LucideIcons.folderOpen,
          title: 'No connections in this group',
          message: 'Create one here, or choose "${tree.path(_groupId)}" as the group in a connection\'s editor.',
          action: PrimaryButton(
            leading: const Icon(LucideIcons.plus, size: 14),
            onPressed: () => showConnectionEditor(context, ref, groupId: _groupId),
            child: const Text('New connection here'),
          ),
        );
    }
  }

  /// The group tree in a dialog, for screens without room for a side list.
  Future<void> _chooseGroup(BuildContext context) => showAppDialog<void>(
    context,
    (ctx) => AppDialog(
      title: 'Groups',
      icon: LucideIcons.folder,
      child: SizedBox(
        height: 380,
        child: Consumer(
          builder: (_, ref, _) => _GroupTreePanel(
            groups: ref.watch(groupsProvider).value ?? const [],
            connections: ref.watch(connectionsProvider).value ?? const [],
            selected: _groupId,
            onSelect: (id) {
              setState(() => _groupId = id);
              Navigator.of(ctx).pop();
            },
          ),
        ),
      ),
    ),
  );

  Future<void> _importMenu(BuildContext context) async {
    final choice = await showAppDialog<int>(
      context,
      (ctx) => AppDialog(
        title: 'Import connections',
        icon: LucideIcons.download,
        width: 460,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _ImportChoice(
              icon: LucideIcons.fileCode,
              title: 'OpenSSH config',
              body:
                  'Hosts from ${PlatformInfo.isAndroid ? 'an OpenSSH config file' : '~/.ssh/config'} including Include files, ProxyJump and IdentityFile.',
              onTap: () => Navigator.of(ctx).pop(0),
            ),
            const SizedBox(height: Space.sm),
            _ImportChoice(
              icon: LucideIcons.database,
              title: '${AppIdentity.name} export',
              body: 'A JSON export from this app, encrypted or plain.',
              onTap: () => Navigator.of(ctx).pop(1),
            ),
            if (!PlatformInfo.isAndroid) ...[
              const SizedBox(height: Space.sm),
              _ImportChoice(
                icon: LucideIcons.cloudDownload,
                title: 'From a cloud CLI',
                body: 'Servers listed by the aws, doctl or az tool you are signed in to. No cloud keys are stored.',
                onTap: () => Navigator.of(ctx).pop(2),
              ),
            ],
          ],
        ),
      ),
    );
    if (!context.mounted) return;
    switch (choice) {
      case 0:
        await showSshConfigImport(context, ref);
      case 1:
        await importJsonExport(context, ref);
      case 2:
        await showCloudImport(context);
    }
  }
}

class _ImportChoice extends StatelessWidget {
  const _ImportChoice({required this.icon, required this.title, required this.body, required this.onTap});
  final IconData icon;
  final String title;
  final String body;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _Pressable(
      label: '$title. $body',
      onPressed: onTap,
      builder: (highlight) => Container(
        padding: const EdgeInsets.all(Space.md),
        decoration: BoxDecoration(
          color: highlight ? theme.colorScheme.muted.withValues(alpha: 0.45) : null,
          border: Border.all(color: theme.colorScheme.border),
          borderRadius: BorderRadius.circular(theme.radiusMd),
        ),
        child: Row(
          children: [
            Icon(icon, size: 18, color: AppTheme.accentText(context)),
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
            Icon(LucideIcons.chevronRight, size: 14, color: theme.colorScheme.mutedForeground),
          ],
        ),
      ),
    );
  }
}

/// Something pressed like a button that is drawn as a row: it takes focus
/// from the keyboard, shows it with the focus ring, and answers Enter and
/// Space as well as a tap.
class _Pressable extends StatefulWidget {
  const _Pressable({required this.label, required this.onPressed, required this.builder, this.selected});
  final String label;
  final VoidCallback onPressed;

  /// Draws the row; [highlight] is true while it is hovered.
  final Widget Function(bool highlight) builder;
  final bool? selected;

  @override
  State<_Pressable> createState() => _PressableState();
}

class _PressableState extends State<_Pressable> {
  bool _hover = false;
  bool _focused = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      button: true,
      selected: widget.selected,
      label: widget.label,
      child: FocusableActionDetector(
        mouseCursor: SystemMouseCursors.click,
        onShowHoverHighlight: (v) => setState(() => _hover = v),
        onShowFocusHighlight: (v) => setState(() => _focused = v),
        actions: {
          ActivateIntent: CallbackAction<ActivateIntent>(
            onInvoke: (_) {
              widget.onPressed();
              return null;
            },
          ),
        },
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          child: ExcludeSemantics(
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(theme.radiusMd),
                border: _focused ? Border.all(color: theme.colorScheme.ring, width: 2) : null,
              ),
              child: widget.builder(_hover),
            ),
          ),
        ),
      ),
    );
  }
}

// ------------------------------------------------------------ group tree

class _GroupTreePanel extends ConsumerWidget {
  const _GroupTreePanel({
    required this.groups,
    required this.connections,
    required this.selected,
    required this.onSelect,
  });
  final List<ConnectionGroup> groups;
  final List<ConnectionProfile> connections;
  final String? selected;
  final ValueChanged<String?> onSelect;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tree = GroupTree(groups);
    int countFor(String id) {
      final ids = {id, ...tree.descendants(id)};
      return connections.where((c) => c.groupId != null && ids.contains(c.groupId)).length;
    }

    final rows = <Widget>[];
    void addChildren(String? parent, int depth) {
      final children = groups.where((g) => g.parentId == parent).toList()
        ..sort(
          (a, b) => a.sortOrder != b.sortOrder
              ? a.sortOrder.compareTo(b.sortOrder)
              : a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
      for (final g in children) {
        rows.add(
          _GroupRow(
            group: g,
            depth: depth,
            count: countFor(g.id),
            selected: selected == g.id,
            onTap: () => onSelect(g.id),
            groups: groups,
          ),
        );
        if (depth < 12) addChildren(g.id, depth + 1);
      }
    }

    addChildren(null, 0);
    // Orphans (parent missing) are shown at the root so they stay reachable.
    for (final g in groups.where((g) => g.parentId != null && !groups.any((p) => p.id == g.parentId))) {
      rows.add(
        _GroupRow(
          group: g,
          depth: 0,
          count: countFor(g.id),
          selected: selected == g.id,
          onTap: () => onSelect(g.id),
          groups: groups,
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionLabel(
          'Groups',
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.xs, Space.xs),
          trailing: IconAction(
            icon: LucideIcons.folderPlus,
            tooltip: 'New group',
            onPressed: () => editGroup(context, ref, groups: groups, parentId: selected),
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: Space.sm),
            children: [
              _GroupRowBase(
                icon: LucideIcons.layers,
                label: 'All connections',
                count: connections.length,
                selected: selected == null,
                depth: 0,
                onTap: () => onSelect(null),
              ),
              ...rows,
              if (groups.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(Space.md),
                  child: Text(
                    'Add a group to sort your servers. Groups can be nested; '
                    '${Layout.isTouch(context) ? 'hold' : 'right-click'} one for more actions.',
                  ).xSmall().muted(),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

Future<void> editGroup(
  BuildContext context,
  WidgetRef ref, {
  required List<ConnectionGroup> groups,
  ConnectionGroup? existing,
  String? parentId,
}) async {
  final name = await promptText(
    context,
    title: existing == null ? 'New group' : 'Rename group',
    label: 'Name',
    initial: existing?.name ?? '',
    confirmLabel: existing == null ? 'Create group' : 'Rename',
  );
  if (name == null || name.trim().isEmpty || !context.mounted) return;
  final repo = ref.read(groupRepositoryProvider);
  await guarded(
    context,
    () => repo.upsert(
      existing?.copyWith(name: name.trim()) ??
          ConnectionGroup(id: const Uuid().v4(), name: name.trim(), parentId: parentId, sortOrder: groups.length),
    ),
  );
}

class _GroupRow extends ConsumerWidget {
  const _GroupRow({
    required this.group,
    required this.depth,
    required this.count,
    required this.selected,
    required this.onTap,
    required this.groups,
  });
  final ConnectionGroup group;
  final int depth;
  final int count;
  final bool selected;
  final VoidCallback onTap;
  final List<ConnectionGroup> groups;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tree = GroupTree(groups);
    final repo = ref.read(groupRepositoryProvider);
    return ContextMenu(
      items: [
        MenuButton(
          leading: const Icon(LucideIcons.plus, size: 14),
          onPressed: (_) => showConnectionEditor(context, ref, groupId: group.id),
          child: const Text('New connection here'),
        ),
        MenuButton(
          leading: const Icon(LucideIcons.folderPlus, size: 14),
          onPressed: (_) => editGroup(context, ref, groups: groups, parentId: group.id),
          child: const Text('New subgroup'),
        ),
        MenuButton(
          leading: const Icon(LucideIcons.pencil, size: 14),
          onPressed: (_) => editGroup(context, ref, groups: groups, existing: group),
          child: const Text('Rename…'),
        ),
        MenuButton(
          leading: const Icon(LucideIcons.folderCog, size: 14),
          onPressed: (_) => showGroupEditor(context, group),
          child: const Text('Group settings…'),
        ),
        MenuButton(
          leading: const Icon(LucideIcons.folderInput, size: 14),
          subMenu: [
            MenuButton(
              enabled: group.parentId != null,
              onPressed: (_) => guarded(
                context,
                () => repo.upsert(group.copyWith(parentId: () => null)),
                errorTitle: 'Could not move the group',
              ),
              child: const Text('Top level'),
            ),
            for (final target in groups.where((g) => g.id != group.id && !tree.wouldCycle(group.id, g.id)))
              MenuButton(
                onPressed: (_) => guarded(
                  context,
                  () => repo.upsert(group.copyWith(parentId: () => target.id)),
                  errorTitle: 'Could not move the group',
                ),
                child: Text(tree.path(target.id)),
              ),
          ],
          child: const Text('Move to'),
        ),
        const MenuDivider(),
        MenuButton(
          leading: const Icon(LucideIcons.trash2, size: 14),
          onPressed: (_) async {
            final keep = await showDeleteGroupDialog(context, group);
            if (keep != null && context.mounted) {
              await guarded(
                context,
                () => ref
                    .read(groupServiceProvider)
                    .deleteGroup(group.id, keepValues: keep, app: ref.read(settingsProvider)),
              );
            }
          },
          child: const Text('Delete group…'),
        ),
      ],
      child: _GroupRowBase(
        icon: selected ? LucideIcons.folderOpen : LucideIcons.folder,
        iconColor: group.color == null ? null : Color(group.color!),
        label: group.name,
        count: count,
        selected: selected,
        depth: depth,
        onTap: onTap,
      ),
    );
  }
}

class _GroupRowBase extends StatelessWidget {
  const _GroupRowBase({
    required this.icon,
    required this.label,
    required this.count,
    required this.selected,
    required this.depth,
    required this.onTap,
    this.iconColor,
  });
  final IconData icon;
  final Color? iconColor;
  final String label;
  final int count;
  final bool selected;
  final int depth;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return _Pressable(
      label: '$label, $count ${count == 1 ? 'connection' : 'connections'}',
      selected: selected,
      onPressed: onTap,
      builder: (hover) => Container(
        height: Layout.isTouch(context) ? 42 : 30,
        padding: EdgeInsets.only(left: Space.sm + depth * 14.0, right: Space.sm),
        decoration: BoxDecoration(
          color: selected ? cs.muted : (hover ? cs.muted.withValues(alpha: 0.45) : null),
          borderRadius: BorderRadius.circular(theme.radiusMd),
        ),
        child: Row(
          children: [
            Icon(icon, size: 14, color: iconColor ?? cs.mutedForeground),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 14, fontWeight: selected ? FontWeight.w500 : FontWeight.w400),
              ),
            ),
            const SizedBox(width: Space.sm),
            Text('$count', style: TextStyle(fontSize: 12, color: cs.mutedForeground)),
          ],
        ),
      ),
    );
  }
}

// --------------------------------------------------------------- details

class _ConnectionDetails extends ConsumerWidget {
  const _ConnectionDetails({required this.profile, required this.tree, required this.onClose});
  final ConnectionProfile profile;
  final GroupTree tree;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = profile;
    final keys = ref.watch(sshKeysProvider).value ?? const <SshKeyMetadata>[];
    final creds = ref.watch(credentialsProvider).value ?? const <CredentialMetadata>[];
    final all = ref.watch(effectiveConnectionsProvider).value ?? const <ConnectionProfile>[];
    final proxies = ref.watch(networkProxiesProvider).value ?? const <NetworkProxy>[];
    final proxy = proxies.where((x) => x.id == p.proxyId).firstOrNull;
    final forwards = (ref.watch(forwardRulesProvider).value ?? const <PortForwardRule>[])
        .where((f) => f.connectionId == p.id)
        .toList();
    final history = ref.watch(_historyForProvider(p.id)).value ?? const <SessionHistoryEntry>[];
    final health = ConnectionHealth.fromHistory(history);
    final key = keys.where((k) => k.id == p.keyId).firstOrNull;
    final cred = creds.where((c) => c.id == p.credentialId).firstOrNull;
    final jump = all.where((c) => c.id == p.jumpHostId).firstOrNull;

    Widget kv(String k, String v, {bool mono = false}) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 110, child: Text(k).xSmall().muted()),
          Expanded(
            child: SelectableText(v, style: TextStyle(fontSize: 12, fontFamily: mono ? monoFont : null)),
          ),
        ],
      ),
    );

    final cs = Theme.of(context).colorScheme;
    return ListView(
      padding: const EdgeInsets.all(Space.lg),
      children: [
        Row(
          children: [
            if (Layout.isPhone(context)) ...[
              IconAction(icon: LucideIcons.arrowLeft, tooltip: 'Back', onPressed: onClose),
              const SizedBox(width: Space.xs),
            ],
            // The server's environment, on the leading edge as in the list.
            EnvironmentRail(environment: p.environment, height: 40),
            const SizedBox(width: Space.sm + 2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  TitleWithPills(
                    title: Text(
                      p.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                    pills: [
                      if (p.environment != EnvironmentTag.none)
                        Pill(label: p.environment.label, color: AppTheme.environmentColor(p.environment.name)),
                    ],
                  ),
                  const SizedBox(height: Space.xxs),
                  Text(
                    p.displayAddress,
                    style: TextStyle(fontFamily: monoFont, fontSize: 12, color: cs.mutedForeground),
                  ),
                ],
              ),
            ),
            if (Layout.isPhone(context))
              MenuIconButton(items: () => connectionMenu(context, ref, p), tooltip: 'More actions for ${p.name}')
            else
              IconAction(icon: LucideIcons.x, tooltip: 'Close', onPressed: onClose),
          ],
        ),
        if (p.description.isNotEmpty) ...[const SizedBox(height: Space.md), Text(p.description).small()],
        const SizedBox(height: Space.lg),
        Row(
          children: [
            Expanded(
              child: PrimaryButton(
                leading: const Icon(LucideIcons.plug, size: 14),
                onPressed: () => connectProfile(context, ref, p),
                child: const Text('Connect'),
              ),
            ),
            const SizedBox(width: Space.sm),
            OutlineButton(onPressed: () => context.go('/sftp?profile=${p.id}'), child: const Text('Browse files')),
            const SizedBox(width: Space.xs),
            OutlineButton(onPressed: () => editProfile(context, ref, p), child: const Text('Edit')),
          ],
        ),
        _DetailSection(
          title: 'Health',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              kv('Attempts', '${health.attempts} (${health.failures} failed)'),
              kv('Last success', health.lastSuccess == null ? 'Never' : formatRelative(health.lastSuccess!)),
              if (health.lastFailure != null) kv('Last failure', formatRelative(health.lastFailure!)),
              if (health.lastError != null) kv('Last error', health.lastError!),
              if (health.averageLatencyMs != null) kv('Avg. handshake', '${health.averageLatencyMs} ms'),
            ],
          ),
        ),
        _DetailSection(
          title: 'Configuration',
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              kv('Group', p.groupId == null ? 'None' : tree.path(p.groupId)),
              kv('Auth', p.authMethod.label),
              if (p.authMethod == AuthMethod.publicKey)
                kv(
                  'Key',
                  key == null ? 'Missing. Edit the connection to choose a key.' : '${key.label} (${key.algorithm})',
                ),
              if (p.authMethod == AuthMethod.password)
                kv('Password', cred == null ? 'Asked when connecting' : 'Saved as ${cred.label}'),
              if (jump != null) kv('Jump host', jump.name),
              if (p.proxyJump.isNotEmpty) kv('ProxyJump', p.proxyJump, mono: true),
              kv('Timeout', '${p.connectTimeoutSeconds} s'),
              kv('Keep-alive', p.keepAliveSeconds == 0 ? 'Off' : '${p.keepAliveSeconds} s'),
              if (p.proxyId != null)
                kv('Proxy', proxy == null ? 'Missing. Edit the connection to choose one.' : proxy.name),
              kv('App commands', p.executionPolicy.label),
              if (p.agentForwarding != AgentForwarding.off) kv('Agent forwarding', p.agentForwarding.label),
              if (p.envVars.isNotEmpty) kv('Variables', p.envVars.map((v) => v.name).join(', '), mono: true),
              if (p.inheritedFields.isNotEmpty)
                kv(
                  'From its group',
                  [
                    for (final f in InheritableField.values)
                      if (p.inheritedFields.contains(f)) f.label,
                  ].join(', '),
                ),
              if (p.startupCommand.isNotEmpty) kv('Startup', p.startupCommand, mono: true),
              if (p.tags.isNotEmpty) kv('Tags', p.tags.map((t) => '#$t').join(' ')),
              for (final e in p.metadata.entries) kv(e.key, e.value),
              kv('Added', formatDateTime(p.createdAt)),
            ],
          ),
        ),
        if (forwards.isNotEmpty) ...[
          _DetailSection(
            title: 'Port forwarding',
            child: Column(children: [for (final f in forwards) kv(f.type.label, f.summary, mono: true)]),
          ),
        ],
        _DetailSection(
          title: 'History',
          child: history.isEmpty
              ? const Text('No sessions yet.').xSmall().muted()
              : Column(
                  children: [
                    for (final h in history.take(12))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            StatusDot(
                              size: 6,
                              color: switch (h.outcome) {
                                SessionOutcome.connected => StatusColors.online,
                                SessionOutcome.failed => StatusColors.error,
                                _ => StatusColors.offline,
                              },
                            ),
                            const SizedBox(width: Space.sm),
                            Expanded(
                              child: Text(
                                h.errorMessage ??
                                    (h.endedAt == null
                                        ? 'Connected'
                                        : 'Session ${formatDuration(h.endedAt!.difference(h.startedAt))}'),
                                overflow: TextOverflow.ellipsis,
                              ).xSmall(),
                            ),
                            Text(formatRelative(h.startedAt)).xSmall().muted(),
                          ],
                        ),
                      ),
                  ],
                ),
        ),
      ],
    );
  }
}

/// A part of the details: a quiet heading over a line, set off by space
/// rather than drawn in a box.
class _DetailSection extends StatelessWidget {
  const _DetailSection({required this.title, required this.child});
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.xl),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SectionLabel(title),
        const SizedBox(height: Space.xs),
        Container(height: 1, color: Theme.of(context).colorScheme.border),
        const SizedBox(height: Space.sm),
        child,
      ],
    ),
  );
}
