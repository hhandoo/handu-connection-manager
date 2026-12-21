import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';
import 'package:xterm2/xterm.dart' show TerminalKey;

import '../../../app/theme/app_theme.dart';
import '../../../shared/dialogs/app_dialogs.dart';
import '../autocomplete/completion_popup.dart';
import '../terminal_session.dart';
import '../workspace_controller.dart';
import 'terminal_workspace.dart';

/// Keys that an on-screen keyboard lacks but a shell needs.
///
/// Ctrl and Alt stay held until the next key, so Ctrl+C is two taps.
class TerminalKeyBar extends ConsumerWidget {
  const TerminalKeyBar({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(workspaceProvider);
    final session = ref.read(workspaceProvider.notifier).focusedSession;
    if (session == null) return const SizedBox.shrink();
    final cs = Theme.of(context).colorScheme;

    Widget key(String label, TerminalKey k, {bool repeat = false}) =>
        _Key(label: label, repeat: repeat, onPressed: () => session.pressKey(k));
    Widget arrow(IconData icon, String name, TerminalKey k) =>
        _Key(icon: icon, label: name, repeat: true, onPressed: () => session.pressKey(k));
    // Typed through the terminal so that a held Ctrl or Alt applies.
    Widget char(String c) => _Key(label: c, onPressed: () => session.terminal.textInput(c));

    final bar = Container(
      height: 46,
      decoration: BoxDecoration(
        color: cs.card,
        border: Border(top: BorderSide(color: cs.border)),
      ),
      // The bar must not take the focus: that would close the keyboard.
      child: ExcludeFocus(
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: 4),
          children: [
            key('Esc', TerminalKey.escape),
            key('Tab', TerminalKey.tab),
            _StickyKey(label: 'Ctrl', state: session.stickyCtrl),
            _StickyKey(label: 'Alt', state: session.stickyAlt),
            arrow(LucideIcons.arrowLeft, 'Left', TerminalKey.arrowLeft),
            arrow(LucideIcons.arrowDown, 'Down', TerminalKey.arrowDown),
            arrow(LucideIcons.arrowUp, 'Up', TerminalKey.arrowUp),
            arrow(LucideIcons.arrowRight, 'Right', TerminalKey.arrowRight),
            ListenableBuilder(
              listenable: session.controller,
              builder: (context, _) => session.controller.selection == null
                  ? const SizedBox.shrink()
                  : _Key(
                      icon: LucideIcons.copy,
                      label: 'Copy',
                      highlight: true,
                      onPressed: () => _copy(context, session),
                    ),
            ),
            _Key(
              icon: LucideIcons.clipboardPaste,
              label: 'Paste',
              onPressed: () => unawaited(pasteIntoTerminal(context, ref, session)),
            ),
            for (final c in const ['/', '-', '|', '~', '_', r'$', '*', '&']) char(c),
            key('Home', TerminalKey.home),
            key('End', TerminalKey.end),
            key('PgUp', TerminalKey.pageUp, repeat: true),
            key('PgDn', TerminalKey.pageDown, repeat: true),
            key('Del', TerminalKey.delete, repeat: true),
            for (final (i, k) in const [
              TerminalKey.f1,
              TerminalKey.f2,
              TerminalKey.f3,
              TerminalKey.f4,
              TerminalKey.f5,
              TerminalKey.f6,
              TerminalKey.f7,
              TerminalKey.f8,
              TerminalKey.f9,
              TerminalKey.f10,
              TerminalKey.f11,
              TerminalKey.f12,
            ].indexed)
              key('F${i + 1}', k),
          ],
        ),
      ),
    );
    // Suggestions sit above the keys, as chips (autocomplete on a phone).
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        CompletionChipRow(key: ValueKey(session.id), session: session),
        bar,
      ],
    );
  }

  Future<void> _copy(BuildContext context, TerminalSession session) async {
    final selection = session.controller.selection;
    if (selection == null) return;
    await Clipboard.setData(ClipboardData(text: session.terminal.buffer.getText(selection)));
    session.controller.clearSelection();
    if (context.mounted) showSuccess(context, 'Copied');
  }
}

class _StickyKey extends StatelessWidget {
  const _StickyKey({required this.label, required this.state});
  final String label;
  final ValueNotifier<bool> state;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
    valueListenable: state,
    builder: (context, held, _) => Semantics(
      toggled: held,
      child: _Key(label: label, highlight: held, onPressed: () => state.value = !held),
    ),
  );
}

class _Key extends StatefulWidget {
  const _Key({required this.label, this.icon, required this.onPressed, this.repeat = false, this.highlight = false});
  final String label;
  final IconData? icon;
  final VoidCallback onPressed;

  /// Holding the key presses it again and again, as on a real keyboard.
  final bool repeat;
  final bool highlight;

  @override
  State<_Key> createState() => _KeyState();
}

class _KeyState extends State<_Key> {
  Timer? _timer;
  bool _down = false;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _release() {
    _timer?.cancel();
    if (mounted && _down) setState(() => _down = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final fg = widget.highlight ? cs.primaryForeground : cs.foreground;
    return Semantics(
      button: true,
      label: widget.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (_) => setState(() => _down = true),
        onTapCancel: _release,
        onTapUp: (_) => _release(),
        onTap: () {
          unawaited(HapticFeedback.selectionClick());
          widget.onPressed();
        },
        onLongPressStart: widget.repeat
            ? (_) {
                widget.onPressed();
                setState(() => _down = true);
                _timer = Timer.periodic(const Duration(milliseconds: 70), (_) => widget.onPressed());
              }
            : null,
        onLongPressEnd: widget.repeat ? (_) => _release() : null,
        onLongPressCancel: widget.repeat ? _release : null,
        child: Container(
          constraints: const BoxConstraints(minWidth: 42),
          margin: const EdgeInsets.symmetric(horizontal: 2),
          padding: const EdgeInsets.symmetric(horizontal: Space.sm),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: widget.highlight ? cs.primary : (_down ? cs.border : cs.muted),
            borderRadius: BorderRadius.circular(theme.radiusMd),
          ),
          child: widget.icon != null
              ? Icon(widget.icon, size: 17, color: fg)
              : Text(
                  widget.label,
                  style: TextStyle(fontSize: 13, color: fg, fontFamily: monoFont, package: monoPackage),
                ),
        ),
      ),
    );
  }
}
