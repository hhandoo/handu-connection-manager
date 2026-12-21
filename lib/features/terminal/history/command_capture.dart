import 'dart:async';
import 'dart:convert';

import 'package:xterm2/xterm.dart';

import '../../../core/security/redaction.dart';

/// Works out, from the screen, the command line the user is typing at a
/// shell prompt, and reports each line when Enter runs it.
///
/// The shell, not the app, edits the line (history, Tab completion, cursor
/// keys), so the line is read back from the screen rather than rebuilt from
/// keystrokes. Where the input starts is known in one of two ways:
/// * **Shell marks**: a shell set up for OSC 133 (FinalTerm) marks the
///   prompt (`A`), the start of the input (`B`) and the start of the
///   command's output (`C`). Once a mark has been seen, only marks count.
/// * **Screen anchor**: otherwise, when the user starts typing on a line
///   that ends in a prompt character (`$`, `#`, `%`, `>`, `❯`), the cursor's
///   place is taken as the start of the input.
///
/// When unsure it records nothing. A line is never reported:
/// * while a full-screen program (alternate screen) runs;
/// * when what was typed did not appear on the screen (passwords);
/// * after a password, passphrase, PIN or one-time code prompt;
/// * when it starts with a space (as shells' `ignorespace`);
/// * when [redactKnown] would change it (it looks like it holds a secret);
/// * when it is longer than [maxBytes] or holds a line break.
///
/// Feed it everything sent to the other end that the user typed or pasted
/// with [userInput], before it is sent.
class CommandCapture {
  CommandCapture(this.terminal, {this.onCommand, this._echoWait = const Duration(seconds: 1)}) {
    _previousSemanticPrompt = terminal.onSemanticPrompt;
    terminal.onSemanticPrompt = _onSemanticPrompt;
    terminal.addListener(_onScreenChanged);
  }

  final Terminal terminal;

  /// Called with each command line that Enter ran and that passed every
  /// rule above.
  void Function(String command)? onCommand;

  /// The longest line reported, in UTF-8 bytes.
  static const maxBytes = 4096;

  /// Text left of the cursor that makes a line a shell prompt.
  static final promptPattern = RegExp(r'[$#%>❯»]\s?$');

  /// Text left of the cursor that asks for something secret.
  static final secretPromptPattern = RegExp(
    r'(pass(word|phrase|code)?|\bpin\b|\botp\b|one[- ]time|verification code|authenticat\w*\s+code|'
    r'2fa|two[- ]factor|token|secret)[^\n]*[:?]\s*$',
    caseSensitive: false,
  );

  final Duration _echoWait;
  void Function(TerminalSemanticPromptState state)? _previousSemanticPrompt;

  /// True once the shell has sent an OSC 133 mark.
  bool _shellMarks = false;

  /// Where the input starts, on the main screen.
  _InputStart? _start;

  /// The prompt text left of [_start] when it was placed (anchor mode), to
  /// notice the line being redrawn somewhere else.
  String? _promptText;

  /// What was typed since [_start], while it was only printable text; null
  /// once an editing key (cursor keys, Tab, Backspace, Ctrl+…) was used.
  StringBuffer? _typed = StringBuffer();

  /// What the screen showed after [_start] when plain typing began: a line
  /// the shell redrew (with shell marks) before the user typed more.
  String? _base;

  /// A paste or snippet with a line break went into this line.
  bool _hadLineBreak = false;

  /// The line was started at a secret prompt.
  bool _secret = false;

  _PendingLine? _pending;
  bool _disposed = false;

  /// Whether the shell sends OSC 133 marks.
  bool get usesShellMarks => _shellMarks;

  /// Whether the cursor is at a shell prompt the capture trusts: the main
  /// screen, not a secret prompt, and (with shell marks) in the input part.
  bool get hasPrompt {
    if (terminal.isUsingAltBuffer || inSecretPrompt) return false;
    if (_shellMarks) {
      return terminal.semanticPromptState.content == TerminalSemanticPromptContent.input && _validStart() != null;
    }
    return _validStart() != null || _atPromptEnd();
  }

  /// Whether the line under the cursor asks for a password, passphrase, PIN
  /// or one-time code.
  bool get inSecretPrompt {
    if (terminal.isUsingAltBuffer) return false;
    // Once typing has begun, only the prompt counts, not what was typed.
    if (_validStart() != null) return _secret;
    return secretPromptPattern.hasMatch(_leftOfCursor());
  }

  /// The command line being typed, as the screen shows it, or null when
  /// there is no prompt the capture trusts.
  String? get currentInput {
    if (!hasPrompt) return null;
    final start = _validStart();
    if (start == null) return '';
    return _readFrom(start);
  }

