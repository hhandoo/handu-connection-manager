import 'dart:async';
import 'dart:convert';

import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:logging/logging.dart';
import 'package:xterm2/xterm.dart';

import '../../core/errors/app_exception.dart';
import '../../core/logging/app_logger.dart';
import '../../core/platform/platform_info.dart';
import '../../domain/protocols/reconnect_policy.dart';
import '../ssh/connection_manager.dart';
import '../ssh/ssh_connection.dart';
import '../ssh/ssh_connector.dart';
import '../ssh/ssh_interaction.dart';
import '../ssh/ssh_target.dart';

final _log = Logger('terminal');

enum TerminalStatus { connecting, connected, exited, disconnected, failed }

/// The xterm [Terminal] of a session, with what the remote program may do
/// limited, since any output can carry the requests, a file shown with `cat`
/// included:
/// * it may set the clipboard only while [canSetClipboard] says so, and
///   never read it. Its requests all go through [onClipboardStore], which
///   cannot be replaced: [TerminalView] would otherwise install a handler
///   that sets the clipboard whenever the view has focus. The iTerm2 and
///   kitty clipboard protocols are off; OSC 52 is the one programs use.
/// * it is never told the window title (CSI 21 t). A program could set the
///   title to a command and have the terminal type it back to the shell.
class SessionTerminal extends Terminal {
  SessionTerminal({super.maxLines}) : super(allowITerm2ClipboardCapture: false, allowKittyClipboard: false);

  /// Asked at each request to set the clipboard; false drops the request.
  bool Function() canSetClipboard = _never;

  static bool _never() => false;

  @override
  void Function(String selector, String text)? get onClipboardStore => _setClipboard;

  @override
  set onClipboardStore(void Function(String selector, String text)? _) {}

  @override
  FutureOr<String?> Function(String selector)? get onClipboardQuery => null;

  @override
  set onClipboardQuery(FutureOr<String?> Function(String selector)? _) {}

  void _setClipboard(String selector, String text) {
    if (!canSetClipboard()) return;
    unawaited(Clipboard.setData(ClipboardData(text: text)));
  }

  @override
  void reportTitle() => onOutput?.call('\x1b]l\x1b\\');
}

/// Bridges one xterm [Terminal] to one remote shell channel.
///
/// Lives outside the widget tree so tabs, splits and re-layouts never tear
/// down a session. The widget only renders [terminal] and forwards focus.
///
/// Data path: keyboard → xterm `onOutput` → UTF-8 → SSH channel stdin;
/// SSH stdout/stderr → chunked UTF-8 decoder (multi-byte sequences split
/// across packets are reassembled) → `terminal.write`. PTY size follows the
/// view: xterm `onResize` → `window-change` request.
class TerminalSession extends ChangeNotifier {
  TerminalSession({
    required this.id,
    required this.target,
    required this._manager,
    required this._interaction,
    int scrollback = 10000,
    this.autoReconnectAttempts = 0,
    bool Function()? programsCanSetClipboard,
  }) : terminal = SessionTerminal(maxLines: scrollback),
       controller = TerminalController() {
    title = target.label;
    // Like TerminalView's own handler: only the terminal the user is in.
    terminal.canSetClipboard = () => !_disposed && hasFocus && (programsCanSetClipboard?.call() ?? false);
    terminal.onTitleChange = (t) {
      if (t.trim().isNotEmpty) {
        remoteTitle = t;
        notifyListeners();
      }
    };
    terminal.onBell = () => onBell?.call();
    terminal.onOutput = (data) => _sendToRemote(_applySticky(data));
    terminal.onResize = (w, h, pw, ph) {
      // The Android keyboard slides in over many frames. Tell the server the
      // final size once instead of making it redraw for each.
      _resizeTimer?.cancel();
      if (PlatformInfo.isAndroid) {
        _resizeTimer = Timer(const Duration(milliseconds: 120), () => _shell?.resizeTerminal(w, h, pw, ph));
      } else {
        _shell?.resizeTerminal(w, h, pw, ph);
      }
      _size = (w, h);
      // Resizing happens during layout, when widgets may not be rebuilt.
      scheduleMicrotask(() {
        if (!_disposed) notifyListeners();
      });
    };
  }

