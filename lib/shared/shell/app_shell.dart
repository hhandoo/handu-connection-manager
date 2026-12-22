import 'dart:async';

import 'package:flutter/services.dart' show LogicalKeyboardKey, SystemNavigator, SystemUiOverlayStyle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../app/configuration/app_identity.dart';
import '../../app/providers.dart';
import '../../app/router.dart';
import '../../app/theme/app_theme.dart';
import '../../core/platform/android_bridge.dart';
import '../../core/platform/app_window.dart';
import '../../core/platform/platform_info.dart';
import '../../core/utilities/format.dart';
import '../../domain/entities/entities.dart';
import '../../domain/interfaces/secret_store.dart';
import '../../features/ansible/ansible_providers.dart';
import '../../features/connections/ui/connection_editor.dart';
import '../../features/connections/ui/quick_connect.dart';
import '../../features/settings/app_lock.dart';
import '../../features/terminal/session_origin.dart';
import '../../features/terminal/terminal_session.dart';
import '../../features/terminal/ui/terminal_key_bar.dart';
import '../../features/terminal/ui/terminal_workspace.dart';
import '../../features/terminal/workspace_controller.dart';
import '../../features/terminal/workspace_model.dart';
import '../dialogs/app_dialogs.dart';
import '../layout.dart';
import '../widgets/common.dart';
import '../../features/updates/update_ui.dart';
import '../widgets/responsive.dart';
import 'app_shortcuts.dart';
import 'command_palette.dart';
import 'window_frame.dart';

