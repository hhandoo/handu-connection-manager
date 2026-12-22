import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/semantics.dart' show SemanticsService;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:xterm2/xterm.dart' show TerminalViewState;

import '../../../app/providers.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/platform/platform_info.dart';
import '../../../domain/entities/app_settings.dart';
import '../../../shared/layout.dart';
import '../../../shared/widgets/common.dart';
import '../../settings/app_lock.dart';
import '../../snippets/snippet_runner.dart' show renderSnippet;
import '../history/history_providers.dart';
import '../terminal_session.dart';
import 'completion_controller.dart';
import 'completion_engine.dart';

/// The suggestion list of [session], wired to the app's settings, lock,
/// command history and snippets.
CompletionController completionControllerFor(BuildContext context, TerminalSession session) =>
    CompletionController.of(session, () {
      final container = ProviderScope.containerOf(context, listen: false);
      return CompletionSources(
        mode: () => container.read(settingsProvider).autocompleteMode,
        locked: () => container.read(appLockProvider).locked,
        history: (id) => container.read(commandHistoryProvider).suggestionsFor(id),
        snippets: () => container.read(snippetsProvider.future),
      );
    });

/// How menus and hints show the suggestion shortcut: Control+Space on
/// every system, written the way the platform writes it ("⌃Space" on macOS).
String completionShortcutLabel() => PlatformInfo.isMacOS ? '⌃Space' : 'Ctrl+Space';

/// Ctrl+Space on every system: Cmd+Space is Spotlight on macOS.
bool isCompletionShortcut(KeyEvent e) =>
    e is KeyDownEvent &&
    e.logicalKey == LogicalKeyboardKey.space &&
    HardwareKeyboard.instance.isControlPressed &&
    !HardwareKeyboard.instance.isShiftPressed &&
    !HardwareKeyboard.instance.isAltPressed &&
    !HardwareKeyboard.instance.isMetaPressed;

/// Handles a key for the suggestion list before the terminal sees it, or
/// returns null to let it through.
///
/// * Ctrl+Space opens the list (when autocomplete is on and a list may
///   show here; otherwise Ctrl+Space goes to the program, as emacs wants).
/// * With the list opened on request: Up and Down move, Enter and Tab put
///   the suggestion on the line (never running it), Escape closes.
/// * Right at the end of the line puts the rest of the highlighted
///   suggestion on it.
/// * Any other key goes to the shell; Up, Down and Enter close a list that
///   only followed the typing.
KeyEventResult? handleCompletionKey(
  CompletionController c,
  KeyEvent e, {
  required Future<void> Function() accept,
  required AutocompleteMode mode,
}) {
  if (e is! KeyDownEvent && e is! KeyRepeatEvent) return null;
  if (mode == AutocompleteMode.off) return null;
  if (isCompletionShortcut(e)) {
    if (c.blocked != null) return null;
    unawaited(c.open());
    return KeyEventResult.handled;
  }
  if (!c.visible) return null;
  final key = e.logicalKey;
  if (key == LogicalKeyboardKey.arrowRight && c.pendingSuffix != null) {
    c.acceptSuffix();
    return KeyEventResult.handled;
  }
  if (!c.active) {
    if (key == LogicalKeyboardKey.escape) {
      c.close();
      return KeyEventResult.handled;
    }
    return null;
  }
  if (key == LogicalKeyboardKey.arrowDown) {
    c.move(1);
    return KeyEventResult.handled;
  }
  if (key == LogicalKeyboardKey.arrowUp) {
    c.move(-1);
    return KeyEventResult.handled;
  }
  if (key == LogicalKeyboardKey.enter || key == LogicalKeyboardKey.numpadEnter || key == LogicalKeyboardKey.tab) {
    unawaited(accept());
    return KeyEventResult.handled;
  }
  if (key == LogicalKeyboardKey.escape) {
    c.close();
    return KeyEventResult.handled;
  }
  return null;
}