  final String id;
  final SshTarget target;
  final SessionTerminal terminal;
  final TerminalController controller;
  final int autoReconnectAttempts;
  late final _reconnectPolicy = ReconnectPolicy(maxAttempts: autoReconnectAttempts);
  final ConnectionManager _manager;
  final SshInteraction _interaction;

  late String title;
  String? remoteTitle;
  TerminalStatus status = TerminalStatus.connecting;
  String? statusMessage;
  AppException? error;
  SshConnection? connection;
  VoidCallback? onBell;

  /// Whether a view of this session has the keyboard focus. Set by the view.
  bool hasFocus = false;

  /// Ctrl and Alt held by the touch key bar. They apply to the next key and
  /// are then released, like sticky keys.
  final stickyCtrl = ValueNotifier(false);
  final stickyAlt = ValueNotifier(false);

  SSHSession? _shell;
  final _subscriptions = <StreamSubscription<Object?>>[];
  ConnectCancellation? _cancellation;
  (int, int) _size = (80, 24);
  bool _disposed = false;
  bool _userClosed = false;
  int _reconnectAttempt = 0;
  Timer? _reconnectTimer;
  Timer? _resizeTimer;

  (int, int) get size => _size;
  bool get isLive => status == TerminalStatus.connected;
  String get displayTitle => remoteTitle ?? title;

  /// Connects (or reuses [reuse]) and opens a shell.
  Future<void> start({SshConnection? reuse}) async {
    if (_disposed) return;
    _cancelReconnect();
    _setStatus(TerminalStatus.connecting, 'Connecting to ${target.address}…');
    terminal.write('\x1b[2m${_stamp()} Connecting to ${target.address}…\x1b[0m\r\n');
    error = null;
    try {
      final conn = reuse != null && reuse.isConnected
          ? reuse
          : await _manager.connect(
              target,
              _interaction,
              cancellation: _cancellation = ConnectCancellation(),
              onProgress: (m) => _setStatus(TerminalStatus.connecting, m),
            );
      if (_disposed || _userClosed) {
        if (conn.users == 0) await conn.close();
        return;
      }
      conn.retain();
      connection = conn;
      final cols = terminal.viewWidth > 0 ? terminal.viewWidth : 80;
      final rows = terminal.viewHeight > 0 ? terminal.viewHeight : 24;
      final shell = await conn.openShell(columns: cols, rows: rows);
      if (_disposed || _userClosed) {
        // Closed while the shell was opening; close() released the connection.
        shell.close();
        return;
      }
      _shell = shell;
      _attach(shell, conn);
      _reconnectAttempt = 0;
      _setStatus(TerminalStatus.connected, null);
      if (target.startupCommand.trim().isNotEmpty) {
        shell.write(Uint8List.fromList(utf8.encode('${target.startupCommand.trim()}\n')));
      }
    } on AppException catch (e) {
      _fail(e);
    } on Object catch (e) {
      _fail(AppException.from(e));
    }
  }

  void _attach(SSHSession shell, SshConnection conn) {
    final decoder = const Utf8Decoder(allowMalformed: true);
    _subscriptions
      ..add(shell.stdout.cast<List<int>>().transform(decoder).listen(terminal.write))
      ..add(shell.stderr.cast<List<int>>().transform(decoder).listen(terminal.write));
    shell.done.then((_) => _onShellDone(shell, conn), onError: (Object _) => _onShellDone(shell, conn)).ignore();
  }

