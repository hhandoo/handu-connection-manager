import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:xterm2/xterm.dart' hide CursorStyle, TerminalThemes;

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/terminal_themes.dart';
import '../../../core/platform/platform_info.dart';
import '../../../domain/entities/app_settings.dart';
import '../../../domain/entities/connection_profile.dart' show EnvironmentTag;
import '../../../shared/dialogs/app_dialogs.dart';
import '../../../shared/layout.dart';
import '../../../shared/shell/app_shell.dart' show sessionColor;
import '../../../shared/shell/app_shortcuts.dart';
import '../../../shared/widgets/common.dart';
import '../../../shared/widgets/hold_size.dart';

import 'package:url_launcher/url_launcher.dart';

import '../../ssh/ssh_target.dart';
import '../session_origin.dart';
import '../autocomplete/completion_controller.dart';
import '../autocomplete/completion_engine.dart';
import '../autocomplete/completion_popup.dart';
import '../history/history_providers.dart';
import '../history/ui/history_search_dialog.dart';
import '../terminal_clipboard.dart';
import 'terminal_toolbar.dart';
import '../terminal_session.dart';
import '../workspace_controller.dart';
import '../workspace_model.dart';

/// View-only terminal state that should not live in the workspace model:
/// zoom offset and which panes show the find bar.
class TerminalViewState2 {
  const TerminalViewState2({this.zoom = 0, this.findOpen = const {}});
  final double zoom;
  final Set<String> findOpen;
}

class TerminalViewController extends Notifier<TerminalViewState2> {
  @override
  TerminalViewState2 build() => const TerminalViewState2();

  void zoom(double delta, {bool reset = false}) =>
      state = TerminalViewState2(zoom: reset ? 0 : (state.zoom + delta).clamp(-8, 24), findOpen: state.findOpen);

  void toggleFind(String sessionId) {
    final open = {...state.findOpen};
    if (!open.remove(sessionId)) open.add(sessionId);
    state = TerminalViewState2(zoom: state.zoom, findOpen: open);
  }

  void closeFind(String sessionId) {
    if (!state.findOpen.contains(sessionId)) return;
    state = TerminalViewState2(zoom: state.zoom, findOpen: {...state.findOpen}..remove(sessionId));
  }
}

final terminalViewStateProvider = NotifierProvider<TerminalViewController, TerminalViewState2>(
  TerminalViewController.new,
);

class TerminalWorkspace extends ConsumerWidget {
  const TerminalWorkspace({super.key, this.active = true, this.holdSize = false});

  /// False while another page covers the terminals. The panes then stop
  /// animating and pause their listeners, but the pane tree itself keeps
  /// following the workspace, so a pane closed meanwhile is unmounted at
  /// once instead of outliving its session.
  final bool active;

  /// True while the space for the terminals is animating (the sidebar
  /// sliding): they keep their size until it settles, then take the new one.
  final bool holdSize;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(workspaceProvider);
    if (state.tabs.isEmpty) {
      return EmptyState(
        icon: LucideIcons.squareTerminal,
        title: 'No open terminals',
        message: 'Connect to a saved server or use quick connect to open a terminal.',
        action: Wrap(
          alignment: WrapAlignment.center,
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            PrimaryButton(
              leading: const Icon(LucideIcons.zap, size: 14),
              onPressed: () => ref.read(commandDispatcherProvider).run(AppCommand.quickConnect),
              child: Text(AppCommand.quickConnect.label),
            ),
            OutlineButton(
              leading: const Icon(LucideIcons.server, size: 14),
              onPressed: () => context.go('/connections'),
              child: const Text('Open SSH connections'),
            ),
          ],
        ),
      );
    }
    final index = state.tabs.indexWhere((t) => t.id == state.activeTabId).clamp(0, state.tabs.length - 1);
    // Every tab stays mounted so terminal views keep their state. The ones
    // not on screen keep their size until they are shown: resizing a
    // terminal re-wraps all of its scrollback, and a hidden tab would
    // otherwise do that on every frame of a window resize.
    final stack = IndexedStack(
      index: index,
      sizing: StackFit.expand,
      children: [
        for (final (i, tab) in state.tabs.indexed)
          HoldSize(
            key: ValueKey(tab.id),
            hold: !active || holdSize || i != index,
            child: _PaneNodeView(tab: tab, node: tab.root, multiplePanes: tab.leaves.length > 1),
          ),
      ],
    );
    // A phone has the key bar and the top bar's menu instead. The stack keeps
    // its place in the tree either way, so turning a window into a touch
    // layout (or back) does not rebuild every terminal.
    return TickerMode(
      enabled: active,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!Layout.isTouch(context)) const TerminalToolbar(),
          Expanded(key: const ValueKey('terminal-stack'), child: stack),
        ],
      ),
    );
  }
}