  /// Takes what the user typed or pasted, before it is sent. [data] is what
  /// the terminal sends: text, control characters and escape sequences.
  void userInput(String data) {
    if (_disposed || data.isEmpty) return;
    if (terminal.isUsingAltBuffer) {
      _reset();
      return;
    }
    final paste = _bracketedPaste(data);
    if (paste != null) {
      _beginIfAtPrompt();
      if (paste.contains('\r') || paste.contains('\n')) _hadLineBreak = true;
      _type(paste);
      return;
    }
    // A single Enter runs the line.
    if (data == '\r' || data == '\n' || data == '\r\n') {
      _enter();
      return;
    }
    // Several characters with a line break: a paste or snippet that runs
    // more than one line. None of it is recorded.
    if (data.contains('\r') || data.contains('\n')) {
      _reset();
      _hadLineBreak = true;
      return;
    }
    _beginIfAtPrompt();
    if (_isPrintable(data)) {
      _type(data);
    } else if (data == '\x03' || data == '\x04') {
      // Ctrl+C drops the line; Ctrl+D on an empty line ends the shell.
      _reset();
    } else {
      _typed = null;
      _base = null;
    }
  }

  void _type(String text) {
    final typed = _typed;
    if (typed == null) return;
    if (typed.isEmpty && _base == null) {
      final start = _validStart();
      _base = start == null ? '' : _readFrom(start);
    }
    typed.write(text);
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _pending?.cancel();
    _pending = null;
    _clearStart();
    terminal.removeListener(_onScreenChanged);
    if (terminal.onSemanticPrompt == _onSemanticPrompt) terminal.onSemanticPrompt = _previousSemanticPrompt;
  }

  // ------------------------------------------------------------------ marks

  void _onSemanticPrompt(TerminalSemanticPromptState state) {
    _previousSemanticPrompt?.call(state);
    if (_disposed) return;
    _shellMarks = true;
    // Any mark after Enter (normally C, the output) means the shell has
    // taken the line: what the screen shows now is what it ran.
    final line = _pending;
    if (line != null) {
      line.shellReacted = true;
      if (_check(line, last: false)) _pending = null;
    }
    switch (state.content) {
      case TerminalSemanticPromptContent.prompt:
        _reset();
      case TerminalSemanticPromptContent.input:
        if (terminal.isUsingAltBuffer) return;
        _reset();
        _start = _InputStart.atCursor(terminal.buffer);
        _secret = secretPromptPattern.hasMatch(_leftOfCursor());
      case TerminalSemanticPromptContent.output:
        // The command started; an Enter already took the line.
        break;
    }
  }

  // ---------------------------------------------------------- anchor mode

  /// Places the start of the input at the cursor, if this is a prompt.
  void _beginIfAtPrompt() {
    if (_shellMarks || _validStart() != null) return;
    _reset();
    final left = _leftOfCursor();
    if (secretPromptPattern.hasMatch(left)) {
      _start = _InputStart.atCursor(terminal.buffer);
      _promptText = left;
      _secret = true;
      return;
    }
    if (!_atPromptEnd()) return;
    _start = _InputStart.atCursor(terminal.buffer);
    _promptText = left;
  }

  /// The cursor is right after a prompt, with nothing typed after it.
  bool _atPromptEnd() {
    if (terminal.isUsingAltBuffer) return false;
    final buffer = terminal.buffer;
    final line = buffer.currentLine;
    if (line.getText(buffer.cursorX).trim().isNotEmpty) return false;
    final left = _leftOfCursor();
    return left.trim().isNotEmpty && promptPattern.hasMatch(left) && !secretPromptPattern.hasMatch(left);
  }

  String _leftOfCursor() {
    final buffer = terminal.buffer;
    return buffer.currentLine.getText(0, buffer.cursorX);
  }

  // ------------------------------------------------------------------ Enter

  void _enter() {
    final start = _validStart();
    final line = _PendingLine(
      start: start,
      typed: _typed == null ? null : '${_base ?? ''}$_typed',
      skip: start == null || _secret || _hadLineBreak || terminal.isUsingAltBuffer || (_shellMarks && !hasPrompt),
    );
    // The anchor now belongs to the pending line.
    _start = null;
    _promptText = null;
    _typed = StringBuffer();
    _base = null;
    _hadLineBreak = false;
    _secret = false;
    _pending?.cancel();
    _pending = null;
    if (line.skip) {
      line.cancel();
      return;
    }
    if (_check(line, last: false)) return;
    // The echo of the last keys has not arrived yet: wait for it.
    _pending = line..timer = Timer(_echoWait, () => _settle(line));
  }

  void _onScreenChanged() {
    final line = _pending;
    if (line != null && _check(line, last: false)) _pending = null;
  }

  void _settle(_PendingLine line) {
    if (!identical(_pending, line)) return;
    _pending = null;
    _check(line, last: true);
  }

  /// Reports [line] once the screen shows it. Returns true when it is done
  /// with: reported, or given up because it can no longer be trusted.
  bool _check(_PendingLine line, {required bool last}) {
    final start = line.start;
    if (start == null || !start.valid(terminal.buffer)) {
      line.cancel();
      return true;
    }
    final shown = _readFrom(start);
    final typed = line.typed;
    String? command;
    if (typed != null && typed.isNotEmpty) {
      // Only printable keys: the screen must show exactly them (a shell may
      // show a suggestion after them, which Enter does not run).
      if (shown.startsWith(typed)) {
        command = typed.trimRight();
      } else if (!last && typed.startsWith(shown)) {
        return false;
      }
    } else {
      // After an editing key (or with nothing typed) the screen at the
      // moment of Enter may not yet show the keys typed last, or may show a
      // history entry the shell is still replacing. The line is read only
      // once the shell has taken it: a shell mark, or the cursor gone to
      // the next line. Shells clear an autosuggestion when they take the
      // line, so none is read then. Otherwise nothing is recorded.
      if (!line.shellReacted && !_cursorLeft(start)) {
        if (!last) return false;
      } else if (shown.isNotEmpty) {
        command = shown;
      }
    }
    line.cancel();
    if (command != null) _report(command);
    return true;
  }