/// Puts the suggestion on the line, asking for a snippet's placeholders.
Future<void> acceptCompletion(BuildContext context, CompletionController c, {Completion? chosen}) =>
    c.accept(chosen: chosen, fill: (snippet) => renderSnippet(context, snippet));

/// The list, drawn under the cursor (or above it near the bottom), inside a
/// terminal pane's stack.
class CompletionPopup extends StatefulWidget {
  const CompletionPopup({super.key, required this.controller, required this.viewKey, required this.onAccept});

  final CompletionController controller;
  final GlobalKey<TerminalViewState> viewKey;
  final void Function(Completion chosen) onAccept;

  @override
  State<CompletionPopup> createState() => _CompletionPopupState();
}

class _CompletionPopupState extends State<CompletionPopup> {
  static const _width = 440.0;
  static const _rowHeight = 30.0;

  CompletionController get controller => widget.controller;
  GlobalKey<TerminalViewState> get viewKey => widget.viewKey;
  void Function(Completion chosen) get onAccept => widget.onAccept;

  /// The suggestion last read out, so moving through the list tells a
  /// screen reader which one is chosen, once per change.
  Completion? _announced;

  @override
  void initState() {
    super.initState();
    controller.addListener(_announce);
  }

  @override
  void didUpdateWidget(CompletionPopup old) {
    super.didUpdateWidget(old);
    if (!identical(old.controller, controller)) {
      old.controller.removeListener(_announce);
      controller.addListener(_announce);
    }
  }

  @override
  void dispose() {
    controller.removeListener(_announce);
    super.dispose();
  }