class _PaneNodeView extends ConsumerWidget {
  const _PaneNodeView({required this.tab, required this.node, required this.multiplePanes});
  final WorkspaceTab tab;
  final PaneNode node;
  final bool multiplePanes;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final n = node;
    switch (n) {
      case PaneLeaf():
        final session = ref.read(workspaceProvider.notifier).session(n.sessionId);
        if (session == null) return const SizedBox.shrink();
        return TerminalPane(
          // Global key: the pane keeps its state when the tree reshapes.
          key: GlobalObjectKey(session),
          session: session,
          focused: tab.focusedSessionId == n.sessionId,
          showHeader: multiplePanes,
        );
      case PaneSplit():
        return _SplitView(
          split: n,
          onRatio: (r) => ref.read(workspaceProvider.notifier).setRatio(tab.id, n.id, r),
          first: _PaneNodeView(tab: tab, node: n.first, multiplePanes: multiplePanes),
          second: _PaneNodeView(tab: tab, node: n.second, multiplePanes: multiplePanes),
        );
    }
  }
}

/// Two children with a draggable divider.
class _SplitView extends StatefulWidget {
  const _SplitView({required this.split, required this.onRatio, required this.first, required this.second});
  final PaneSplit split;
  final ValueChanged<double> onRatio;
  final Widget first;
  final Widget second;

  @override
  State<_SplitView> createState() => _SplitViewState();
}

class _SplitViewState extends State<_SplitView> {
  double? _dragRatio;
  bool _hover = false;
  static const _divider = 5.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final horizontal = widget.split.axis == SplitAxis.horizontal;
    return LayoutBuilder(
      builder: (context, constraints) {
        final total = (horizontal ? constraints.maxWidth : constraints.maxHeight) - _divider;
        final ratio = (_dragRatio ?? widget.split.ratio).clamp(0.1, 0.9);
        final a = total * ratio;
        final divider = MouseRegion(
          cursor: horizontal ? SystemMouseCursors.resizeColumn : SystemMouseCursors.resizeRow,
          onEnter: (_) => setState(() => _hover = true),
          onExit: (_) => setState(() => _hover = false),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onDoubleTap: () => widget.onRatio(0.5),
            onPanUpdate: (d) => setState(() {
              final delta = horizontal ? d.delta.dx : d.delta.dy;
              _dragRatio = ((_dragRatio ?? widget.split.ratio) + delta / total).clamp(0.1, 0.9);
            }),
            onPanEnd: (_) {
              if (_dragRatio != null) widget.onRatio(_dragRatio!);
              _dragRatio = null;
            },
            child: SizedBox(
              width: horizontal ? _divider : null,
              height: horizontal ? null : _divider,
              child: Center(
                child: Container(
                  width: horizontal ? 1 : null,
                  height: horizontal ? null : 1,
                  color: _hover || _dragRatio != null ? theme.colorScheme.primary : theme.colorScheme.border,
                ),
              ),
            ),
          ),
        );
        final children = [
          SizedBox(width: horizontal ? a : null, height: horizontal ? null : a, child: widget.first),
          divider,
          Expanded(child: widget.second),
        ];
        return horizontal
            ? Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: children)
            : Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: children);
      },
    );
  }
}

/// Pastes the clipboard, asking first when it would send a line break.
///
/// Line endings, a lone carriage return included, become carriage returns,
/// as typed Enter keys; the breaks at the end are dropped when the setting
/// says so, so a pasted command waits for Enter. Any break left may run a
/// command. Bracketed paste is used when the remote program asked for it, so
/// editors and shells that support it never run pasted lines.
Future<void> pasteIntoTerminal(BuildContext context, WidgetRef ref, TerminalSession session) async {
  final data = await Clipboard.getData(Clipboard.kTextPlain);
  final raw = data?.text;
  if (raw == null || raw.isEmpty || !context.mounted) return;
  final settings = ref.read(settingsProvider);
  final text = TerminalClipboardText.forPaste(raw, trimTrailingNewline: settings.trimPasteTrailingNewline);
  if (text.isEmpty) return;
  if (settings.confirmMultilinePaste && TerminalClipboardText.hasLineBreak(text)) {
    final lines = TerminalClipboardText.lineCount(text);
    final shown = text.replaceAll('\r', '\n');
    final preview = shown.length > 600 ? '${shown.substring(0, 600)}…' : shown;
    final ok = await confirmDialog(
      context,
      title: lines == 1 ? 'Paste 1 line?' : 'Paste $lines lines?',
      message:
          '${lines == 1 ? 'The clipboard ends with a line break, so it' : 'The clipboard contains $lines lines. Each line'} '
          'may run as a command in the remote shell.\n\n'
          '$preview',
      confirmLabel: 'Paste',
    );
    if (!ok) return;
  }
  session.terminal.paste(text);
}

/// Copies the selection. Returns false when nothing is selected.
Future<bool> copyTerminalSelection(TerminalSession session, {bool clear = false}) async {
  final text = TerminalClipboardText.selection(session.terminal, session.controller);
  if (text == null) return false;
  await Clipboard.setData(ClipboardData(text: text));
  if (clear) session.controller.clearSelection();
  return true;
}

void selectAllInTerminal(TerminalSession session) {
  final buffer = session.terminal.buffer;
  if (buffer.lines.length == 0) return;
  session.controller.setSelection(
    buffer.createAnchor(0, 0),
    buffer.createAnchor(session.terminal.viewWidth, buffer.lines.length - 1),
  );
}

/// The xterm views on screen, by session id, for actions that need the view
/// rather than the session (scrolling).
final _terminalViews = <String, GlobalKey<TerminalViewState>>{};