  Future<void> _onShellDone(SSHSession shell, SshConnection conn) async {
    if (_shell != shell || _disposed) return;
    _shell = null;
    await _cancelSubscriptions();
    final connectionLost = !conn.isConnected && !conn.closedByUser;
    final exitCode = shell.exitCode;
    final signal = shell.exitSignal;
    connection = null;
    unawaited(conn.release());
    if (_userClosed) return;

    if (connectionLost) {
      final failure =
          await conn.closed.timeout(const Duration(seconds: 1), onTimeout: () => null) ??
          AppException(FailureKind.disconnected, 'Connection lost.');
      terminal.write('\r\n\x1b[31m${_stamp()} ${failure.message}\x1b[0m\r\n');
      error = failure;
      _setStatus(TerminalStatus.disconnected, failure.message);
      _scheduleReconnect();
    } else {
      final detail = signal != null ? 'killed by signal ${signal.signalName}' : 'exited with code ${exitCode ?? 0}';
      terminal.write('\r\n\x1b[2m${_stamp()} Session $detail.\x1b[0m\r\n');
      _setStatus(TerminalStatus.exited, 'Session $detail');
    }
  }

  void _scheduleReconnect() {
    if (_disposed) return;
    // The waits double from 2 s up to a minute, with a little jitter so
    // tabs that dropped together do not all reconnect at the same moment.
    final delay = _reconnectPolicy.delayBefore(_reconnectAttempt + 1);
    if (delay == null) return;
    _reconnectAttempt++;
    final seconds = (delay.inMilliseconds / 1000).round();
    terminal.write(
      '\x1b[2mReconnecting in ${seconds}s (attempt $_reconnectAttempt of $autoReconnectAttempts)…\x1b[0m\r\n',
    );
    // Set first: listeners look at [isReconnecting].
    _reconnectTimer = Timer(delay, () => start());
    _setStatus(TerminalStatus.disconnected, 'Reconnecting in ${seconds}s…');
  }

  void _cancelReconnect() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  void _fail(AppException e) {
    if (_disposed) return;
    error = e;
    // The shell could not be opened on a live connection: give up our share.
    final conn = connection;
    connection = null;
    if (conn != null) unawaited(conn.release());
    if (e.kind == FailureKind.cancelled) {
      terminal.write('\x1b[2mCancelled.\x1b[0m\r\n');
      _setStatus(TerminalStatus.failed, e.message);
      return;
    }
    terminal.write('\x1b[31m${_stamp()} ${e.message}\x1b[0m\r\n');
    if (e.hint != null) terminal.write('\x1b[2m${e.hint}\x1b[0m\r\n');
    _log.warn('Terminal session failed', error: e.message, context: {'host': target.host, 'kind': e.kind.name});
    _setStatus(TerminalStatus.failed, e.message);
    if (e.isRetryable && _reconnectAttempt > 0) _scheduleReconnect();
  }

  /// Manual reconnect from the UI: keeps the scrollback.
  Future<void> reconnect() async {
    _reconnectAttempt = 0;
    _userClosed = false;
    await _closeShell();
    terminal.write('\r\n');
    await start();
  }

  /// Turns a typed letter into Ctrl/Alt + letter. On-screen keyboards send
  /// text, not keys, so this happens on the way out.
  String _applySticky(String data) {
    if (!stickyCtrl.value && !stickyAlt.value) return data;
    // Longer data is a reply from the terminal or a paste, not a key.
    if (data.runes.length != 1) return data;
    var out = data;
    if (stickyCtrl.value) out = controlCharacter(data) ?? data;
    if (stickyAlt.value) out = '\x1b$out';
    releaseSticky();
    return out;
  }

  void releaseSticky() {
    stickyCtrl.value = false;
    stickyAlt.value = false;
  }