  void _report(String command) {
    if (command.trim().isEmpty) return;
    if (command.startsWith(' ') || command.startsWith('\t')) return;
    if (command.contains('\n') || command.contains('\r')) return;
    if (utf8.encode(command).length > maxBytes) return;
    if (redactKnown(command, const []) != command) return;
    onCommand?.call(command);
  }

  // ---------------------------------------------------------------- helpers

  /// [_start] while it still points at the line the input began on.
  ///
  /// In anchor mode a shell may redraw the prompt and the input on another
  /// line (bash after listing Tab completions, Ctrl+L). When the cursor's
  /// line starts with the same prompt, the start moves there and the line
  /// is read from the screen from then on; otherwise it is dropped.
  _InputStart? _validStart() {
    final start = _start;
    if (start == null) return null;
    final buffer = terminal.buffer;
    if (!start.valid(buffer)) {
      _clearStart();
      return null;
    }
    final prompt = _promptText;
    if (prompt == null) return start;
    final (first, last) = _logicalLine(start.y);
    final cursorY = buffer.absoluteCursorY;
    if (buffer.lines[start.y].getText(0, start.x) == prompt && cursorY >= first && cursorY <= last) return start;
    if (terminal.isUsingAltBuffer) return null;
    // Redrawn: look for the prompt on the cursor's line.
    final (cursorFirst, _) = _logicalLine(cursorY);
    final x = start.x;
    _clearStart();
    if (buffer.lines[cursorFirst].getText(0, x) != prompt) return null;
    _start = _InputStart(buffer.createAnchor(0, cursorFirst), x);
    _promptText = prompt;
    _typed = null;
    _base = null;
    return _start;
  }

  /// Whether the cursor is past the wrapped line that [start] is on.
  bool _cursorLeft(_InputStart start) {
    final (_, last) = _logicalLine(start.y);
    return terminal.buffer.absoluteCursorY > last;
  }

  /// The first and last buffer line of the wrapped line that holds [y].
  (int, int) _logicalLine(int y) {
    final lines = terminal.buffer.lines;
    var first = y;
    while (first > 0 && lines[first].isWrapped) {
      first--;
    }
    var last = y;
    while (last + 1 < lines.length && lines[last + 1].isWrapped) {
      last++;
    }
    return (first, last);
  }

  /// The text from [start] to the end of its line, following wrapped lines.
  String _readFrom(_InputStart start) {
    final lines = terminal.buffer.lines;
    var y = start.y;
    final text = StringBuffer(lines[y].getText(start.x));
    while (y + 1 < lines.length && lines[y + 1].isWrapped) {
      y++;
      text.write(lines[y].getText());
    }
    return text.toString().trimRight();
  }

  void _reset() {
    _clearStart();
    _typed = StringBuffer();
    _base = null;
    _hadLineBreak = false;
    _secret = false;
  }

  void _clearStart() {
    _start?.dispose();
    _start = null;
    _promptText = null;
  }

  static String? _bracketedPaste(String data) {
    const open = '\x1b[200~';
    const close = '\x1b[201~';
    if (!data.startsWith(open) || !data.endsWith(close)) return null;
    return data.substring(open.length, data.length - close.length);
  }

  static bool _isPrintable(String data) {
    for (final c in data.runes) {
      if (c < 0x20 || c == 0x7f || (c >= 0x80 && c < 0xa0)) return false;
    }
    return true;
  }
}

/// Where the input starts: a column on a screen line. The line is followed
/// with an anchor at its first cell, the column is kept apart: an anchor at
/// the column itself would move when the shell inserts characters there
/// (bash does, for text typed after Ctrl+A) and go when it deletes them.
class _InputStart {
  _InputStart(this.anchor, this.x);

  factory _InputStart.atCursor(Buffer buffer) =>
      _InputStart(buffer.createAnchor(0, buffer.absoluteCursorY), buffer.cursorX);

  final CellAnchor anchor;
  final int x;

  int get y => anchor.y;

  /// The line is still in [buffer], where it was.
  bool valid(Buffer buffer) => anchor.attached && buffer.ownsAnchor(anchor);

  void dispose() => anchor.dispose();
}

class _PendingLine {
  _PendingLine({required this.start, required this.typed, required this.skip});
  final _InputStart? start;
  final String? typed;
  final bool skip;
  Timer? timer;

  /// A shell mark arrived after Enter.
  bool shellReacted = false;

  void cancel() {
    timer?.cancel();
    start?.dispose();
  }
}