void scrollTerminalToBottom(TerminalSession session) {
  final position = _terminalViews[session.id]?.currentState?.scrollableState?.position;
  if (position == null) return;
  position.jumpTo(position.maxScrollExtent);
}

final _urlPattern = RegExp(r'^(https?://|ftp://)[^\s]+$');

/// The most cells a selected link may cover: a long signed address wraps
/// over a dozen lines or more, and no link comes near this.
const _linkCells = 8192;

/// The selected text when it is exactly one web address.
String? selectedLink(TerminalSession session) {
  // The menu follows the selection as it is dragged. A larger selection than
  // any link is not read out of the scrollback at all.
  final range = session.controller.selection?.normalized;
  if (range == null || (range.end.y - range.begin.y + 1) * session.terminal.viewWidth > _linkCells) return null;
  final text = TerminalClipboardText.selection(session.terminal, session.controller)?.trim();
  if (text == null || !_urlPattern.hasMatch(text)) return null;
  return text;
}

/// One terminal: optional header, find bar, the xterm view and state
/// overlays (connecting, failed, exited).
class TerminalPane extends ConsumerStatefulWidget {
  const TerminalPane({super.key, required this.session, required this.focused, required this.showHeader});
  final TerminalSession session;
  final bool focused;
  final bool showHeader;

  @override
  ConsumerState<TerminalPane> createState() => _TerminalPaneState();
}

class _TerminalPaneState extends ConsumerState<TerminalPane> {
  final _focusNode = FocusNode(debugLabel: 'terminal');
  final _viewKey = GlobalKey<TerminalViewState>();
  bool _bellFlash = false;
  bool _changeHintDismissed = false;
  Timer? _bellTimer;
  Timer? _copyOnSelectTimer;

  TerminalSession get s => widget.session;

  /// The session's suggestion list (autocomplete).
  late final CompletionController _completion = completionControllerFor(context, s);

  @override
  void initState() {
    super.initState();
    _terminalViews[s.id] = _viewKey;
    s.attachView();
    s.onBell = _onBell;
    _focusNode.addListener(() {
      s.hasFocus = _focusNode.hasFocus;
      if (_focusNode.hasFocus) ref.read(workspaceProvider.notifier).focus(s.id);
    });
    if (widget.focused) _requestFocus();
  }

  @override
  void didUpdateWidget(TerminalPane old) {
    super.didUpdateWidget(old);
    if (widget.focused && !old.focused) _requestFocus();
  }

  void _requestFocus() => WidgetsBinding.instance.addPostFrameCallback((_) {
    if (mounted && !_focusNode.hasFocus) _focusNode.requestFocus();
  });

  @override
  void dispose() {
    _bellTimer?.cancel();
    _copyOnSelectTimer?.cancel();
    if (_terminalViews[s.id] == _viewKey) _terminalViews.remove(s.id);
    if (s.onBell == _onBell) s.onBell = null;
    if (_focusNode.hasFocus) s.hasFocus = false;
    try {
      s.controller.removeListener(_copyOnSelect);
    } on Object {
      // Controller already disposed with its session.
    }
    _focusNode.dispose();
    // The pane is keyed by its session, so it never shows another one.
    s.detachView();
    super.dispose();
  }

  void _onBell() {
    final mode = ref.read(settingsProvider).bellMode;
    if (mode == BellMode.none || !mounted) return;
    if (mode == BellMode.sound) unawaited(SystemSound.play(SystemSoundType.alert));
    setState(() => _bellFlash = true);
    _bellTimer?.cancel();
    _bellTimer = Timer(const Duration(milliseconds: 150), () {
      if (mounted) setState(() => _bellFlash = false);
    });
  }

  Future<void> _copy({bool clear = false}) => copyTerminalSelection(s, clear: clear);

  Future<void> _paste() async {
    await pasteIntoTerminal(context, ref, s);
    if (mounted) _focusNode.requestFocus();
  }

  void _selectAll() => selectAllInTerminal(s);

  Future<void> _acceptCompletion([Completion? chosen]) async {
    await acceptCompletion(context, _completion, chosen: chosen);
    if (mounted) _focusNode.requestFocus();
  }

  /// The suggestion list first, then clipboard keys, then the app's
  /// shortcuts, then the shell.
  KeyEventResult _onKey(KeyEvent event) {
    final settings = ref.read(settingsProvider);
    final completion = handleCompletionKey(
      _completion,
      event,
      mode: settings.autocompleteMode,
      accept: _acceptCompletion,
    );
    if (completion != null) return completion;
    final action = TerminalClipboardKeys.match(
      event,
      hasSelection: s.controller.selection != null,
      apple: PlatformInfo.isMacOS,
      ctrlVPastes: settings.ctrlVPastes,
    );
    switch (action) {
      case TerminalClipboardAction.copy:
        // Ctrl+C clears what it copied, so the next one interrupts.
        unawaited(_copy(clear: !PlatformInfo.isMacOS));
        return KeyEventResult.handled;
      case TerminalClipboardAction.paste:
        unawaited(_paste());
        return KeyEventResult.handled;
      case TerminalClipboardAction.selectAll:
        _selectAll();
        return KeyEventResult.handled;
      case null:
        return handleGlobalKey(ref, event, terminalFocused: true);
    }
  }

