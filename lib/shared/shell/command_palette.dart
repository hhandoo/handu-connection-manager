import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../app/providers.dart';
import '../../app/router.dart';
import '../../app/theme/app_theme.dart';
import '../../core/platform/app_window.dart';
import '../../domain/entities/entities.dart';
import '../../features/endpoints/ui/endpoint_actions.dart'
    show openEndpointInTerminal, opensInTerminal, terminalBlockedReason;
import '../../features/ansible/ansible_providers.dart';
import '../../features/settings/ui/settings_page.dart' show SettingsSection;
import '../../features/snippets/multi_run/multi_run_dialog.dart';
import '../../features/snippets/snippet_runner.dart';
import '../../features/terminal/workspace_controller.dart';
import '../dialogs/app_dialogs.dart';
import '../layout.dart';
import '../widgets/common.dart';
import 'app_shortcuts.dart';

class PaletteEntry {
  const PaletteEntry({
    required this.title,
    required this.icon,
    required this.run,
    this.subtitle,
    this.detail,
    this.category = '',
    this.shortcut,
    this.keywords = '',
  });
  final String title;

  /// What one would type or copy: an address or a command, set in mono.
  final String? subtitle;

  /// A plain note after the subtitle (the protocol, a serial setting).
  final String? detail;
  final IconData icon;
  final String category;
  final String? shortcut;
  final String keywords;
  final FutureOr<void> Function() run;

  /// Subsequence match with a bonus for word starts and contiguous runs.
  int? score(String query) {
    if (query.isEmpty) return 0;
    final hay = '$title ${subtitle ?? ''} ${detail ?? ''} $keywords'.toLowerCase();
    final q = query.toLowerCase();
    if (hay.contains(q)) return 1000 - hay.indexOf(q);
    var score = 0;
    var hi = 0;
    var last = -2;
    for (final ch in q.split('')) {
      if (ch == ' ') continue;
      final i = hay.indexOf(ch, hi);
      if (i < 0) return null;
      score += i == last + 1 ? 8 : 1;
      if (i == 0 || hay[i - 1] == ' ') score += 5;
      last = i;
      hi = i + 1;
    }
    return score;
  }
}