  void _announce() {
    // Only a list opened on request is moved through; one that follows the
    // typing would talk over every key.
    final current = controller.active ? controller.current : null;
    if (current == null) {
      _announced = null;
      return;
    }
    if (identical(current, _announced) || !mounted) return;
    _announced = current;
    final n = controller.items.length;
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        '${current.label}, ${controller.selected + 1} of $n',
        Directionality.of(context),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      if (!controller.visible) return const SizedBox.shrink();
      return LayoutBuilder(
        builder: (context, constraints) {
          final placement = _place(context, constraints);
          if (placement == null) return const SizedBox.shrink();
          return Stack(
            children: [Positioned(left: placement.dx, top: placement.dy, width: _width, child: _list(context))],
          );
        },
      );
    },
  );

  Offset? _place(BuildContext context, BoxConstraints constraints) {
    final view = viewKey.currentState;
    final stack = context.findRenderObject();
    // Laid out together with this list: its size is not known yet, but its
    // position is (it fills the pane).
    if (view == null || stack is! RenderBox) return null;
    final render = view.renderTerminal;
    if (!render.attached) return null;
    final cursor = stack.globalToLocal(render.localToGlobal(render.cursorOffset));
    final line = render.lineHeight;
    final height = math.min(controller.items.length, 8) * _rowHeight + 34;
    final maxX = math.max(0.0, constraints.maxWidth - _width - 4);
    final x = cursor.dx.clamp(4.0, math.max(4.0, maxX)).toDouble();
    final below = cursor.dy + line + 2;
    final y = below + height > constraints.maxHeight ? math.max(4.0, cursor.dy - height - 2) : below;
    return Offset(x, y);
  }

  Widget _list(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    return Semantics(
      container: true,
      label: 'Suggestions',
      child: Container(
        constraints: const BoxConstraints(maxHeight: 8 * _rowHeight + 34),
        decoration: BoxDecoration(
          color: cs.popover,
          borderRadius: BorderRadius.circular(theme.radiusMd),
          border: Border.all(color: cs.border),
          boxShadow: [
            BoxShadow(color: Colors.black.withValues(alpha: 0.35), blurRadius: 16, offset: const Offset(0, 6)),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Flexible(
              child: ListView(
                shrinkWrap: true,
                padding: const EdgeInsets.all(3),
                children: [
                  for (final (i, c) in controller.items.indexed)
                    Semantics(
                      button: true,
                      selected: i == controller.selected,
                      label: c.label,
                      hint: c.detail,
                      onTap: () => onAccept(c),
                      excludeSemantics: true,
                      child: GestureDetector(
                        onTap: () => onAccept(c),
                        child: MouseRegion(
                          cursor: SystemMouseCursors.click,
                          onEnter: (_) => controller.select(i),
                          child: Container(
                            height: _rowHeight,
                            padding: const EdgeInsets.symmetric(horizontal: Space.sm),
                            decoration: BoxDecoration(
                              color: i == controller.selected ? cs.primary.withValues(alpha: 0.18) : null,
                              borderRadius: BorderRadius.circular(theme.radiusSm),
                            ),
                            child: Row(
                              children: [
                                Icon(
                                  c.kind == CompletionKind.history ? LucideIcons.history : LucideIcons.code,
                                  size: 12,
                                  color: cs.mutedForeground,
                                ),
                                const SizedBox(width: Space.sm),
                                Expanded(
                                  child: Text(
                                    c.label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: c.kind == CompletionKind.history ? monoFont : null,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                                if (c.detail != null) ...[
                                  const SizedBox(width: Space.sm),
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(maxWidth: 160),
                                    child: Text(
                                      c.detail!,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ).xSmall().muted(),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            // Key hints only where there is a keyboard to press them on.
            if (!Layout.isTouch(context))
              Container(
                padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: Space.xs + 2),
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: cs.border)),
                ),
                child: Wrap(
                  spacing: Space.md,
                  runSpacing: Space.xs,
                  children: controller.active
                      ? const [
                          _KeyTip(['↑', '↓'], 'choose'),
                          _KeyTip(['Enter', 'Tab'], 'insert, without running'),
                          _KeyTip(['Esc'], 'close'),
                        ]
                      : [
                          const _KeyTip(['→'], 'insert the rest'),
                          _KeyTip([completionShortcutLabel()], 'choose'),
                          const _KeyTip(['Esc'], 'close'),
                        ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Keys and what they do, for the list's footer: "[Esc] close".
class _KeyTip extends StatelessWidget {
  const _KeyTip(this.keys, this.action);
  final List<String> keys;
  final String action;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final k in keys) ...[KeyHint(k), const SizedBox(width: Space.xxs)],
      const SizedBox(width: Space.xxs),
      Text(action).xSmall().muted(),
    ],
  );
}

/// On a touch screen: the suggestions as chips above the key bar, and a
/// button that asks for them.
class CompletionChipRow extends ConsumerWidget {
  const CompletionChipRow({super.key, required this.session});
  final TerminalSession session;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mode = ref.watch(settingsProvider.select((s) => s.autocompleteMode));
    if (mode == AutocompleteMode.off) return const SizedBox.shrink();
    final c = completionControllerFor(context, session);
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: Listenable.merge([c, session]),
      builder: (context, _) {
        final items = c.visible ? c.items : const <Completion>[];
        // The key bar's button stands in for Ctrl+Space.
        if (items.isEmpty && c.blocked != null) return const SizedBox.shrink();
        return Container(
          height: 38,
          decoration: BoxDecoration(
            color: cs.card,
            border: Border(top: BorderSide(color: cs.border)),
          ),
          child: ExcludeFocus(
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
              children: [
                if (items.isEmpty)
                  GhostButton(
                    size: ButtonSize.small,
                    leading: const Icon(LucideIcons.sparkles, size: 14),
                    onPressed: () => unawaited(c.open()),
                    child: const Text('Suggest commands'),
                  )
                else
                  for (final item in items)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: OutlineButton(
                        size: ButtonSize.small,
                        density: ButtonDensity.dense,
                        leading: Icon(
                          item.kind == CompletionKind.history ? LucideIcons.history : LucideIcons.code,
                          size: 12,
                        ),
                        onPressed: () => unawaited(acceptCompletion(context, c, chosen: item)),
                        child: ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 220),
                          child: Text(item.label, maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                      ),
                    ),
              ],
            ),
          ),
        );
      },
    );
  }
}