  Future<void> _copyCommand() async {
    final command = TerminalClipboardText.currentCommand(s.terminal);
    if (command == null) {
      if (mounted) showInfo(context, 'No command on the cursor line');
      return;
    }
    await Clipboard.setData(ClipboardData(text: command));
    if (mounted) showSuccess(context, 'Command copied');
  }

  Future<void> _openLink(String url) async {
    final uri = Uri.tryParse(url);
    if (uri == null || !await launchUrl(uri, mode: LaunchMode.externalApplication)) {
      if (mounted) showError(context, 'Could not open $url');
    }
  }

  List<MenuItem> _menuItems() {
    final ws = ref.read(workspaceProvider.notifier);
    final settings = ref.read(settingsProvider);
    final apple = PlatformInfo.isMacOS;
    final keymap = ref.read(keymapProvider);
    final hasSelection = s.controller.selection != null;
    final link = hasSelection ? selectedLink(s) : null;
    final live = s.status == TerminalStatus.connected;
    Widget shortcut(String label) => Text(label).xSmall().muted();
    String clip(TerminalClipboardAction a) =>
        TerminalClipboardKeys.label(a, apple: apple, ctrlVPastes: settings.ctrlVPastes);
    return [
      if (hasSelection)
        MenuButton(
          leading: const Icon(LucideIcons.copy, size: 14),
          trailing: shortcut(clip(TerminalClipboardAction.copy)),
          onPressed: (_) => _copy(),
          child: const Text('Copy'),
        ),
      if (link != null)
        MenuButton(
          leading: const Icon(LucideIcons.externalLink, size: 14),
          onPressed: (_) => _openLink(link),
          child: const Text('Open link'),
        ),
      if (live)
        MenuButton(
          leading: const Icon(LucideIcons.clipboardPaste, size: 14),
          trailing: shortcut(clip(TerminalClipboardAction.paste)),
          onPressed: (_) => _paste(),
          child: const Text('Paste'),
        ),
      if (live)
        MenuButton(
          leading: const Icon(LucideIcons.terminal, size: 14),
          onPressed: (_) => _copyCommand(),
          child: const Text('Copy current command'),
        ),
      if (live && settings.autocompleteMode != AutocompleteMode.off)
        MenuButton(
          leading: const Icon(LucideIcons.sparkles, size: 14),
          trailing: shortcut(completionShortcutLabel()),
          onPressed: (_) => unawaited(_completion.open()),
          child: const Text('Suggest commands'),
        ),
      if (historyConnectionId(s) != null)
        MenuButton(
          leading: const Icon(LucideIcons.history, size: 14),
          onPressed: (_) => unawaited(showHistorySearch(context, ref, s)),
          child: const Text('Command history…'),
        ),
      MenuButton(
        leading: const Icon(LucideIcons.textSelect, size: 14),
        trailing: shortcut(clip(TerminalClipboardAction.selectAll)),
        onPressed: (_) => _selectAll(),
        child: const Text('Select all'),
      ),
      const MenuDivider(),
      MenuButton(
        leading: const Icon(LucideIcons.search, size: 14),
        trailing: shortcut(keymap.labelFor(AppCommand.find)),
        onPressed: (_) => ref.read(terminalViewStateProvider.notifier).toggleFind(s.id),
        child: const Text('Find…'),
      ),
      MenuButton(
        leading: const Icon(LucideIcons.eraser, size: 14),
        trailing: shortcut(keymap.labelFor(AppCommand.clearTerminal)),
        onPressed: (_) => s.clear(),
        child: const Text('Clear'),
      ),
      const MenuDivider(),
      // A serial port takes one session at a time.
      if (s.canSplit) ...[
        MenuButton(
          leading: const Icon(LucideIcons.columns2, size: 14),
          onPressed: (_) {
            ws.focus(s.id);
            ws.splitFocused(SplitAxis.horizontal);
          },
          child: const Text('Split right'),
        ),
        MenuButton(
          leading: const Icon(LucideIcons.rows2, size: 14),
          onPressed: (_) {
            ws.focus(s.id);
            ws.splitFocused(SplitAxis.vertical);
          },
          child: const Text('Split down'),
        ),
      ],
      ...serialMenuItems(context, s),
      MenuButton(
        leading: const Icon(LucideIcons.refreshCw, size: 14),
        onPressed: (_) => s.reconnect(),
        child: Text(s.awaitingConnect ? 'Connect' : 'Reconnect'),
      ),
      if (live)
        MenuButton(
          leading: const Icon(LucideIcons.unplug, size: 14),
          onPressed: (_) => s.disconnect(),
          child: const Text('Disconnect'),
        ),
      const MenuDivider(),
      MenuButton(
        leading: const Icon(LucideIcons.x, size: 14),
        onPressed: (_) => ws.closeSession(s.id),
        child: const Text('Close'),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    // Only the settings this build uses: any other setting saved must not
    // rebuild every terminal. The menu and the keys read theirs when used.
    final (copyOnSelect, rightClickPaste) = ref.watch(
      settingsProvider.select((s) => (s.copyOnSelect, s.rightClickPaste)),
    );
    final profile = ref.watch(terminalProfileForProvider(s.origin.terminalProfileId));
    final zoom = ref.watch(terminalViewStateProvider.select((v) => v.zoom));
    final findOpen = ref.watch(terminalViewStateProvider.select((v) => v.findOpen.contains(s.id)));
    final spec = TerminalThemes.byId(profile.themeId);
    final theme = Theme.of(context);

    if (copyOnSelect) {
      // Registered lazily; TerminalController notifies on selection change.
      s.controller.removeListener(_copyOnSelect);
      s.controller.addListener(_copyOnSelect);
    } else {
      s.controller.removeListener(_copyOnSelect);
    }

    final view = TerminalView(
      s.terminal,
      key: _viewKey,
      controller: s.controller,
      focusNode: _focusNode,
      autofocus: widget.focused,
      theme: spec.theme,
      textStyle: TerminalThemes.style(profile, zoom: zoom),
      cursorType: TerminalThemes.cursor(profile.cursorStyle),
      cursorBlink: profile.cursorBlink,
      padding: const EdgeInsets.all(6),
      keyboardAppearance: spec.dark ? Brightness.dark : Brightness.light,
      // On-screen keyboards report deletions as text edits. This type also
      // switches off suggestions, which would hold back typed letters.
      deleteDetection: PlatformInfo.isAndroid,
      keyboardType: PlatformInfo.isAndroid ? TextInputType.visiblePassword : TextInputType.emailAddress,
      // Runs before xterm's own shortcuts, so clipboard keys are decided here.
      onKeyEvent: (_, event) => _onKey(event),
      onPaste: _paste,
      onSecondaryTapDown: (details, _) {
        if (rightClickPaste) {
          unawaited(s.controller.selection != null ? _copy(clear: true) : _paste());
        }
      },
    );

    final body = Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: spec.theme.background, child: view),
        if (_bellFlash) IgnorePointer(child: ColoredBox(color: spec.theme.foreground.withValues(alpha: 0.08))),
        ListenableBuilder(listenable: s, builder: (context, _) => _overlay(context)),
        if (!Layout.isTouch(context))
          Positioned.fill(
            child: CompletionPopup(controller: _completion, viewKey: _viewKey, onAccept: _acceptCompletion),
          ),
      ],
    );