  /// `c` → Ctrl+C (0x03). Null when the key has no control character.
  static String? controlCharacter(String key) {
    if (key == ' ' || key == '@' || key == '2') return '\x00';
    if (key == '?' || key == '8') return '\x7f';
    if (key == '/' || key == '-') return '\x1f';
    final code = key.toUpperCase().codeUnitAt(0);
    // A–Z [ \ ] ^ _
    return code >= 0x41 && code <= 0x5f ? String.fromCharCode(code & 0x1f) : null;
  }

  /// Presses a key that has no character, with any held Ctrl or Alt.
  void pressKey(TerminalKey key) {
    final ctrl = stickyCtrl.value;
    final alt = stickyAlt.value;
    releaseSticky();
    terminal.keyInput(key, ctrl: ctrl, alt: alt);
  }

  /// True while a dropped connection is about to be retried.
  bool get isReconnecting => _reconnectTimer?.isActive ?? false;

  void _sendToRemote(String data) {
    final shell = _shell;
    if (shell == null) return;
    shell.write(Uint8List.fromList(utf8.encode(data)));
  }

  /// Sends text as if typed (used by snippets). Uses bracketed paste when
  /// the remote application enabled it, so editors do not auto-indent.
  void sendText(String text, {bool paste = false}) {
    if (paste) {
      terminal.paste(text);
    } else {
      _sendToRemote(text);
    }
  }

  void clear() {
    terminal.buffer.clear();
    terminal.buffer.setCursor(0, 0);
    terminal.notifyListeners();
    notifyListeners();
  }

  Future<void> _closeShell() async {
    final shell = _shell;
    _shell = null;
    await _cancelSubscriptions();
    shell?.close();
    final conn = connection;
    connection = null;
    if (conn != null) await conn.release();
  }

  Future<void> _cancelSubscriptions() async {
    final subs = List.of(_subscriptions);
    _subscriptions.clear();
    for (final s in subs) {
      await s.cancel();
    }
  }

  void _setStatus(TerminalStatus s, String? message) {
    status = s;
    statusMessage = message;
    if (!_disposed) notifyListeners();
  }

  static String _stamp() {
    final t = DateTime.now();
    String two(int v) => v.toString().padLeft(2, '0');
    return '[${two(t.hour)}:${two(t.minute)}:${two(t.second)}]';
  }

  /// Closes the shell and the connection but keeps the pane and its
  /// scrollback, so the user can read the output and reconnect later.
  Future<void> disconnect() async {
    if (_disposed) return;
    final wasLive = status == TerminalStatus.connected || status == TerminalStatus.connecting || isReconnecting;
    _userClosed = true;
    _cancelReconnect();
    _cancellation?.cancel();
    await _closeShell();
    if (_disposed || !wasLive) return;
    terminal.write('\r\n\x1b[2m${_stamp()} Disconnected.\x1b[0m\r\n');
    _setStatus(TerminalStatus.exited, 'Disconnected');
  }

  /// Ends the session and releases the connection.
  Future<void> close() async {
    _userClosed = true;
    _cancelReconnect();
    _cancellation?.cancel();
    await _closeShell();
  }

  int _views = 0;
  bool _disposeWhenUnused = false;

  /// A terminal view on screen uses this session; it is not disposed while
  /// one is mounted, even off screen.
  void attachView() => _views++;

  void detachView() {
    _views--;
    // After the view's own subtree has let go of the controller.
    if (_views <= 0 && _disposeWhenUnused) scheduleMicrotask(dispose);
  }

  /// Disposes now if no view shows this session, otherwise once the last one
  /// is gone. A hidden page may keep a closed pane mounted for a while.
  void disposeWhenUnused() {
    if (_views <= 0) {
      dispose();
    } else {
      _disposeWhenUnused = true;
    }
  }

  @override
  void dispose() {
    if (_disposed) return;
    unawaited(close());
    _disposed = true;
    _resizeTimer?.cancel();
    controller.dispose();
    stickyCtrl.dispose();
    stickyAlt.dispose();
    super.dispose();
  }
}
