import 'dart:async';

import '../../../core/errors/app_exception.dart';
import '../../ssh/ssh_connector.dart' show ConnectCancellation, ConnectProgress;

/// How a terminal's program or line ended.
sealed class SessionEnd {
  const SessionEnd();
}

/// The remote program ended by itself: it exited with [code], or was killed
/// by [signal] (a signal name such as `KILL`, without the `SIG`).
///
/// A line with no program behind it (Telnet, serial) ends with a [reason]
/// instead, such as "closed by the other end".
final class Exited extends SessionEnd {
  const Exited({this.code, this.signal, this.reason});
  final int? code;
  final String? signal;
  final String? reason;

  /// For the terminal and the status bar: "exited with code 0",
  /// "killed by signal KILL" or the [reason].
  String get detail =>
      reason ?? (signal != null ? 'killed by signal $signal' : 'exited with code ${code ?? 0}');
}

/// The line to the other end went away (network, server, cable). Worth
/// reconnecting.
final class Lost extends SessionEnd {
  const Lost(this.failure);
  final AppException failure;
}

/// One terminal's connection to whatever runs behind it: an SSH shell
/// today, a Telnet line or a serial port later.
///
/// A backend is used once: [open] it, read [output], [write] typed text,
/// [resize] the screen, and wait for [done]. A reconnect makes a new one.
/// [TerminalSession] keeps the xterm screen, the clipboard rules, sticky
/// keys, reconnecting and the status, so a backend only moves text.
abstract class TerminalBackend {
  /// Connects and starts the program with a screen of [size] (columns,
  /// rows), read once connected, so a view resized while connecting is
  /// honoured. [onProgress] hears steps worth showing while it waits; [cancel] stops
  /// a connection attempt that has not finished. [onNotice] hears what the
  /// other end refused while the session was set up (shown in the
  /// terminal; the session carries on). Throws [AppException].
  Future<void> open({
    required (int columns, int rows) Function() size,
    ConnectProgress? onProgress,
    ConnectCancellation? cancel,
    void Function(String message)? onNotice,
  });

  /// Text from the other end, decoded. Listen once, after [open]. Closes
  /// when the program or the line ends.
  Stream<String> get output;

  /// Sends what the user typed. Does nothing before [open] or after the end.
  void write(String data);

  /// Tells the other end the screen's new size, where it can be told.
  void resize(int columns, int rows, int pixelWidth, int pixelHeight);

  /// Completes once, when the program or the line ends by itself. Not
  /// completed by [close].
  Future<SessionEnd> get done;

  /// Ends the program and lets go of the connection, also while [open] is
  /// still running. Safe to call more than once.
  Future<void> close();

  /// Whether what is typed travels encrypted. False for Telnet and for a
  /// serial line, which the UI says.
  bool get encrypted;

  /// Whether a split pane can open a second session to the same place.
  bool get supportsSplit;

  /// Whether files can be browsed over the same connection (SFTP).
  bool get supportsFiles;
}