Future<void> showCommandPalette(BuildContext context, WidgetRef ref) async {
  final keymap = ref.read(keymapProvider);
  final dispatcher = ref.read(commandDispatcherProvider);
  final router = GoRouter.of(context);
  final ws = ref.read(workspaceProvider.notifier);
  final connectionRepository = ref.read(connectionRepositoryProvider);
  final snippetRepository = ref.read(snippetRepositoryProvider);
  // From the database, not the live lists: those are loaded only once a page
  // showing them has been opened (a phone started on Settings).
  final connections = await connectionRepository.getAll();
  // Shown as used: an address with the user or port a group gives. Opened
  // from the stored record, which the workspace resolves itself.
  final shown = await ref.read(targetResolverProvider).effectiveProfiles(connections, ref.read(settingsProvider));
  final addresses = {for (final c in shown) c.id: c.displayAddress};
  final snippets = await snippetRepository.getAll();
  final lines = (await ref.read(endpointRepositoryProvider).getAll())
      .where((e) => opensInTerminal(e) && terminalBlockedReason(ref, e) == null)
      .toList();
  if (!context.mounted) return;

  // Commands that would do nothing now (no terminal open, no sidebar to
  // fold) are left out rather than listed and silent.
  final hasTerminal = ws.focusedSession != null;
  final sidebarToggles =
      !Layout.isPhone(context) && ref.read(settingsProvider).sidebarDensity != SidebarDensity.compact;
  bool available(AppCommand c) => c.isAvailable(
    hasTerminal: hasTerminal,
    desktopWindow: AppWindow.hasDesktopWindow,
    sidebarToggles: sidebarToggles,
  );

  final entries = <PaletteEntry>[
    for (final c in [
      ...connections,
    ]..sort((a, b) => (b.lastConnectedAt ?? DateTime(0)).compareTo(a.lastConnectedAt ?? DateTime(0))))
      PaletteEntry(
        title: c.name,
        subtitle: addresses[c.id] ?? c.displayAddress,
        icon: c.favorite ? LucideIcons.star : LucideIcons.server,
        category: 'Connect',
        keywords: '${c.tags.join(' ')} ${c.host} ssh connect',
        run: () => guarded(context, () => ws.openProfile(c)),
      ),
    for (final e in lines)
      PaletteEntry(
        title: e.name,
        subtitle: e.protocol == 'serial' ? e.host : '${e.host}:${e.effectivePort}',
        detail: e.protocol == 'serial' ? e.serial.summary : '${e.descriptor?.label ?? e.protocol}, not encrypted',
        icon: e.protocol == 'serial' ? LucideIcons.cable : LucideIcons.terminal,
        category: 'Connect',
        keywords: '${e.tags.join(' ')} ${e.host} ${e.protocol} connect',
        run: () => openEndpointInTerminal(context, ref, e),
      ),
    for (final c in AppCommand.values.where((c) => c != AppCommand.commandPalette && available(c)))
      PaletteEntry(
        title: c.label,
        icon: LucideIcons.command,
        category: 'Command',
        shortcut: keymap.labelFor(c),
        run: () => dispatcher.run(c),
      ),
    for (final d in AppDestination.values)
      if (d != AppDestination.ansible || ref.read(ansibleAvailableProvider))
        PaletteEntry(title: 'Go to ${d.label}', icon: d.icon, category: 'Navigate', run: () => router.go(d.path)),
    // Every settings section, one keystroke away without a pointer.
    for (final s in SettingsSection.values)
      PaletteEntry(
        title: 'Settings: ${s.label}',
        icon: s.icon,
        category: 'Navigate',
        keywords: 'preferences options',
        run: () => router.go('/settings?section=${s.name}'),
      ),
    for (final s in snippets)
      PaletteEntry(
        title: s.name,
        subtitle: s.command.split('\n').first,
        icon: LucideIcons.code,
        category: 'Snippet',
        keywords: '${s.folder} ${s.tags.join(' ')} snippet run',
        run: () => runSnippetInActiveTerminal(context, ref, s),
      ),
    for (final s in snippets)
      PaletteEntry(
        title: 'Run on several servers: ${s.name}',
        subtitle: s.command.split('\n').first,
        icon: LucideIcons.serverCog,
        category: 'Snippet',
        keywords: '${s.folder} ${s.tags.join(' ')} snippet multi run servers group broadcast',
        run: () => runSnippetOnServers(context, ref, s),
      ),
  ];

  final selected = await showAppDialog<PaletteEntry>(context, (ctx) => _PaletteView(entries: entries));
  if (selected != null) await selected.run();
}

class _PaletteView extends StatefulWidget {
  const _PaletteView({required this.entries});
  final List<PaletteEntry> entries;

  @override
  State<_PaletteView> createState() => _PaletteViewState();
}

class _PaletteViewState extends State<_PaletteView> {
  final _query = TextEditingController();
  final _scroll = ScrollController();
  int _index = 0;
  late List<PaletteEntry> _results = _filter('');

  static const _rowHeight = 40.0;

