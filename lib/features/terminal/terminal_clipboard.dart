import 'package:flutter/services.dart';
import 'package:xterm2/xterm.dart' show Terminal, TerminalController;

/// What a clipboard key does in a terminal.
enum TerminalClipboardAction { copy, paste, selectAll }

/// The modifier keys held with a key press.
class KeyModifiers {
  const KeyModifiers({this.control = false, this.shift = false, this.alt = false, this.meta = false});

  factory KeyModifiers.current() {
    final k = HardwareKeyboard.instance;
    return KeyModifiers(
      control: k.isControlPressed,
      shift: k.isShiftPressed,
      alt: k.isAltPressed,
      meta: k.isMetaPressed,
    );
  }

  final bool control;
  final bool shift;
  final bool alt;
  final bool meta;
}

/// The terminal's clipboard keys, decided before the key reaches the shell.
///
/// On macOS Cmd+C, Cmd+V and Cmd+A, which a shell never sees. On Windows and
/// Linux:
/// * Ctrl+C copies when text is selected and is the interrupt (SIGINT)
///   otherwise, so a selection never swallows an interrupt for long: the
///   copy clears it and the next Ctrl+C reaches the shell.
/// * Ctrl+Shift+C and Ctrl+Insert always copy.
/// * Ctrl+V pastes unless [ctrlVPastes] is off; Ctrl+Shift+V and
///   Shift+Insert always paste.
/// * Ctrl+Shift+A selects everything.
class TerminalClipboardKeys {
  const TerminalClipboardKeys._();

  static TerminalClipboardAction? match(
    KeyEvent event, {
    required bool hasSelection,
    required bool apple,
    required bool ctrlVPastes,
    KeyModifiers? modifiers,
  }) {
    if (event is! KeyDownEvent) return null;
    final m = modifiers ?? KeyModifiers.current();
    final key = event.logicalKey;
    if (apple) {
      if (!m.meta || m.control || m.alt || m.shift) return null;
      if (key == LogicalKeyboardKey.keyC) return TerminalClipboardAction.copy;
      if (key == LogicalKeyboardKey.keyV) return TerminalClipboardAction.paste;
      if (key == LogicalKeyboardKey.keyA) return TerminalClipboardAction.selectAll;
      return null;
    }
    if (m.meta || m.alt) return null;
    if (key == LogicalKeyboardKey.insert) {
      if (m.control && !m.shift) return TerminalClipboardAction.copy;
      if (m.shift && !m.control) return TerminalClipboardAction.paste;
      return null;
    }
    if (!m.control) return null;
    if (key == LogicalKeyboardKey.keyC) {
      if (m.shift || hasSelection) return TerminalClipboardAction.copy;
      return null;
    }
    if (key == LogicalKeyboardKey.keyV) {
      if (m.shift || ctrlVPastes) return TerminalClipboardAction.paste;
      return null;
    }
    if (key == LogicalKeyboardKey.keyA && m.shift) return TerminalClipboardAction.selectAll;
    return null;
  }

  /// Label for a shortcut in a tooltip or menu ("Ctrl+Shift+C", "⌘C").
  static String label(TerminalClipboardAction action, {required bool apple, required bool ctrlVPastes}) {
    if (apple) {
      return switch (action) {
        TerminalClipboardAction.copy => '⌘C',
        TerminalClipboardAction.paste => '⌘V',
        TerminalClipboardAction.selectAll => '⌘A',
      };
    }
    return switch (action) {
      TerminalClipboardAction.copy => 'Ctrl+C',
      TerminalClipboardAction.paste => ctrlVPastes ? 'Ctrl+V' : 'Ctrl+Shift+V',
      TerminalClipboardAction.selectAll => 'Ctrl+Shift+A',
    };
  }
}

/// Text handling for the terminal clipboard, kept free of widgets.
class TerminalClipboardText {
  const TerminalClipboardText._();

  /// Prepares clipboard text for the shell: every line ending (`\r\n`, `\n`
  /// or a lone `\r`) becomes the carriage return a terminal sends for Enter,
  /// and the line breaks at the end are dropped when [trimTrailingNewline]
  /// so the last line waits for Enter. Every other character, Unicode
  /// included, is kept as it is.
  static String forPaste(String text, {required bool trimTrailingNewline}) {
    var t = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    if (trimTrailingNewline) {
      while (t.endsWith('\n')) {
        t = t.substring(0, t.length - 1);
      }
    }
    return t.replaceAll('\n', '\r');
  }

  /// Whether text prepared by [forPaste] holds a line break, which may run
  /// a command, so the paste needs confirming.
  static bool hasLineBreak(String prepared) => prepared.contains('\r') || prepared.contains('\n');

  /// Lines a paste would send; a trailing break does not start a new one.
  static int lineCount(String text) {
    final t = text.replaceAll('\r\n', '\n').replaceAll('\r', '\n');
    if (t.isEmpty) return 0;
    final breaks = '\n'.allMatches(t).length;
    return t.endsWith('\n') ? breaks : breaks + 1;
  }

  /// The selected text, or null when nothing is selected. Trailing spaces
  /// that only pad a line to the terminal's width are removed.
  static String? selection(Terminal terminal, TerminalController controller) {
    final range = controller.selection;
    if (range == null) return null;
    final raw = terminal.buffer.getText(range);
    final lines = raw.split('\n').map((l) => l.trimRight()).toList();
    final text = lines.join('\n');
    return text.isEmpty ? null : text;
  }

  /// The line the cursor is on, without the prompt: everything after the
  /// last `$ `, `# `, `> ` or `% ` before the cursor. Null when the line is
  /// empty or no prompt can be found.
  static String? currentCommand(Terminal terminal) {
    final buffer = terminal.buffer;
    final y = buffer.absoluteCursorY;
    if (y < 0 || y >= buffer.lines.length) return null;
    final text = buffer.lines[y].getText().trimRight();
    final match = RegExp(r'^.*?[$#>%] (.*)$').firstMatch(text);
    final command = match?.group(1)?.trim();
    return (command == null || command.isEmpty) ? null : command;
  }
}
