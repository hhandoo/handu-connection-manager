import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:xterm2/xterm.dart' show MouseMode;

import '../../../domain/entities/app_settings.dart';
import '../../../domain/entities/snippet.dart';
import '../../snippets/snippet_runner.dart' show withoutControlCharacters;
import '../history/command_history_repository.dart';
import '../history/history_providers.dart' show historyConnectionId;
import '../terminal_session.dart';
import 'completion_engine.dart';

/// Where the suggestions for a session come from, and the settings they
/// follow. Read at each use, so changes apply at once.
class CompletionSources {
  const CompletionSources({
    required this.mode,
    required this.locked,
    required this.history,
    required this.snippets,
    this.clock = DateTime.now,
  });

  final AutocompleteMode Function() mode;
  final bool Function() locked;

  /// The session's remembered commands, empty when history is off for it.
  final Future<List<HistoryEntry>> Function(String? connectionId) history;
  final Future<List<CommandSnippet>> Function() snippets;
  final DateTime Function() clock;
}

/// The suggestion list of one terminal session: when it may show, what it
/// holds, and putting the chosen one on the command line.
///
/// Nothing reaches the server until the user accepts a suggestion, and then
/// only its text, never Enter: the user still runs the line.
///
/// It shows only at a shell prompt the [CommandCapture] trusts; never while
/// a full-screen program runs, the program asked for the mouse, a password
/// prompt is on the line, or the app is locked. In
/// [AutocompleteMode.onDemand] it opens on request (Ctrl+Space, the key
/// bar's button) and takes the arrow keys; in [AutocompleteMode.whileTyping]
/// it follows typing without taking any key but Right (which accepts the
/// rest of the first suggestion) until the user asks for it.
class CompletionController extends ChangeNotifier {
  CompletionController(this.session, this.sources) {
    session.addInputListener(_onUserInput);
    session.terminal.addListener(_onScreen);
  }

  final TerminalSession session;
  final CompletionSources sources;

  static final _all = Expando<CompletionController>();

  /// The controller of [session], made on first use with [sources].
  static CompletionController of(TerminalSession session, CompletionSources Function() sources) =>
      _all[session] ??= CompletionController(session, sources());

  List<Completion> _items = const [];
  int _selected = 0;
  bool _visible = false;
  bool _active = false;
  bool _disposed = false;

  /// The user typed since the line started (or since a suggestion went in):
  /// while typing, only then does the list follow the line.
  bool _typed = false;
  String? _shownFor;
  Timer? _refresh;
  int _generation = 0;

  List<Completion> get items => _items;
  int get selected => _selected;
  bool get visible => _visible && _items.isNotEmpty;

  /// Opened on request: the arrow keys, Enter and Tab work the list.
  bool get active => visible && _active;
  Completion? get current => visible ? _items[_selected] : null;

  /// The line being typed when the list was last filled.
  String get input => _shownFor ?? '';

  /// Why no list may show now, or null when one may.
  static String? blockedReason(TerminalSession s, {required AutocompleteMode mode, required bool locked}) {
    if (mode == AutocompleteMode.off) return 'Autocomplete is off';
    if (locked) return 'The app is locked';
    if (s.status != TerminalStatus.connected) return 'Not connected';
    final t = s.terminal;
    if (t.isUsingAltBuffer) return 'A full-screen program is running';
    if (t.mouseMode != MouseMode.none) return 'The program uses the mouse';
    if (s.capture.inSecretPrompt) return 'A password prompt is on the line';
    if (!s.capture.hasPrompt) return 'Not at a shell prompt';
    return null;
  }

  String? get blocked => blockedReason(session, mode: sources.mode(), locked: sources.locked());

  /// Opens the list for the line as it is (Ctrl+Space). Returns false when
  /// it may not show here.
  Future<bool> open() async {
    if (blocked != null) {
      close();
      return false;
    }
    _active = true;
    await _fill(force: true);
    return visible;
  }

  void close() {
    _refresh?.cancel();
    _generation++;
    final was = _visible;
    _visible = false;
    _active = false;
    _items = const [];
    _selected = 0;
    _shownFor = null;
    if (was && !_disposed) notifyListeners();
  }

  void move(int delta) {
    if (!visible) return;
    _selected = (_selected + delta) % _items.length;
    if (_selected < 0) _selected += _items.length;
    notifyListeners();
  }

  void select(int index) {
    if (!visible || index < 0 || index >= _items.length) return;
    _selected = index;
    notifyListeners();
  }