  @override
  void dispose() {
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  List<PaletteEntry> _filter(String q) {
    if (q.trim().isEmpty) {
      return [
        ...widget.entries.where((e) => e.category == 'Connect').take(6),
        ...widget.entries.where((e) => e.category == 'Command'),
        ...widget.entries.where((e) => e.category == 'Navigate'),
      ];
    }
    final scored = <(PaletteEntry, int)>[];
    for (final e in widget.entries) {
      final s = e.score(q.trim());
      if (s != null) scored.add((e, s));
    }
    scored.sort((a, b) => b.$2.compareTo(a.$2));
    return scored.take(60).map((e) => e.$1).toList();
  }

  void _move(int delta) {
    if (_results.isEmpty) return;
    setState(() => _index = (_index + delta).clamp(0, _results.length - 1));
    final offset = _index * _rowHeight;
    if (offset < _scroll.offset) {
      _scroll.jumpTo(offset);
    } else if (offset + _rowHeight > _scroll.offset + _scroll.position.viewportDimension) {
      _scroll.jumpTo(offset + _rowHeight - _scroll.position.viewportDimension);
    }
  }

  void _submit() {
    if (_results.isEmpty) return;
    Navigator.of(context).pop(_results[_index]);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Align(
      alignment: const Alignment(0, -0.55),
      child: Container(
        width: 620,
        constraints: const BoxConstraints(maxHeight: 460),
        decoration: BoxDecoration(
          color: cs.popover,
          borderRadius: BorderRadius.circular(theme.radiusXl),
          border: Border.all(color: cs.border),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.4), blurRadius: 40, offset: const Offset(0, 16)),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Focus(
              onKeyEvent: (_, e) {
                if (e is! KeyDownEvent && e is! KeyRepeatEvent) return KeyEventResult.ignored;
                if (e.logicalKey == LogicalKeyboardKey.arrowDown) {
                  _move(1);
                  return KeyEventResult.handled;
                }
                if (e.logicalKey == LogicalKeyboardKey.arrowUp) {
                  _move(-1);
                  return KeyEventResult.handled;
                }
                if (e.logicalKey == LogicalKeyboardKey.escape) {
                  Navigator.of(context).pop();
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              },
              child: Padding(
                padding: const EdgeInsets.all(Space.sm),
                child: TextField(
                  controller: _query,
                  autofocus: true,
                  placeholder: const Text('Type a command, connection or snippet…'),
                  features: const [InputFeature.leading(Icon(LucideIcons.search, size: 15))],
                  onChanged: (q) => setState(() {
                    _results = _filter(q);
                    _index = 0;
                  }),
                  onSubmitted: (_) => _submit(),
                ),
              ),
            ),
            Container(height: 1, color: cs.border),
            Flexible(
              child: _results.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.all(Space.xl),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text('No matches').small().medium(),
                          const SizedBox(height: Space.xs),
                          const Text('Try a connection name, a host or a command.').xSmall().muted(),
                        ],
                      ),
                    )
                  : ListView.builder(
                      controller: _scroll,
                      padding: const EdgeInsets.all(Space.xs),
                      itemExtent: _rowHeight,
                      itemCount: _results.length,
                      itemBuilder: (context, i) {
                        final e = _results[i];
                        final active = i == _index;
                        return MouseRegion(
                          cursor: SystemMouseCursors.click,
                          onHover: (_) {
                            if (_index != i) setState(() => _index = i);
                          },
                          child: GestureDetector(
                            onTap: () => Navigator.of(context).pop(e),
                            child: Container(
                              padding: const EdgeInsets.symmetric(horizontal: Space.md),
                              decoration: BoxDecoration(
                                color: active ? cs.muted : null,
                                borderRadius: BorderRadius.circular(theme.radiusMd),
                              ),
                              child: Row(
                                children: [
                                  // The accent marks the selected row only.
                                  Icon(
                                    e.icon,
                                    size: 15,
                                    color: active ? AppTheme.accentText(context) : cs.mutedForeground,
                                  ),
                                  const SizedBox(width: Space.md),
                                  Expanded(
                                    child: Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            e.title,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 14,
                                              color: cs.foreground,
                                              fontWeight: active ? FontWeight.w500 : FontWeight.w400,
                                            ),
                                          ),
                                        ),
                                        if (e.subtitle != null) ...[
                                          const SizedBox(width: Space.sm),
                                          Flexible(
                                            child: Text(
                                              e.subtitle!,
                                              overflow: TextOverflow.ellipsis,
                                              style: TextStyle(
                                                fontFamily: monoFont,
                                                fontSize: 12,
                                                color: cs.mutedForeground,
                                              ),
                                            ),
                                          ),
                                        ],
                                        if (e.detail != null) ...[
                                          const SizedBox(width: Space.sm),
                                          Flexible(
                                            child: Text(e.detail!, overflow: TextOverflow.ellipsis).xSmall().muted(),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                  if (e.shortcut != null && e.shortcut!.isNotEmpty) ...[
                                    KeyHint(e.shortcut!),
                                    const SizedBox(width: Space.sm),
                                  ],
                                  Text(e.category).xSmall().muted(),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
            ),
            // Key hints mean nothing on a touch screen.
            if (!Layout.isTouch(context))
              Container(
                padding: const EdgeInsets.symmetric(horizontal: Space.md, vertical: 6),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: cs.border)),
                ),
                // Read as one sentence: the key symbols mean little spoken.
                child: Semantics(
                  label: 'Arrow keys to move, Enter to run, Escape to close',
                  excludeSemantics: true,
                  child: Row(
                    children: [
                      const KeyHint('↑↓'),
                      const SizedBox(width: 4),
                      const Text('Move').xSmall().muted(),
                      const SizedBox(width: Space.md),
                      const KeyHint('↵'),
                      const SizedBox(width: 4),
                      const Text('Run').xSmall().muted(),
                      const SizedBox(width: Space.md),
                      const KeyHint('Esc'),
                      const SizedBox(width: 4),
                      const Text('Close').xSmall().muted(),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