    // On a phone a long press selects text; the key bar has copy and paste
    // and the top bar has the rest of this menu. The items follow the
    // selection and the connection, so only actions that apply are shown.
    // The wrapper stays when the menu is off: the view below has a global
    // key, and moving it to another parent while it is off screen (a window
    // turning into the phone layout) upsets the semantics tree.
    final menuOn = !rightClickPaste && !Layout.isTouch(context);
    final menu = ListenableBuilder(
      listenable: Listenable.merge([s.controller, s]),
      builder: (context, _) => ContextMenu(enabled: menuOn, items: menuOn ? _menuItems() : const [], child: body),
    );

    final environment = ref.watch(connectionEnvironmentProvider(_profileId));
    final production = environment == EnvironmentTag.production;
    final column = Container(
      // The focused pane of a split tab is outlined in the accent, inside
      // the production frame when there is one, so the two never merge.
      decoration: BoxDecoration(
        border: widget.showHeader
            ? Border.all(
                color: widget.focused ? theme.colorScheme.primary.withValues(alpha: 0.7) : const Color(0x00000000),
              )
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.showHeader) _header(context, environment),
          if (findOpen)
            _FindBar(
              session: s,
              viewKey: _viewKey,
              onClose: () {
                ref.read(terminalViewStateProvider.notifier).closeFind(s.id);
                _focusNode.requestFocus();
              },
            ),
          if (s.origin case SshOrigin(:final target) when target.profileId != null && !_changeHintDismissed)
            ListenableBuilder(
              listenable: s,
              builder: (context, _) => s.status == TerminalStatus.connected
                  ? SettingsChangedHint(target: target, onDismiss: () => setState(() => _changeHintDismissed = true))
                  : const SizedBox.shrink(),
            ),
          Expanded(child: menu),
        ],
      ),
    );
    // The environment rail runs down the pane's leading edge; production is
    // also framed in its colour, so typing into it is never a surprise. The
    // tree keeps its shape either way: the terminal view below has a global
    // key and is not moved when a connection's environment changes.
    return Container(
      decoration: production ? BoxDecoration(border: Border.all(color: StatusColors.production)) : null,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (environment != EnvironmentTag.none) EnvironmentRail(environment: environment),
          Expanded(child: column),
        ],
      ),
    );
  }

  /// The saved connection this pane's shell came from, for its environment.
  String? get _profileId => switch (s.origin) {
    SshOrigin(:final target) => target.profileId,
    _ => null,
  };

  /// Copies once the selection stops changing: a drag over a large
  /// scrollback would otherwise read the buffer on every pointer move.
  void _copyOnSelect() {
    _copyOnSelectTimer?.cancel();
    if (s.controller.selection == null) return;
    _copyOnSelectTimer = Timer(const Duration(milliseconds: 200), () {
      if (mounted) unawaited(_copy());
    });
  }

  Widget _header(BuildContext context, EnvironmentTag environment) {
    final theme = Theme.of(context);
    final ws = ref.read(workspaceProvider.notifier);
    return GestureDetector(
      onTap: () => _focusNode.requestFocus(),
      child: Container(
        // A minimum, not a fixed height: large text sizes grow the header.
        constraints: const BoxConstraints(minHeight: 28),
        color: widget.focused ? theme.colorScheme.muted : theme.colorScheme.card,
        padding: const EdgeInsets.only(left: Space.sm),
        child: ListenableBuilder(
          listenable: s,
          builder: (context, _) => Row(
            children: [
              Expanded(
                child: TerminalSessionTitle(session: s, environment: environment, dotSize: 6),
              ),
              const SizedBox(width: Space.xs),
              IconAction(
                icon: LucideIcons.columns2,
                tooltip: s.splitBlockedReason ?? 'Split right',
                size: 12,
                onPressed: s.canSplit
                    ? () {
                        ws.focus(s.id);
                        ws.splitFocused(SplitAxis.horizontal);
                      }
                    : null,
              ),
              IconAction(
                icon: LucideIcons.rows2,
                tooltip: s.splitBlockedReason ?? 'Split down',
                size: 12,
                onPressed: s.canSplit
                    ? () {
                        ws.focus(s.id);
                        ws.splitFocused(SplitAxis.vertical);
                      }
                    : null,
              ),
              IconAction(icon: LucideIcons.x, tooltip: 'Close pane', size: 12, onPressed: () => ws.closeSession(s.id)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _overlay(BuildContext context) {
    final theme = Theme.of(context);
    final ws = ref.read(workspaceProvider.notifier);
    if (s.status == TerminalStatus.connected) return const SizedBox.shrink();
    if (s.status == TerminalStatus.connecting && s.terminal.buffer.lines.length > 1 && s.statusMessage == null) {
      return const SizedBox.shrink();
    }
    final failed = s.status == TerminalStatus.failed || s.status == TerminalStatus.disconnected;
    final connecting = s.status == TerminalStatus.connecting;
    return Align(
      alignment: connecting ? Alignment.center : Alignment.bottomCenter,
      child: Container(
        margin: const EdgeInsets.all(Space.lg),
        padding: const EdgeInsets.symmetric(horizontal: Space.lg, vertical: Space.md),
        constraints: const BoxConstraints(maxWidth: 560),
        decoration: BoxDecoration(
          color: theme.colorScheme.popover.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(theme.radiusLg),
          border: Border.all(
            color: failed ? theme.colorScheme.destructive.withValues(alpha: 0.6) : theme.colorScheme.border,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (connecting)
              const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(size: 16))
            else
              Icon(
                failed ? LucideIcons.circleAlert : LucideIcons.power,
                size: 16,
                color: failed ? AppTheme.destructiveText(context) : theme.colorScheme.mutedForeground,
              ),
            const SizedBox(width: Space.md),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(switch (s.status) {
                    _ when s.awaitingConnect => 'Not connected',
                    TerminalStatus.connecting => 'Connecting to ${s.origin.address}…',
                    TerminalStatus.exited => 'Session ended',
                    TerminalStatus.disconnected => 'Connection lost',
                    _ => 'Connection failed',
                  }).small().medium(),
                  if (s.statusMessage != null) Text(s.statusMessage!).xSmall().muted(),
                  if (s.error?.hint != null) Text(s.error!.hint!).xSmall().muted(),
                ],
              ),
            ),
            if (!connecting) ...[
              const SizedBox(width: Space.md),
              PrimaryButton(
                size: ButtonSize.small,
                leading: const Icon(LucideIcons.refreshCw, size: 13),
                onPressed: () => s.reconnect(),
                child: Text(s.awaitingConnect ? 'Connect' : 'Reconnect'),
              ),
              const SizedBox(width: Space.xs),
              GhostButton(size: ButtonSize.small, onPressed: () => ws.closeSession(s.id), child: const Text('Close')),
            ],
          ],
        ),
      ),
    );
  }
}

/// The state of [s] in a word: shown beside its title, and read out with
/// its status dot.
String terminalStatusWord(TerminalSession s) => switch (s.status) {
  TerminalStatus.connected => 'Connected',
  TerminalStatus.connecting => 'Connecting',
  TerminalStatus.exited => s.statusMessage ?? 'Ended',
  TerminalStatus.disconnected => s.isReconnecting ? 'Reconnecting' : 'Disconnected',
  TerminalStatus.failed => 'Failed',
};

/// A terminal's title line, for a pane header and the toolbar: status dot,
/// the title the shell set ('root@vm: ~', in mono) or the connection's
/// name, the state in a word when it is not the usual "connected", and
/// "Production" for a production server.
class TerminalSessionTitle extends StatelessWidget {
  const TerminalSessionTitle({super.key, required this.session, required this.environment, this.dotSize = 7});
  final TerminalSession session;
  final EnvironmentTag environment;
  final double dotSize;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final s = session;
    final word = terminalStatusWord(s);
    final quiet = theme.colorScheme.mutedForeground;
    return Row(
      children: [
        StatusDot(color: sessionColor(s.status), size: dotSize, semanticLabel: word),
        const SizedBox(width: Space.sm),
        Flexible(
          child: Text(
            s.displayTitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              // The shell's title is user@host and a path.
              fontFamily: s.remoteTitle != null ? monoFont : null,
            ),
          ),
        ),
        if (s.status != TerminalStatus.connected) ...[
          const SizedBox(width: Space.sm),
          ExcludeSemantics(
            child: Text(word, maxLines: 1, style: TextStyle(fontSize: 12, color: quiet)),
          ),
        ],
        if (environment == EnvironmentTag.production) ...[
          const SizedBox(width: Space.sm),
          Text(
            environment.label,
            maxLines: 1,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: StatusColors.text(StatusColors.production, theme.brightness),
            ),
          ),
        ],
      ],
    );
  }
}

