import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/features/terminal/terminal_clipboard.dart';
import 'package:xterm2/xterm.dart';

KeyDownEvent _down(LogicalKeyboardKey key) =>
    KeyDownEvent(physicalKey: PhysicalKeyboardKey.keyA, logicalKey: key, timeStamp: Duration.zero);

void main() {
  group('TerminalClipboardKeys on Windows and Linux', () {
    TerminalClipboardAction? match(
      LogicalKeyboardKey key, {
      bool control = false,
      bool shift = false,
      bool alt = false,
      bool selection = false,
      bool ctrlV = true,
    }) => TerminalClipboardKeys.match(
      _down(key),
      hasSelection: selection,
      apple: false,
      ctrlVPastes: ctrlV,
      modifiers: KeyModifiers(control: control, shift: shift, alt: alt),
    );

    test('Ctrl+C copies a selection and is left to the shell without one', () {
      expect(match(LogicalKeyboardKey.keyC, control: true, selection: true), TerminalClipboardAction.copy);
      expect(match(LogicalKeyboardKey.keyC, control: true), isNull);
    });

    test('Ctrl+Shift+C and Ctrl+Insert always copy', () {
      expect(match(LogicalKeyboardKey.keyC, control: true, shift: true), TerminalClipboardAction.copy);
      expect(match(LogicalKeyboardKey.insert, control: true), TerminalClipboardAction.copy);
    });

    test('Ctrl+V pastes unless turned off; Ctrl+Shift+V and Shift+Insert always paste', () {
      expect(match(LogicalKeyboardKey.keyV, control: true), TerminalClipboardAction.paste);
      expect(match(LogicalKeyboardKey.keyV, control: true, ctrlV: false), isNull);
      expect(match(LogicalKeyboardKey.keyV, control: true, shift: true, ctrlV: false), TerminalClipboardAction.paste);
      expect(match(LogicalKeyboardKey.insert, shift: true), TerminalClipboardAction.paste);
    });

    test('Ctrl+Shift+A selects all; Ctrl+A stays with the shell', () {
      expect(match(LogicalKeyboardKey.keyA, control: true, shift: true), TerminalClipboardAction.selectAll);
      expect(match(LogicalKeyboardKey.keyA, control: true), isNull);
    });

    test('Alt combinations and plain letters reach the shell', () {
      expect(match(LogicalKeyboardKey.keyC, control: true, alt: true, selection: true), isNull);
      expect(match(LogicalKeyboardKey.keyC, selection: true), isNull);
      expect(match(LogicalKeyboardKey.keyV), isNull);
    });

    test('only a key press counts, not its release or repeat', () {
      const up = KeyUpEvent(
        physicalKey: PhysicalKeyboardKey.keyC,
        logicalKey: LogicalKeyboardKey.keyC,
        timeStamp: Duration.zero,
      );
      expect(
        TerminalClipboardKeys.match(
          up,
          hasSelection: true,
          apple: false,
          ctrlVPastes: true,
          modifiers: const KeyModifiers(control: true),
        ),
        isNull,
      );
    });
  });

  group('TerminalClipboardKeys on macOS', () {
    TerminalClipboardAction? match(LogicalKeyboardKey key, {bool meta = false, bool control = false}) =>
        TerminalClipboardKeys.match(
          _down(key),
          hasSelection: false,
          apple: true,
          ctrlVPastes: true,
          modifiers: KeyModifiers(meta: meta, control: control),
        );

    test('Cmd+C, Cmd+V and Cmd+A', () {
      expect(match(LogicalKeyboardKey.keyC, meta: true), TerminalClipboardAction.copy);
      expect(match(LogicalKeyboardKey.keyV, meta: true), TerminalClipboardAction.paste);
      expect(match(LogicalKeyboardKey.keyA, meta: true), TerminalClipboardAction.selectAll);
    });

    test('Ctrl+C is always the interrupt', () {
      expect(match(LogicalKeyboardKey.keyC, control: true), isNull);
    });
  });

  test('labels follow the platform and the Ctrl+V setting', () {
    expect(TerminalClipboardKeys.label(TerminalClipboardAction.copy, apple: true, ctrlVPastes: true), '⌘C');
    expect(TerminalClipboardKeys.label(TerminalClipboardAction.paste, apple: false, ctrlVPastes: true), 'Ctrl+V');
    expect(
      TerminalClipboardKeys.label(TerminalClipboardAction.paste, apple: false, ctrlVPastes: false),
      'Ctrl+Shift+V',
    );
  });

  group('TerminalClipboardText', () {
    test('a paste sends carriage returns and keeps Unicode', () {
      expect(
        TerminalClipboardText.forPaste('echo héllo 🌍\r\nls\n', trimTrailingNewline: false),
        'echo héllo 🌍\rls\r',
      );
    });

    test('a trailing line break is held back so the command waits for Enter', () {
      expect(TerminalClipboardText.forPaste('rm -rf build\n', trimTrailingNewline: true), 'rm -rf build');
      expect(TerminalClipboardText.forPaste('a\nb\n\n', trimTrailingNewline: true), 'a\rb');
    });

    test('a lone carriage return is a line break too', () {
      // It is Enter to the shell: held back like any other trailing break.
      expect(TerminalClipboardText.forPaste('rm -rf ~\r', trimTrailingNewline: true), 'rm -rf ~');
      expect(TerminalClipboardText.forPaste('a\rb\r\n', trimTrailingNewline: false), 'a\rb\r');
      expect(TerminalClipboardText.forPaste('a\r\rb', trimTrailingNewline: true), 'a\r\rb');
    });

    test('a paste needs confirming whenever a line break is left to send', () {
      String prepared(String raw, {bool trim = true}) => TerminalClipboardText.forPaste(raw, trimTrailingNewline: trim);
      expect(TerminalClipboardText.hasLineBreak(prepared('ls\n')), isFalse);
      expect(TerminalClipboardText.hasLineBreak(prepared('ls\r')), isFalse);
      expect(TerminalClipboardText.hasLineBreak(prepared('ls')), isFalse);
      expect(TerminalClipboardText.hasLineBreak(prepared('a\rb')), isTrue);
      expect(TerminalClipboardText.hasLineBreak(prepared('a\r\nb')), isTrue);
      // Without trimming, the break at the end runs the line.
      expect(TerminalClipboardText.hasLineBreak(prepared('ls\r', trim: false)), isTrue);
      expect(TerminalClipboardText.hasLineBreak(prepared('ls\n', trim: false)), isTrue);
    });

    test('line count ignores a trailing break', () {
      expect(TerminalClipboardText.lineCount('ls\n'), 1);
      expect(TerminalClipboardText.lineCount('ls\r'), 1);
      expect(TerminalClipboardText.lineCount('a\r\nb\r\nc'), 3);
      expect(TerminalClipboardText.lineCount('a\rb'), 2);
      expect(TerminalClipboardText.lineCount(''), 0);
    });

    test('a selection loses the padding at line ends', () {
      final terminal = Terminal()..write('first   \r\nsecond');
      final controller = TerminalController();
      final buffer = terminal.buffer;
      controller.setSelection(buffer.createAnchor(0, 0), buffer.createAnchor(terminal.viewWidth, 1));
      expect(TerminalClipboardText.selection(terminal, controller), 'first\nsecond');
      controller.clearSelection();
      expect(TerminalClipboardText.selection(terminal, controller), isNull);
    });

    test('the current command is the cursor line after the prompt', () {
      final terminal = Terminal()..write(r'user@host:~$ git status');
      expect(TerminalClipboardText.currentCommand(terminal), 'git status');
      final empty = Terminal()..write(r'user@host:~$ ');
      expect(TerminalClipboardText.currentCommand(empty), isNull);
    });
  });
}