  /// Whether the cursor is at the end of the line typed, where suggestions
  /// can be added or the line replaced.
  bool get cursorAtEnd {
    final buffer = session.terminal.buffer;
    return buffer.currentLine.getText(buffer.cursorX).trim().isEmpty;
  }

  /// What Right at the end of the line would add: the rest of the
  /// highlighted suggestion when it continues the line.
  String? get pendingSuffix {
    final c = current;
    if (c == null || !cursorAtEnd) return null;
    final line = session.capture.currentInput;
    if (line == null) return null;
    return c.suffixAfter(line);
  }

  /// Puts the rest of the highlighted suggestion on the line (Right).
  bool acceptSuffix() {
    final suffix = pendingSuffix;
    if (suffix == null || blocked != null) return false;
    _insert(suffix);
    close();
    return true;
  }

  /// Puts the highlighted suggestion (or [chosen]) on the command line,
  /// without Enter. A snippet with placeholders is filled in through
  /// [fill] first; it returns null when the user cancels.
  ///
  /// When the suggestion continues the line, the rest is typed; otherwise
  /// the line is erased with Backspace (only when the cursor is at its end)
  /// and the suggestion typed. Returns whether anything was sent.
  Future<bool> accept({Completion? chosen, Future<String?> Function(CommandSnippet snippet)? fill}) async {
    final c = chosen ?? current;
    if (c == null) return false;
    close();
    var text = c.text;
    if (c.hasPlaceholders) {
      if (fill == null) return false;
      final filled = await fill(c.snippet!);
      if (filled == null) return false;
      text = filled;
    }
    text = withoutControlCharacters(text);
    // A line break would run the line: never inserted from here.
    if (text.isEmpty || text.contains('\n') || text.contains('\t')) return false;
    // The screen may have changed meanwhile (a dialog was open).
    if (blocked != null) return false;
    final line = session.capture.currentInput ?? '';
    if (text.startsWith(line)) {
      final rest = text.substring(line.length);
      if (rest.isNotEmpty) _insert(rest);
      return rest.isNotEmpty;
    }
    if (!cursorAtEnd) return false;
    _insert('${'\x7f' * line.runes.length}$text');
    return true;
  }

  /// True while a suggestion is being sent: that is not typing.
  bool _inserting = false;

  void _insert(String text) {
    _inserting = true;
    try {
      session.sendText(text);
    } finally {
      _inserting = false;
      _typed = false;
    }
  }

  // ----------------------------------------------------------- following

  void _onUserInput(String data) {
    if (_disposed || _inserting) return;
    final printable = !RegExp(r'[\x00-\x08\x0a-\x1f]').hasMatch(data);
    if (data == '\x7f' || data == '\b' || (printable && !data.startsWith('\x1b'))) {
      _typed = true;
      _scheduleRefresh();
      return;
    }
    // Enter, Ctrl+C, the arrow keys, Tab: the line is the shell's again.
    _typed = false;
    close();
  }

  void _onScreen() {
    if (_disposed || _refresh != null && _refresh!.isActive) return;
    if (_visible || (_typed && sources.mode() == AutocompleteMode.whileTyping)) _scheduleRefresh();
  }

  void _scheduleRefresh() {
    if (!_visible && sources.mode() != AutocompleteMode.whileTyping) return;
    _refresh?.cancel();
    // After the echo of the key has come back.
    _refresh = Timer(const Duration(milliseconds: 60), () => unawaited(_fill(force: false)));
  }

  Future<void> _fill({required bool force}) async {
    if (_disposed) return;
    if (blocked != null) {
      close();
      return;
    }
    final line = session.capture.currentInput;
    if (line == null) {
      close();
      return;
    }
    if (!force && line == _shownFor && _visible) return;
    // While typing, a list shows only for something typed.
    if (!_active && (line.trim().isEmpty || !_typed)) {
      close();
      return;
    }
    final generation = ++_generation;
    final history = await sources.history(historyConnectionId(session));
    final snippets = await sources.snippets();
    if (_disposed || generation != _generation) return;
    if (blocked != null) {
      close();
      return;
    }
    final items = CompletionEngine.suggest(input: line, history: history, snippets: snippets, now: sources.clock());
    final previous = current?.text;
    _items = items;
    _shownFor = line;
    _visible = items.isNotEmpty;
    if (!_visible) _active = false;
    final keep = previous == null ? -1 : items.indexWhere((c) => c.text == previous);
    _selected = keep < 0 ? 0 : keep;
    notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _refresh?.cancel();
    session.removeInputListener(_onUserInput);
    session.terminal.removeListener(_onScreen);
    if (identical(_all[session], this)) _all[session] = null;
    super.dispose();
  }
}