/// Fixed width on a desktop, the remaining width on a phone.
class _FindFieldBox extends StatelessWidget {
  const _FindFieldBox({required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      Layout.isPhone(context) ? Expanded(child: child) : SizedBox(width: 260, child: child);
}

class _FindBar extends StatefulWidget {
  const _FindBar({required this.session, required this.viewKey, required this.onClose});
  final TerminalSession session;
  final GlobalKey<TerminalViewState> viewKey;
  final VoidCallback onClose;

  @override
  State<_FindBar> createState() => _FindBarState();
}

class _FindBarState extends State<_FindBar> {
  final _query = TextEditingController();
  bool _caseSensitive = false;
  bool _regex = false;
  bool _wholeWord = false;
  List<TerminalSearchMatch> _matches = const [];
  int _current = 0;
  String? _error;
  Timer? _pending;

  /// Up to this many lines are searched at each key typed. A search reads
  /// every line, so a longer scrollback is searched once typing pauses.
  static const _searchAsYouType = 2000;

  @override
  void dispose() {
    _pending?.cancel();
    widget.session.controller.clearSearchHighlights();
    _query.dispose();
    super.dispose();
  }

  void _typed() {
    _pending?.cancel();
    if (widget.session.terminal.buffer.lines.length <= _searchAsYouType) {
      _search();
    } else {
      _pending = Timer(const Duration(milliseconds: 150), _search);
    }
  }

  void _search() {
    _pending?.cancel();
    final t = widget.session.terminal;
    try {
      _matches = t.search(_query.text, caseSensitive: _caseSensitive, wholeWord: _wholeWord, useRegex: _regex);
      _error = null;
    } on FormatException catch (e) {
      _matches = const [];
      _error = e.message;
    }
    // Start from the match closest to the bottom (most recent output).
    _current = _matches.isEmpty ? 0 : _matches.length - 1;
    _apply();
  }

  void _apply() {
    final s = widget.session;
    if (_matches.isEmpty) {
      s.controller.clearSearchHighlights();
    } else {
      s.controller.setSearchHighlights(s.terminal.buffer, [for (final m in _matches) m.range], currentIndex: _current);
      _reveal(_matches[_current]);
    }
    setState(() {});
  }

  void _reveal(TerminalSearchMatch match) {
    final view = widget.viewKey.currentState;
    if (view == null) return;
    final scroll = view.scrollableState?.position;
    if (scroll == null) return;
    final lineHeight = view.renderTerminal.lineHeight;
    final y = match.range.normalized.begin.y * lineHeight;
    final viewport = scroll.viewportDimension;
    if (y < scroll.pixels || y > scroll.pixels + viewport - lineHeight) {
      scroll.jumpTo((y - viewport / 2).clamp(scroll.minScrollExtent, scroll.maxScrollExtent));
    }
  }

  void _step(int d) {
    // Enter right after typing steps through the new query's matches.
    if (_pending?.isActive ?? false) _search();
    if (_matches.isEmpty) return;
    _current = (_current + d) % _matches.length;
    if (_current < 0) _current += _matches.length;
    _apply();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    Widget toggle(String label, bool value, String tip, ValueChanged<bool> set) => _FindToggle(
      label: label,
      value: value,
      tooltip: tip,
      onChanged: (v) {
        set(v);
        _search();
      },
    );
    return Container(
      height: Layout.isTouch(context) ? 46 : 38,
      padding: const EdgeInsets.symmetric(horizontal: Space.sm),
      decoration: BoxDecoration(
        color: theme.colorScheme.card,
        border: Border(bottom: BorderSide(color: theme.colorScheme.border)),
      ),
      child: Row(
        children: [
          _FindFieldBox(
            child: Focus(
              onKeyEvent: (_, e) {
                if (e is KeyDownEvent && e.logicalKey == LogicalKeyboardKey.escape) {
                  widget.onClose();
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              },
              child: TextField(
                controller: _query,
                autofocus: true,
                placeholder: const Text('Find'),
                onChanged: (_) => _typed(),
                onSubmitted: (_) => _step(HardwareKeyboard.instance.isShiftPressed ? 1 : -1),
              ),
            ),
          ),
          toggle('Aa', _caseSensitive, 'Match case', (v) => _caseSensitive = v),
          toggle('ab', _wholeWord, 'Whole word', (v) => _wholeWord = v),
          toggle('.*', _regex, 'Regular expression', (v) => _regex = v),
          const SizedBox(width: Space.sm),
          Text(
            _error != null
                ? 'Invalid pattern'
                : (_query.text.isEmpty
                      ? ''
                      : (_matches.isEmpty ? 'No results' : '${_current + 1} of ${_matches.length}')),
          ).xSmall().muted(),
          if (!Layout.isPhone(context)) const Spacer(),
          IconAction(icon: LucideIcons.chevronUp, tooltip: 'Previous (Enter)', onPressed: () => _step(-1)),
          IconAction(icon: LucideIcons.chevronDown, tooltip: 'Next (Shift+Enter)', onPressed: () => _step(1)),
          IconAction(icon: LucideIcons.x, tooltip: 'Close (Esc)', onPressed: widget.onClose),
        ],
      ),
    );
  }
}

/// "Reconnect to apply": the saved connection this session came from was
/// changed since it opened. The session keeps the settings it opened with;
/// the button opens the connection again in a new tab.
class SettingsChangedHint extends ConsumerWidget {
  const SettingsChangedHint({super.key, required this.target, required this.onDismiss});
  final SshTarget target;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(savedTargetChangedProvider(target)).value != true) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return Container(
      key: const ValueKey('settings-changed-hint'),
      color: theme.colorScheme.muted,
      padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: Space.xs),
      child: Row(
        children: [
          Icon(LucideIcons.info, size: 13, color: theme.colorScheme.mutedForeground),
          const SizedBox(width: Space.sm),
          const Expanded(
            child: Text(
              'Reconnect to apply: this connection\'s saved settings changed. This tab keeps the ones it opened with.',
            ),
          ).xSmall(),
          GhostButton(
            size: ButtonSize.small,
            onPressed: () async {
              final profile = ref.read(effectiveConnectionProvider(target.profileId!));
              if (profile == null) return;
              await guarded(context, () => ref.read(workspaceProvider.notifier).openProfile(profile));
            },
            child: const Text('Open with new settings'),
          ),
          IconAction(icon: LucideIcons.x, tooltip: 'Dismiss', size: 13, onPressed: onDismiss),
        ],
      ),
    );
  }
}