/// Window chrome: top bar, sidebar, content, status bar.
///
/// The terminal workspace is built once here and kept mounted (offstage
/// when another page is shown) so terminal views keep their state and
/// scroll position while the user navigates.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.location, required this.child});
  final String location;
  final Widget child;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  bool _sidebarCollapsed = false;
  bool _paletteOpen = false;
  bool _menuOpen = false;
  final _focus = FocusNode(debugLabel: 'shell');

  /// Keeps pages and terminals alive when the layout changes (rotation).
  final _contentKey = GlobalKey();
  final _menus = GlobalKey<MenuHostState>();

  bool get _onTerminal => widget.location == '/terminal';

  /// True while the sidebar slides open or shut. The terminals keep their
  /// size meanwhile and re-wrap their lines once it stops, instead of on
  /// every frame of the slide.
  bool _sidebarSliding = false;
  bool? _wasCollapsed;
  Timer? _slideEnd;

  @override
  void initState() {
    super.initState();
    ref.read(commandDispatcherProvider).handler = _run;
  }

  @override
  void dispose() {
    _slideEnd?.cancel();
    _focus.dispose();
    super.dispose();
  }

  void _go(String path) {
    if (_menuOpen) setState(() => _menuOpen = false);
    context.go(path);
  }

  /// The Android back button or gesture. Pages handle their own levels
  /// first (details, settings sections); this is what remains.
  void _onBack() {
    // The menu closes itself.
    if (_menus.currentState?.isOpen ?? false) return;
    if (ref.read(appLockProvider).locked) {
      unawaited(AndroidBridge.moveToBackground());
    } else if (_menuOpen) {
      setState(() => _menuOpen = false);
    } else if (widget.location != AppDestination.dashboard.path) {
      _go(AppDestination.dashboard.path);
    } else if (ref.read(workspaceProvider).tabs.isNotEmpty || ref.read(connectionManagerProvider).active.isNotEmpty) {
      // Closing the app would end the open connections.
      unawaited(AndroidBridge.moveToBackground());
    } else {
      unawaited(SystemNavigator.pop());
    }
  }

  Future<void> _run(AppCommand command) async {
    final ws = ref.read(workspaceProvider.notifier);
    final view = ref.read(terminalViewStateProvider.notifier);
    switch (command) {
      case AppCommand.commandPalette:
        if (_paletteOpen) return;
        _paletteOpen = true;
        // Always reset, or a failed read would keep the palette shut for good.
        try {
          await showCommandPalette(context, ref);
        } catch (e) {
          if (mounted) showError(context, e, title: 'Could not open the command palette');
        } finally {
          _paletteOpen = false;
        }
      case AppCommand.quickConnect:
        await showQuickConnectDialog(context, ref);
      case AppCommand.newConnection:
        await showConnectionEditor(context, ref);
      case AppCommand.duplicateTab:
        ws.duplicateFocused();
      case AppCommand.closePane:
        ws.closeFocused();
      case AppCommand.splitRight:
        ws.splitFocused(SplitAxis.horizontal);
      case AppCommand.splitDown:
        ws.splitFocused(SplitAxis.vertical);
      case AppCommand.nextTab:
        ws.cycleTab();
      case AppCommand.previousTab:
        ws.cycleTab(forward: false);
      case AppCommand.nextPane:
        ws.focusNeighbour();
      case AppCommand.previousPane:
        ws.focusNeighbour(forward: false);
      case AppCommand.find:
        final s = ws.focusedSession;
        if (s != null) view.toggleFind(s.id);
      case AppCommand.zoomIn:
        view.zoom(1);
      case AppCommand.zoomOut:
        view.zoom(-1);
      case AppCommand.zoomReset:
        view.zoom(0, reset: true);
      case AppCommand.clearTerminal:
        ws.focusedSession?.clear();
      case AppCommand.reconnect:
        unawaited(ws.focusedSession?.reconnect());
      case AppCommand.toggleFullscreen:
        await AppWindow.toggleFullScreen();
      case AppCommand.toggleSidebar:
        setState(() => _sidebarCollapsed = !_sidebarCollapsed);
      case AppCommand.lockApp:
        // The palette offers this before a passphrase exists; doing nothing
        // then would look broken.
        if (!ref.read(settingsProvider).appLockEnabled) {
          showInfo(context, 'To lock the app, first set an app passphrase in Security settings.');
          _go('/settings?section=security');
        } else {
          ref.read(appLockProvider.notifier).lock();
        }
      case AppCommand.openSettings:
        _go(AppDestination.settings.path);
    }
    if (command.index >= AppCommand.duplicateTab.index &&
        command.index <= AppCommand.previousPane.index &&
        !_onTerminal) {
      if (ref.read(workspaceProvider).tabs.isNotEmpty) _go(AppDestination.terminal.path);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Navigate to the workspace whenever a new tab is opened elsewhere.
    ref.listen<int>(workspaceProvider.select((s) => s.tabs.length), (prev, next) {
      if (next > (prev ?? 0) && !_onTerminal) _go(AppDestination.terminal.path);
      if (next == 0 && _onTerminal) _go(AppDestination.dashboard.path);
    });
    final compact = ref.watch(settingsProvider.select((s) => s.sidebarDensity == SidebarDensity.compact));
    final collapsed = _sidebarCollapsed || compact;
    if (_wasCollapsed != null && _wasCollapsed != collapsed) {
      _sidebarSliding = true;
      _slideEnd?.cancel();
      _slideEnd = Timer(Sidebar.slide + const Duration(milliseconds: 20), () {
        if (mounted) setState(() => _sidebarSliding = false);
      });
    }
    _wasCollapsed = collapsed;
    final content = Stack(
      key: _contentKey,
      fit: StackFit.expand,
      children: [
        Offstage(
          offstage: !_onTerminal,
          // The same instance while nothing it depends on changes, so the
          // shell rebuilding (a page change, a window resize) rebuilds no
          // terminal.
          child: switch ((_onTerminal, _sidebarSliding)) {
            (true, false) => const TerminalWorkspace(),
            (true, true) => const TerminalWorkspace(holdSize: true),
            (false, false) => const TerminalWorkspace(active: false),
            (false, true) => const TerminalWorkspace(active: false, holdSize: true),
          },
        ),
        // Stays in place behind the terminals: the router asks this navigator
        // first when Back is pressed, and without it Android closes the app.
        Offstage(
          offstage: _onTerminal,
          child: ExcludeFocus(excluding: _onTerminal, child: widget.child),
        ),
      ],
    );

    final dark = theme.brightness == Brightness.dark;
    return PopScope(
      canPop: !PlatformInfo.isAndroid,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _onBack();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: (dark ? SystemUiOverlayStyle.light : SystemUiOverlayStyle.dark).copyWith(
          systemNavigationBarColor: const Color(0x00000000),
          systemNavigationBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        ),
        child: MenuHost(
          key: _menus,
          child: Focus(
            focusNode: _focus,
            autofocus: true,
            onKeyEvent: (_, event) => handleGlobalKey(ref, event),
            child: ColoredBox(
              color: theme.colorScheme.card,
              child: _BelowSystemBars(
                child: ColoredBox(
                  color: theme.colorScheme.background,
                  child: Layout.isPhone(context)
                      ? _phone(context, content)
                      : _desktop(context, content, collapsed: collapsed),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _desktop(BuildContext context, Widget content, {required bool collapsed}) => Column(
    children: [
      TopBar(location: widget.location, onNavigate: _go),
      const UpdateBanner(),
      Expanded(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Sidebar(location: widget.location, collapsed: collapsed, onNavigate: _go),
            Container(width: 1, color: Theme.of(context).colorScheme.border),
            Expanded(child: content),
          ],
        ),
      ),
      if (_onTerminal && Layout.isTouch(context)) const TerminalKeyBar(),
      const StatusBar(),
    ],
  );

  Widget _phone(BuildContext context, Widget content) {
    final theme = Theme.of(context);
    final hasTabs = ref.watch(workspaceProvider.select((s) => s.tabs.isNotEmpty));
    return Stack(
      fit: StackFit.expand,
      children: [
        Column(
          children: [
            PhoneTopBar(
              showTabs: _onTerminal && hasTabs,
              onNavigate: _go,
              onMenu: () => setState(() => _menuOpen = !_menuOpen),
            ),
            const UpdateBanner(),
            Expanded(child: content),
            if (_onTerminal && hasTabs) const TerminalKeyBar(),
            // The keyboard needs the room more than the navigation does.
            if (MediaQuery.viewInsetsOf(context).bottom == 0) PhoneNavBar(location: widget.location, onNavigate: _go),
          ],
        ),
        if (_menuOpen) ...[
          GestureDetector(
            onTap: () => setState(() => _menuOpen = false),
            child: ColoredBox(color: Colors.black.withValues(alpha: 0.5)),
          ),
          // A drawer that slides in from the left, under the hamburger.
          Align(
            alignment: Alignment.centerLeft,
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: -1, end: 0),
              duration: Motion.duration(context, const Duration(milliseconds: 180)),
              curve: Curves.easeOutCubic,
              builder: (context, t, child) => FractionalTranslation(translation: Offset(t, 0), child: child),
              child: GestureDetector(
                // Swiping the drawer back to the left closes it.
                onHorizontalDragEnd: (d) {
                  if ((d.primaryVelocity ?? 0) < -200) setState(() => _menuOpen = false);
                },
                child: Container(
                  width: Chrome.sidebarWidth,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.card,
                    border: Border(right: BorderSide(color: theme.colorScheme.border)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // The app's name at the head of the drawer, where the
                      // bar it covers showed it.
                      Container(
                        height: 48,
                        padding: const EdgeInsets.symmetric(horizontal: Space.md),
                        decoration: BoxDecoration(
                          border: Border(bottom: BorderSide(color: theme.colorScheme.border)),
                        ),
                        child: const Row(
                          children: [
                            _AppMark(),
                            SizedBox(width: Space.sm),
                            Expanded(child: AppTitle()),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Sidebar(location: widget.location, collapsed: false, onNavigate: _go),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Keeps the app clear of the status bar, the camera cutout, the gesture
/// bar and the on-screen keyboard. Does nothing on a desktop.
class _BelowSystemBars extends StatelessWidget {
  const _BelowSystemBars({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) {
    final media = MediaQuery.of(context);
    final keyboard = media.viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.fromLTRB(
        media.viewPadding.left,
        media.viewPadding.top,
        media.viewPadding.right,
        keyboard > media.viewPadding.bottom ? keyboard : media.viewPadding.bottom,
      ),
      // Already accounted for; nothing below may add it again.
      child: MediaQuery(
        data: media.copyWith(padding: EdgeInsets.zero, viewPadding: EdgeInsets.zero, viewInsets: EdgeInsets.zero),
        child: child,
      ),
    );
  }
}

// ------------------------------------------------------------------ phone

/// The menu button, then the app name or terminal tabs, with search and
/// quick connect.
class PhoneTopBar extends ConsumerWidget {
  const PhoneTopBar({super.key, required this.showTabs, required this.onNavigate, required this.onMenu});
  final bool showTabs;
  final ValueChanged<String> onNavigate;

  /// Opens or shuts the menu drawer.
  final VoidCallback onMenu;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final dispatcher = ref.read(commandDispatcherProvider);
    final storage = ref.watch(secretStoreStatusProvider);
    // Named as in the command palette and the desktop toolbar.
    MenuButton command(IconData icon, AppCommand c, {String? label}) =>
        MenuButton(leading: Icon(icon, size: 16), onPressed: (_) => dispatcher.run(c), child: Text(label ?? c.label));
    return Container(
      height: 48,
      padding: const EdgeInsets.only(left: Space.xs, right: Space.xs),
      decoration: BoxDecoration(
        color: theme.colorScheme.card,
        border: Border(bottom: BorderSide(color: theme.colorScheme.border)),
      ),
      child: Row(
        children: [
          IconAction(icon: LucideIcons.menu, tooltip: 'Menu', onPressed: onMenu),
          if (showTabs)
            Expanded(child: WorkspaceTabStrip(onActivate: () => onNavigate(AppDestination.terminal.path)))
          else ...[
            const SizedBox(width: Space.xs),
            const _AppMark(),
            const SizedBox(width: Space.sm),
            const Expanded(child: AppTitle()),
          ],
          if (storage.state != SecretStoreState.available)
            IconAction(
              icon: LucideIcons.triangleAlert,
              color: AppTheme.destructiveText(context),
              tooltip: 'Passwords cannot be saved',
              onPressed: () => onNavigate('/settings?section=security'),
            ),
          if (!showTabs)
            IconAction(
              icon: LucideIcons.search,
              tooltip: 'Search or run a command',
              onPressed: () => dispatcher.run(AppCommand.commandPalette),
            ),
          IconAction(
            icon: LucideIcons.zap,
            tooltip: 'Quick connect',
            onPressed: () => dispatcher.run(AppCommand.quickConnect),
          ),
          if (showTabs)
            MenuIconButton(
              items: () => [
                command(LucideIcons.search, AppCommand.commandPalette, label: 'Search or run a command'),
                command(LucideIcons.textSearch, AppCommand.find),
                command(LucideIcons.zoomIn, AppCommand.zoomIn),
                command(LucideIcons.zoomOut, AppCommand.zoomOut),
                const MenuDivider(),
                command(LucideIcons.copy, AppCommand.duplicateTab),
                command(LucideIcons.rows2, AppCommand.splitDown),
                command(LucideIcons.eraser, AppCommand.clearTerminal),
                command(LucideIcons.refreshCw, AppCommand.reconnect),
                const MenuDivider(),
                command(LucideIcons.x, AppCommand.closePane),
              ],
            ),
          const WindowButtonsSpace(leading: false),
        ],
      ),
    );
  }
}

/// The destinations used most; the menu drawer holds all of them.
class PhoneNavBar extends ConsumerWidget {
  const PhoneNavBar({super.key, required this.location, required this.onNavigate});
  final String location;
  final ValueChanged<String> onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final tabs = ref.watch(workspaceProvider.select((s) => s.tabs.length));
    final transfers = ref.watch(transferQueueProvider.select((q) => q.activeCount));
    final current = AppDestination.fromLocation(location);

    Widget item(String label, IconData icon, {required bool selected, required VoidCallback onTap, int badge = 0}) {
      final color = selected ? AppTheme.accentText(context) : cs.mutedForeground;
      return Expanded(
        // A button that a hardware keyboard reaches with Tab and activates
        // with Enter or Space, with a focus ring.
        child: PressableRow(
          label: badge > 0 ? '$label, $badge' : label,
          selected: selected,
          onPressed: onTap,
          builder: (context, _) => Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 20, color: color),
                  if (badge > 0) ...[
                    const SizedBox(width: 3),
                    Text(
                      '$badge',
                      style: TextStyle(
                        fontSize: TypeScale.chip,
                        color: StatusColors.text(StatusColors.online, theme.brightness),
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 3),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(fontSize: 12, color: color),
              ),
            ],
          ),
        ),
      );
    }

    Widget destination(AppDestination d, String label, {int badge = 0}) =>
        item(label, d.icon, selected: d == current, badge: badge, onTap: () => onNavigate(d.path));

    return Container(
      height: 56,
      decoration: BoxDecoration(
        color: cs.card,
        border: Border(top: BorderSide(color: cs.border)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Short forms of the page titles, so both bars name a page alike.
          destination(AppDestination.dashboard, 'Overview'),
          destination(AppDestination.connections, 'Connections'),
          destination(AppDestination.terminal, 'Terminals', badge: tabs),
          destination(AppDestination.sftp, 'Files', badge: transfers),
        ],
      ),
    );
  }
}

/// The app's name with its version beside it, as in the title bar.
class AppTitle extends ConsumerWidget {
  const AppTitle({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final version = ref.watch(startupInfoProvider.select((i) => i.version));
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: const Text(AppIdentity.name, maxLines: 1, overflow: TextOverflow.ellipsis).small().semiBold()),
        if (version.isNotEmpty) ...[const SizedBox(width: Space.xs), Text('v$version', maxLines: 1).xSmall().muted()],
      ],
    );
  }
}

/// The logo next to the app name.
class _AppMark extends StatelessWidget {
  const _AppMark();

  @override
  Widget build(BuildContext context) =>
      Image.asset('assets/branding/app_mark.png', width: 24, height: 24, filterQuality: FilterQuality.medium);
}

// ---------------------------------------------------------------- sidebar

class Sidebar extends ConsumerWidget {
  const Sidebar({super.key, required this.location, required this.collapsed, required this.onNavigate});
  final String location;
  final bool collapsed;

  /// How long opening or shutting takes.
  static const slide = Duration(milliseconds: 160);
  final ValueChanged<String> onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final current = AppDestination.fromLocation(location);
    final connections = ref.watch(connectionsProvider).value ?? const [];
    final groups = ref.watch(groupsProvider).value ?? const [];
    final keys = ref.watch(sshKeysProvider).value ?? const [];
    final creds = ref.watch(credentialsProvider).value ?? const [];
    final hosts = ref.watch(knownHostsProvider).value ?? const [];
    final snippets = ref.watch(snippetsProvider).value ?? const [];
    final endpoints = ref.watch(endpointsProvider).value ?? const [];
    final tabs = ref.watch(workspaceProvider.select((s) => s.tabs.length));
    final forwards = ref.watch(forwardingServiceProvider.select((f) => f.activeCount));
    final transfers = ref.watch(transferQueueProvider.select((q) => q.activeCount));
    final folded = ref.watch(settingsProvider.select((s) => s.collapsedNavSections));

    int? count(AppDestination d) => switch (d) {
      AppDestination.connections => connections.length,
      AppDestination.favorites => connections.where((c) => c.favorite).length,
      AppDestination.groups => groups.length,
      AppDestination.endpoints => endpoints.length,
      AppDestination.terminal => tabs,
      AppDestination.keys => keys.length,
      AppDestination.credentials => creds.length,
      AppDestination.knownHosts => hosts.length,
      AppDestination.snippets => snippets.length,
      AppDestination.forwarding => forwards,
      AppDestination.sftp => transfers,
      _ => null,
    };

    // Live work: open terminals, forwards and transfers.
    bool live(AppDestination d) =>
        (d == AppDestination.forwarding || d == AppDestination.sftp || d == AppDestination.terminal) &&
        (count(d) ?? 0) > 0;

    Widget item(AppDestination d) {
      final selected = d == current;
      final n = count(d);
      final highlight = live(d);
      final tile = _SidebarTile(
        icon: d.icon,
        label: d.label,
        selected: selected,
        collapsed: collapsed,
        badge: n == null || n == 0 ? null : '$n',
        badgeHighlight: highlight,
        onTap: () => onNavigate(d.path),
      );
      if (!collapsed) return tile;
      return Tooltip(
        tooltip: (_) => TooltipContainer(child: Text(d.label)),
        child: tile,
      );
    }

    void toggle(NavSection section) => ref.read(settingsProvider.notifier).update((s) {
      final next = {...s.collapsedNavSections};
      if (!next.remove(section.name)) next.add(section.name);
      return s.copyWith(collapsedNavSections: next);
    });

    // Ansible is offered only where ansible-playbook is found.
    final ansible = ref.watch(ansibleAvailableProvider);
    bool shown(AppDestination d) => d != AppDestination.ansible || ansible;

    List<Widget> section(NavSection s) {
      final label = s.label;
      if (label == null) {
        return [
          if (s == NavSection.app) const SizedBox(height: Space.md),
          for (final d in s.destinations)
            if (shown(d)) item(d),
        ];
      }
      // With icons only there is no heading to unfold a section with, so
      // every destination stays visible.
      if (collapsed) {
        return [
          const SizedBox(height: Space.md),
          for (final d in s.destinations)
            if (shown(d)) item(d),
        ];
      }
      final isFolded = folded.contains(s.name);
      return [
        _SectionHeading(
          label: label,
          expanded: !isFolded,
          live: s.destinations.where(live).fold(0, (sum, d) => sum + (count(d) ?? 0)),
          onToggle: () => toggle(s),
        ),
        // A folded section still shows the page that is open.
        for (final d in s.destinations)
          if (shown(d) && (!isFolded || d == current)) item(d),
      ];
    }

    return AnimatedContainer(
      duration: Motion.duration(context, slide),
      width: collapsed ? Chrome.sidebarCompactWidth : Chrome.sidebarWidth,
      color: theme.colorScheme.card,
      child: ListView(
        padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: Space.sm),
        children: [for (final s in NavSection.values) ...section(s)],
      ),
    );
  }
}

/// A section heading in the sidebar; activating it folds or unfolds the
/// section. A folded section shows how much live work it hides.
class _SectionHeading extends StatefulWidget {
  const _SectionHeading({required this.label, required this.expanded, required this.live, required this.onToggle});
  final String label;
  final bool expanded;
  final int live;
  final VoidCallback onToggle;

  @override
  State<_SectionHeading> createState() => _SectionHeadingState();
}

class _SectionHeadingState extends State<_SectionHeading> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final color = _hover ? cs.foreground : cs.mutedForeground;
    final hidden = !widget.expanded && widget.live > 0;
    return Semantics(
      button: true,
      expanded: widget.expanded,
      label: hidden ? '${widget.label}, ${widget.live} active' : widget.label,
      child: Clickable(
        onPressed: widget.onToggle,
        onHover: (v) => setState(() => _hover = v),
        mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.click),
        // Only the text is left out: the tap and focus stay with the button.
        child: ExcludeSemantics(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(Space.md, Space.lg, Space.sm, Space.xs),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: color),
                  ),
                ),
                if (hidden) ...[
                  Text(
                    '${widget.live}',
                    style: TextStyle(
                      fontSize: 12,
                      color: StatusColors.text(StatusColors.online, Theme.of(context).brightness),
                    ),
                  ),
                  const SizedBox(width: Space.xs),
                ],
                Icon(widget.expanded ? LucideIcons.chevronDown : LucideIcons.chevronRight, size: 12, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SidebarTile extends StatefulWidget {
  const _SidebarTile({
    required this.icon,
    required this.label,
    required this.selected,
    required this.collapsed,
    required this.onTap,
    this.badge,
    this.badgeHighlight = false,
  });
  final IconData icon;
  final String label;
  final bool selected;
  final bool collapsed;
  final VoidCallback onTap;
  final String? badge;
  final bool badgeHighlight;

  @override
  State<_SidebarTile> createState() => _SidebarTileState();
}

class _SidebarTileState extends State<_SidebarTile> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final fg = widget.selected ? cs.foreground : cs.mutedForeground;
    // Focusable, so the pages can be reached with Tab and Enter; with icons
    // only, the label is the name a screen reader gives.
    return Semantics(
      container: true,
      button: true,
      selected: widget.selected,
      label: widget.badge == null ? widget.label : '${widget.label}, ${widget.badge}',
      child: Clickable(
        onPressed: widget.onTap,
        onHover: (v) => setState(() => _hover = v),
        mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.click),
        // Only the text is left out: the tap and focus stay with the button.
        child: ExcludeSemantics(
          child: Container(
            // A minimum, not a fixed height: large text sizes grow the row.
            constraints: BoxConstraints(minHeight: Layout.isTouch(context) ? 42 : 30),
            margin: const EdgeInsets.only(bottom: 1),
            decoration: BoxDecoration(
              color: widget.selected ? cs.muted : (_hover ? cs.muted.withValues(alpha: 0.5) : null),
              borderRadius: BorderRadius.circular(theme.radiusMd),
            ),
            child: Stack(
              alignment: AlignmentDirectional.centerStart,
              children: [
                // Not positioned, so the row's text sets the height.
                Padding(
                  padding: EdgeInsets.symmetric(horizontal: widget.collapsed ? 0 : Space.sm, vertical: 2),
                  child: Row(
                    mainAxisAlignment: widget.collapsed ? MainAxisAlignment.center : MainAxisAlignment.start,
                    children: [
                      Icon(widget.icon, size: 15, color: widget.selected ? AppTheme.accentText(context) : fg),
                      if (!widget.collapsed) ...[
                        const SizedBox(width: Space.sm + 2),
                        Expanded(
                          child: Text(
                            widget.label,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 14,
                              color: fg,
                              fontWeight: widget.selected ? FontWeight.w500 : FontWeight.w400,
                            ),
                          ),
                        ),
                        // A plain count; only live work (open terminals,
                        // forwards, transfers) is coloured.
                        if (widget.badge != null)
                          Text(
                            widget.badge!,
                            style: TextStyle(
                              fontSize: 12,
                              color: widget.badgeHighlight
                                  ? StatusColors.text(StatusColors.online, theme.brightness)
                                  : cs.mutedForeground,
                              fontWeight: widget.badgeHighlight ? FontWeight.w500 : FontWeight.w400,
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
                // The page that is open: a short marker in the accent on the
                // leading edge, over a muted row.
                if (widget.selected)
                  Positioned(
                    left: 0,
                    top: Space.sm,
                    bottom: Space.sm,
                    child: Container(
                      width: 2,
                      decoration: BoxDecoration(color: cs.primary, borderRadius: BorderRadius.circular(1)),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------- top bar

class TopBar extends ConsumerWidget {
  const TopBar({super.key, required this.location, required this.onNavigate});
  final String location;
  final ValueChanged<String> onNavigate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final keymap = ref.watch(keymapProvider);
    final dispatcher = ref.read(commandDispatcherProvider);
    return Container(
      height: Chrome.topBarHeight,
      decoration: BoxDecoration(
        color: theme.colorScheme.card,
        border: Border(bottom: BorderSide(color: theme.colorScheme.border)),
      ),
      // The bar is the window's title bar: its empty space moves the window.
      child: Stack(
        fit: StackFit.expand,
        children: [
          const Positioned.fill(child: WindowDragArea()),
          _row(context, keymap, dispatcher),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, AppKeymap keymap, CommandDispatcher dispatcher) {
    final theme = Theme.of(context);
    return Row(
      children: [
        const WindowButtonsSpace(leading: true),
        // Brand: at least as wide as the expanded sidebar; the name is never cut.
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: Chrome.sidebarWidth),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: Space.lg),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _AppMark(),
                SizedBox(width: Space.sm),
                AppTitle(),
              ],
            ),
          ),
        ),
        Expanded(child: WorkspaceTabStrip(onActivate: () => onNavigate(AppDestination.terminal.path))),
        const SizedBox(width: Space.sm),
        // Command palette launcher styled as a search box: a button that Tab
        // reaches and Enter or Space opens.
        Semantics(
          container: true,
          button: true,
          label: 'Search or run a command',
          child: Clickable(
            onPressed: () => dispatcher.run(AppCommand.commandPalette),
            mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.click),
            // Only the text is left out: the tap and focus stay with the button.
            child: ExcludeSemantics(
              child: Container(
                width: 270,
                // A minimum, not a fixed height: large text sizes grow it.
                constraints: const BoxConstraints(minHeight: 28),
                padding: const EdgeInsets.symmetric(horizontal: Space.sm),
                decoration: BoxDecoration(
                  color: theme.colorScheme.muted.withValues(alpha: 0.6),
                  borderRadius: BorderRadius.circular(theme.radiusMd),
                  border: Border.all(color: theme.colorScheme.border),
                ),
                child: Row(
                  children: [
                    Icon(LucideIcons.search, size: 13, color: theme.colorScheme.mutedForeground),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: const Text(
                        'Search or run a command…',
                        maxLines: 1,
                        softWrap: false,
                        overflow: TextOverflow.ellipsis,
                      ).xSmall().muted(),
                    ),
                    KeyHint(keymap.labelFor(AppCommand.commandPalette)),
                  ],
                ),
              ),
            ),
          ),
        ),
        const SizedBox(width: Space.sm),
        IconAction(
          icon: LucideIcons.zap,
          tooltip: 'Quick connect (${keymap.labelFor(AppCommand.quickConnect)})',
          onPressed: () => dispatcher.run(AppCommand.quickConnect),
        ),
        IconAction(
          icon: LucideIcons.plus,
          tooltip: 'New SSH connection (${keymap.labelFor(AppCommand.newConnection)})',
          onPressed: () => dispatcher.run(AppCommand.newConnection),
        ),
        const ThemeMenuButton(),
        IconAction(
          icon: LucideIcons.settings,
          tooltip: 'Settings',
          onPressed: () => onNavigate(AppDestination.settings.path),
        ),
        const SizedBox(width: Space.sm),
        const WindowButtonsSpace(leading: false),
      ],
    );
  }
}

/// Switches between the system, dark and light themes from the top bar.
class ThemeMenuButton extends ConsumerWidget {
  const ThemeMenuButton({super.key});

  static String label(ThemePreference p) => switch (p) {
    ThemePreference.system => 'Follow system',
    ThemePreference.dark => 'Dark',
    ThemePreference.light => 'Light',
  };

  static IconData icon(ThemePreference p) => switch (p) {
    ThemePreference.system => LucideIcons.monitor,
    ThemePreference.dark => LucideIcons.moon,
    ThemePreference.light => LucideIcons.sun,
  };

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(settingsProvider.select((s) => s.themePreference));
    return Builder(
      builder: (context) => IconAction(
        icon: icon(current),
        tooltip: 'Theme: ${label(current)}',
        onPressed: () => showDropdown<void>(
          context: context,
          builder: (_) => DropdownMenu(
            children: [
              for (final p in ThemePreference.values)
                MenuButton(
                  leading: Icon(icon(p), size: 14),
                  trailing: p == current ? const Icon(LucideIcons.check, size: 14) : null,
                  onPressed: (_) => ref.read(settingsProvider.notifier).update((s) => s.copyWith(themePreference: p)),
                  child: Text(label(p)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Terminal tabs in the top bar.
class WorkspaceTabStrip extends ConsumerWidget {
  const WorkspaceTabStrip({super.key, required this.onActivate});
  final VoidCallback onActivate;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(workspaceProvider);
    final ws = ref.read(workspaceProvider.notifier);
    if (state.tabs.isEmpty) return const SizedBox.shrink();
    // Only as wide as the tabs: the rest of the bar stays free to move the
    // window.
    return Align(
      alignment: Alignment.centerLeft,
      child: ReorderableList(
        shrinkWrap: true,
        scrollDirection: Axis.horizontal,
        itemCount: state.tabs.length,
        onReorderItem: ws.moveTab,
        proxyDecorator: (child, _, _) => child,
        itemBuilder: (context, i) {
          final tab = state.tabs[i];
          return ReorderableDragStartListener(
            key: ValueKey(tab.id),
            index: i,
            // A finger scrolls the strip instead.
            enabled: !Layout.isTouch(context),
            child: _WorkspaceTabChip(
              tab: tab,
              active: tab.id == state.activeTabId,
              index: i,
              onTap: () {
                ws.activateTab(tab.id);
                onActivate();
              },
            ),
          );
        },
      ),
    );
  }
}

class _WorkspaceTabChip extends ConsumerStatefulWidget {
  const _WorkspaceTabChip({required this.tab, required this.active, required this.index, required this.onTap});
  final WorkspaceTab tab;
  final bool active;
  final int index;
  final VoidCallback onTap;

  @override
  ConsumerState<_WorkspaceTabChip> createState() => _WorkspaceTabChipState();
}

class _WorkspaceTabChipState extends ConsumerState<_WorkspaceTabChip> {
  bool _hover = false;

  /// Keyboard focus on the tab or on its close button: shows the close
  /// button as hovering does.
  bool _focused = false;
  bool _closeFocused = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final ws = ref.read(workspaceProvider.notifier);
    final session = ws.session(widget.tab.focusedSessionId);
    final leaves = widget.tab.leaves;
    final paneCount = leaves.length;
    // The tab holds several servers when split: its rail shows the one that
    // needs the most care.
    final environment = EnvironmentTag.mostSevere([
      for (final leaf in leaves) ref.watch(connectionEnvironmentProvider(leaf.profileId)),
    ]);
    final content = session == null
        ? const SizedBox.shrink()
        : ListenableBuilder(
            listenable: session,
            builder: (context, _) {
              final title = widget.tab.customTitle ?? session.origin.label;
              return Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  StatusDot(
                    color: sessionColor(session.status),
                    size: 7,
                    // The status is also given in words; the pulse is only decoration.
                    pulse: session.status == TerminalStatus.connecting && !MediaQuery.disableAnimationsOf(context),
                    semanticLabel: StatusBar._statusLabel(session.status),
                  ),
                  const SizedBox(width: Space.sm),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 160),
                    child: Text(
                      title,
                      overflow: TextOverflow.ellipsis,
                      // The rail is colour only: the name says it in words.
                      semanticsLabel: environment == EnvironmentTag.none
                          ? null
                          : '$title, ${environment.label.toLowerCase()} environment',
                      style: TextStyle(
                        fontSize: 14,
                        color: widget.active ? cs.foreground : cs.mutedForeground,
                        fontWeight: widget.active ? FontWeight.w500 : FontWeight.w400,
                      ),
                    ),
                  ),
                  if (session.origin.securityWarning != null) ...[
                    const SizedBox(width: Space.xs),
                    Tooltip(
                      tooltip: (_) => TooltipContainer(child: Text(session.origin.securityWarning!)),
                      child: Semantics(
                        label: session.origin.securityWarning,
                        child: Icon(
                          LucideIcons.lockOpen,
                          size: 11,
                          color: StatusColors.text(StatusColors.warning, theme.brightness),
                        ),
                      ),
                    ),
                  ],
                  if (paneCount > 1) ...[
                    const SizedBox(width: Space.xs + 2),
                    Text(
                      '×$paneCount',
                      semanticsLabel: '$paneCount panes',
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.mutedForeground,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ],
              );
            },
          );
    // The same items for the right-click menu and the keyboard's menu keys.
    List<MenuItem> menuItems() => [
      MenuButton(
        leading: const Icon(LucideIcons.pencil, size: 14),
        onPressed: (ctx) async {
          final name = await _rename(context, widget.tab.customTitle ?? session?.origin.label ?? '');
          if (name != null) ws.renameTab(widget.tab.id, name);
        },
        child: const Text('Rename tab'),
      ),
      if (session?.canSplit ?? false)
        MenuButton(
          leading: const Icon(LucideIcons.copy, size: 14),
          onPressed: (ctx) {
            ws.activateTab(widget.tab.id);
            ws.duplicateFocused();
          },
          child: Text(AppCommand.duplicateTab.label),
        ),
      const MenuDivider(),
      MenuButton(
        leading: const Icon(LucideIcons.x, size: 14),
        onPressed: (ctx) => ws.closeTab(widget.tab.id),
        child: const Text('Close tab'),
      ),
      MenuButton(onPressed: (ctx) => _closeOthers(context), child: const Text('Close other tabs')),
    ];
    void showMenu() => showDropdown<void>(
      context: context,
      builder: (_) => DropdownMenu(children: menuItems()),
    );
    return ContextMenu(
      items: menuItems(),
      // A selectable button that Tab reaches and Enter or Space activates;
      // its name is the title and state the chip shows.
      child: Semantics(
        container: true,
        button: true,
        selected: widget.active,
        child: FocusableActionDetector(
          mouseCursor: SystemMouseCursors.click,
          onShowHoverHighlight: (v) => setState(() => _hover = v),
          onShowFocusHighlight: (v) => setState(() => _focused = v),
          shortcuts: _chipKeys,
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                widget.onTap();
                return null;
              },
            ),
            _ShowTabMenuIntent: CallbackAction<_ShowTabMenuIntent>(
              onInvoke: (_) {
                showMenu();
                return null;
              },
            ),
          },
          child: GestureDetector(
            onTap: widget.onTap,
            onTertiaryTapUp: (_) => ws.closeTab(widget.tab.id),
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 7),
              padding: const EdgeInsets.only(left: 1, right: Space.xxs),
              decoration: BoxDecoration(
                color: widget.active ? cs.muted : (_hover ? cs.muted.withValues(alpha: 0.4) : null),
                borderRadius: BorderRadius.circular(theme.radiusMd),
                border: Border.all(color: widget.active ? cs.border : const Color(0x00000000)),
              ),
              // The focus ring is drawn over the chip, so it moves nothing.
              foregroundDecoration: _focused
                  ? BoxDecoration(
                      borderRadius: BorderRadius.circular(theme.radiusMd),
                      border: Border.all(color: cs.ring, width: Targets.focusRingWidth),
                    )
                  : null,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // The environment rail along the tab's leading edge; the
                  // title says the environment in words.
                  ExcludeSemantics(child: EnvironmentRail(environment: environment, height: 16)),
                  const SizedBox(width: Space.md - 4),
                  content,
                  const SizedBox(width: Space.xxs),
                  // Hidden until wanted, but still announced and reachable.
                  Opacity(
                    opacity: widget.active || _hover || _focused || _closeFocused ? 1 : 0,
                    alwaysIncludeSemantics: true,
                    child: _closeButton(context, session),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  static const _activateKeys = <ShortcutActivator, Intent>{
    SingleActivator(LogicalKeyboardKey.enter): ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.numpadEnter): ActivateIntent(),
    SingleActivator(LogicalKeyboardKey.space): ActivateIntent(),
  };

  /// The chip's keys: activation, and the keyboard's way to the right-click
  /// menu (Rename tab, Close other tabs), as on a connection row.
  static const _chipKeys = <ShortcutActivator, Intent>{
    ..._activateKeys,
    SingleActivator(LogicalKeyboardKey.f10, shift: true): _ShowTabMenuIntent(),
    SingleActivator(LogicalKeyboardKey.contextMenu): _ShowTabMenuIntent(),
  };

  Widget _closeButton(BuildContext context, TerminalSession? session) {
    final touch = Layout.isTouch(context);
    // A finger on a hidden button would close a tab it cannot see.
    final enabled = widget.active || !touch;
    final cs = Theme.of(context).colorScheme;
    void close() => ref.read(workspaceProvider.notifier).closeTab(widget.tab.id);
    // At least 24 px square on a desktop (with the ring's 2 px border),
    // larger for a finger.
    final icon = Padding(
      padding: EdgeInsets.all(touch ? 6 : 4),
      child: Icon(LucideIcons.x, size: touch ? 15 : 12, color: cs.mutedForeground),
    );
    // A dead button is neither announced nor reachable.
    if (!enabled) {
      return ExcludeSemantics(
        child: Padding(padding: const EdgeInsets.all(2), child: icon),
      );
    }
    return Tooltip(
      tooltip: (_) => const TooltipContainer(child: Text('Close tab')),
      child: Semantics(
        container: true,
        button: true,
        label: 'Close tab ${widget.tab.customTitle ?? session?.origin.label ?? ''}'.trim(),
        child: FocusableActionDetector(
          mouseCursor: SystemMouseCursors.click,
          onShowFocusHighlight: (v) => setState(() => _closeFocused = v),
          shortcuts: _activateKeys,
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                close();
                return null;
              },
            ),
          },
          child: GestureDetector(
            onTap: close,
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(Theme.of(context).radiusSm),
                border: Border.all(
                  color: _closeFocused ? cs.ring : const Color(0x00000000),
                  width: Targets.focusRingWidth,
                ),
              ),
              child: icon,
            ),
          ),
        ),
      ),
    );
  }

  /// Closing one tab needs no question, as in other terminals; closing
  /// several live ones at once ends work that cannot be brought back.
  Future<void> _closeOthers(BuildContext context) async {
    final ws = ref.read(workspaceProvider.notifier);
    final others = ref.read(workspaceProvider).tabs.where((t) => t.id != widget.tab.id).toList();
    final live = others.any(
      (t) => t.leaves.any((l) {
        final status = ws.session(l.sessionId)?.status;
        return status == TerminalStatus.connected || status == TerminalStatus.connecting;
      }),
    );
    if (live) {
      final ok = await confirmDialog(
        context,
        title: 'Close ${plural(others.length, 'other tab')}?',
        message: 'Their connections end. Programs running in them stop unless they run in tmux or screen.',
        confirmLabel: 'Close tabs',
        destructive: true,
      );
      if (!ok) return;
    }
    for (final t in others) {
      ws.closeTab(t.id);
    }
  }

  Future<String?> _rename(BuildContext context, String current) async {
    final controller = TextEditingController(text: current);
    final result = await showOverlay<String>(
      context,
      const DialogConfiguration(),
      builder: (ctx) => AlertDialog(
        title: const Text('Rename tab'),
        content: SizedBox(
          width: 320,
          child: TextField(controller: controller, autofocus: true, onSubmitted: (v) => Navigator.of(ctx).pop(v)),
        ),
        actions: [
          OutlineButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
          PrimaryButton(onPressed: () => Navigator.of(ctx).pop(controller.text), child: const Text('Rename')),
        ],
      ),
    ).future;
    controller.dispose();
    return result;
  }
}

Color sessionColor(TerminalStatus status) => switch (status) {
  TerminalStatus.connected => StatusColors.online,
  TerminalStatus.connecting => StatusColors.connecting,
  TerminalStatus.failed => StatusColors.error,
  TerminalStatus.disconnected => StatusColors.error,
  TerminalStatus.exited => StatusColors.offline,
};

// -------------------------------------------------------------- status bar

class StatusBar extends ConsumerWidget {
  const StatusBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final workspace = ref.watch(workspaceProvider);
    final session = ref.read(workspaceProvider.notifier).focusedSession;
    // The focused pane's environment, named beside its state where it calls
    // for care.
    final tab = workspace.activeTab;
    String? profileId;
    for (final leaf in tab?.leaves ?? const <PaneLeaf>[]) {
      if (leaf.sessionId == tab!.focusedSessionId) profileId = leaf.profileId;
    }
    final environment = ref.watch(connectionEnvironmentProvider(profileId));
    final namedEnvironment = environment == EnvironmentTag.production || environment == EnvironmentTag.staging;
    // What the bar shows, not the queue: a transfer notifies many times a
    // second, while the rate as shown changes far less often.
    final (transferCount, transferRate) = ref.watch(
      transferQueueProvider.select((q) => (q.activeCount, q.activeCount == 0 ? '' : formatRate(q.totalRate))),
    );
    final forwards = ref.watch(forwardingServiceProvider.select((f) => f.activeCount));
    final connections = ref.watch(activeConnectionsProvider).value?.length ?? 0;
    final storage = ref.watch(secretStoreStatusProvider);

    Widget seg(Widget child) => Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.sm),
      child: child,
    );
    TextStyle style([Color? c]) => TextStyle(fontSize: 12, color: c ?? theme.colorScheme.mutedForeground);
    // Addresses are things one copies: set in the mono face.
    TextStyle mono() => style().copyWith(fontFamily: monoFont);

    // At least the bar's height; taller when large text needs the room.
    return Container(
      constraints: const BoxConstraints(minHeight: Chrome.statusBarHeight),
      decoration: BoxDecoration(
        color: theme.colorScheme.card,
        border: Border(top: BorderSide(color: theme.colorScheme.border)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: Space.xs),
      child: Row(
        children: [
          if (session != null)
            Expanded(
              child: ListenableBuilder(
                listenable: session,
                builder: (context, _) {
                  final conn = session.connection;
                  return Row(
                    children: [
                      seg(
                        Row(
                          children: [
                            StatusDot(color: sessionColor(session.status), size: 7),
                            const SizedBox(width: 6),
                            Text(_statusLabel(session.status), style: style(theme.colorScheme.foreground)),
                            if (namedEnvironment) ...[
                              const SizedBox(width: Space.sm),
                              Text(
                                environment.label,
                                style: style(
                                  StatusColors.text(AppTheme.environmentColor(environment.name), theme.brightness),
                                ).copyWith(fontWeight: FontWeight.w600),
                              ),
                            ],
                          ],
                        ),
                      ),
                      for (final (i, part) in session.origin.statusParts.indexed)
                        if (part == session.origin.securityWarning)
                          seg(
                            Semantics(
                              label: 'Warning: $part',
                              excludeSemantics: true,
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    LucideIcons.lockOpen,
                                    size: 12,
                                    color: StatusColors.text(StatusColors.warning, theme.brightness),
                                  ),
                                  const SizedBox(width: 4),
                                  Text(part, style: style(StatusColors.text(StatusColors.warning, theme.brightness))),
                                ],
                              ),
                            ),
                          )
                        else
                          seg(Text(part, style: _isAddress(session.origin, i) ? mono() : style())),
                      // Shown once measured: an empty value says nothing.
                      if (conn != null)
                        StreamBuilder<Duration?>(
                          stream: conn.latencyChanges,
                          initialData: conn.latency,
                          builder: (context, snap) => snap.data == null
                              ? const SizedBox.shrink()
                              : seg(
                                  Text(
                                    '${snap.data!.inMilliseconds} ms',
                                    semanticsLabel: 'Latency ${snap.data!.inMilliseconds} milliseconds',
                                    style: style(),
                                  ),
                                ),
                        ),
                      seg(Text('${session.size.$1}×${session.size.$2}', style: style())),
                      if (session.statusMessage != null && session.status != TerminalStatus.connected)
                        Flexible(
                          child: seg(Text(session.statusMessage!, overflow: TextOverflow.ellipsis, style: style())),
                        ),
                    ],
                  );
                },
              ),
            )
          else
            Expanded(
              child: seg(
                Text(connections == 0 ? 'Not connected' : plural(connections, 'active connection'), style: style()),
              ),
            ),
          if (transferCount > 0)
            seg(
              Row(
                children: [
                  const Icon(LucideIcons.arrowUpDown, size: 12),
                  const SizedBox(width: 4),
                  Text(plural(transferCount, 'transfer'), style: style()),
                  if (transferRate.isNotEmpty) ...[const SizedBox(width: Space.sm), Text(transferRate, style: style())],
                ],
              ),
            ),
          if (forwards > 0)
            seg(
              Row(
                children: [
                  const Icon(LucideIcons.arrowLeftRight, size: 12, color: StatusColors.online),
                  const SizedBox(width: 4),
                  Text(plural(forwards, 'forward'), style: style()),
                ],
              ),
            ),
          // Named as on the phone; the tooltip names the store and why, and
          // the segment opens the settings that explain how to fix it.
          if (storage.state != SecretStoreState.available)
            seg(
              Tooltip(
                tooltip: (_) => TooltipContainer(
                  child: Text('${PlatformInfo.credentialStoreName}: ${storage.detail ?? 'unavailable'}'),
                ),
                child: Semantics(
                  container: true,
                  button: true,
                  label: 'Passwords cannot be saved. Open security settings',
                  child: Clickable(
                    onPressed: () => context.go('/settings?section=security'),
                    mouseCursor: const WidgetStatePropertyAll(SystemMouseCursors.click),
                    child: ExcludeSemantics(
                      child: Row(
                        children: [
                          Icon(LucideIcons.triangleAlert, size: 12, color: AppTheme.destructiveText(context)),
                          const SizedBox(width: 4),
                          Text('Passwords cannot be saved', style: style(AppTheme.destructiveText(context))),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Whether part [i] of [origin]'s status line is an address (user@host,
  /// host:port, a serial device).
  static bool _isAddress(SessionOrigin origin, int i) => switch (origin) {
    SshOrigin() => i == 0,
    EndpointOrigin() => i == 1,
  };

  static String _statusLabel(TerminalStatus s) => switch (s) {
    TerminalStatus.connecting => 'Connecting',
    TerminalStatus.connected => 'Connected',
    TerminalStatus.exited => 'Exited',
    TerminalStatus.disconnected => 'Disconnected',
    TerminalStatus.failed => 'Failed',
  };
}

class _ShowTabMenuIntent extends Intent {
  const _ShowTabMenuIntent();
}