/// Send break, DTR and RTS for a serial port that is open; nothing for
/// other sessions.
List<MenuItem> serialMenuItems(BuildContext context, TerminalSession s) {
  final c = s.serialControls;
  if (c == null) return const [];
  void run(void Function() action) {
    try {
      action();
    } on Object catch (e) {
      showError(context, e);
    }
    s.refresh();
  }

  return [
    MenuButton(
      leading: const Icon(LucideIcons.zap, size: 14),
      onPressed: (_) => unawaited(
        c.sendBreak().catchError((Object e) {
          if (context.mounted) showError(context, e);
        }),
      ),
      child: const Text('Send break'),
    ),
    MenuButton(
      leading: Icon(c.dtr ? LucideIcons.squareCheck : LucideIcons.square, size: 14),
      onPressed: (_) => run(() => c.setDtr(!c.dtr)),
      child: Text(c.dtr ? 'Lower DTR' : 'Raise DTR'),
    ),
    MenuButton(
      leading: Icon(c.rts ? LucideIcons.squareCheck : LucideIcons.square, size: 14),
      enabled: c.rtsControllable,
      onPressed: (_) => run(() => c.setRts(!c.rts)),
      child: Text(c.rts ? 'Lower RTS' : 'Raise RTS'),
    ),
    const MenuDivider(),
  ];
}

/// A find option (Match case, Whole word, Regular expression): focusable,
/// works with Enter and Space, shows a ring when focused, and marks the on
/// state with a border as well as a tint so it does not rest on colour alone.
class _FindToggle extends StatefulWidget {
  const _FindToggle({required this.label, required this.value, required this.tooltip, required this.onChanged});
  final String label;
  final bool value;
  final String tooltip;
  final ValueChanged<bool> onChanged;

  @override
  State<_FindToggle> createState() => _FindToggleState();
}

class _FindToggleState extends State<_FindToggle> {
  bool _focused = false;

  void _toggle() => widget.onChanged(!widget.value);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final on = widget.value;
    final accent = AppTheme.accentText(context);
    return Tooltip(
      tooltip: (_) => TooltipContainer(child: Text(widget.tooltip)),
      child: Semantics(
        button: true,
        toggled: on,
        label: widget.tooltip,
        excludeSemantics: true,
        onTap: _toggle,
        child: FocusableActionDetector(
          mouseCursor: SystemMouseCursors.click,
          onShowFocusHighlight: (v) => setState(() => _focused = v),
          actions: {
            ActivateIntent: CallbackAction<ActivateIntent>(
              onInvoke: (_) {
                _toggle();
                return null;
              },
            ),
          },
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: _toggle,
            child: Container(
              margin: const EdgeInsets.only(left: 2),
              constraints: const BoxConstraints(minWidth: 24, minHeight: 24),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
              decoration: BoxDecoration(
                color: on ? theme.colorScheme.primary.withValues(alpha: 0.25) : null,
                borderRadius: BorderRadius.circular(theme.radiusSm),
                border: _focused
                    ? Border.all(color: theme.colorScheme.ring, width: Targets.focusRingWidth)
                    : Border.all(color: on ? accent : const Color(0x00000000)),
              ),
              child: Text(
                widget.label,
                style: TextStyle(
                  fontSize: 12,
                  fontFamily: monoFont,
                  color: on ? theme.colorScheme.foreground : theme.colorScheme.mutedForeground,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
