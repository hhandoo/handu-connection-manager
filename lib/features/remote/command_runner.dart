import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import '../../core/errors/app_exception.dart';
import '../../core/security/redaction.dart';
import '../../core/utilities/cancellation.dart';
import '../../core/utilities/format.dart';

/// Who a command runs as.
enum Elevation {
  /// The account the connection logged in with.
  none,

  /// root, through `sudo`. A password is asked for only when sudo needs one.
  sudo,
}

/// The outcome of a finished command.
class CommandResult {
  const CommandResult({
    required this.command,
    required this.exitCode,
    required this.stdout,
    required this.stderr,
    required this.duration,
    this.exitSignal,
    this.stdoutTruncated = false,
    this.stderrTruncated = false,
  });

  /// The command as the caller wrote it (without the sudo or shell wrapper).
  final String command;

  /// Null when the process was killed by a signal or did not report one.
  final int? exitCode;
  final String? exitSignal;
  final String stdout;
  final String stderr;
  final Duration duration;

  /// Output beyond the size limit was read and discarded.
  final bool stdoutTruncated;
  final bool stderrTruncated;

  bool get ok => exitCode == 0;

  /// The first lines of stderr, or of stdout when stderr is empty, for an
  /// error message.
  ///
  /// The server wrote them, so characters that could reorder the text or
  /// pose as something else are replaced, as with any other text from it.
  String get summary {
    final text = (stderr.trim().isNotEmpty ? stderr : stdout).trim();
    final lines = text
        .split('\n')
        .where((l) => l.trim().isNotEmpty)
        .take(4)
        .map((l) => printable(l.trimRight().replaceAll('\t', '  ')))
        .join('\n');
    return lines.length > 600 ? '${lines.substring(0, 600)}…' : lines;
  }

  /// Returns this result when the command succeeded, and otherwise throws an
  /// [AppException] describing the failure.
  CommandResult orThrow({String? action}) {
    if (ok) return this;
    final what = action ?? 'The command';
    final how = exitCode != null
        ? 'exited with status $exitCode'
        : 'was stopped${exitSignal == null ? '' : ' by SIG$exitSignal'}';
    final detail = summary;
    throw AppException(FailureKind.unknown, detail.isEmpty ? '$what $how.' : '$what $how: $detail');
  }
}

/// A command that is still running and produces output line by line.
class RunningCommand {
  RunningCommand({required this.lines, required this.exitCode, required this.onStop});

  /// Output lines (stdout and stderr together), without line terminators.
  final Stream<String> lines;

  /// Completes when the command ends; null when it was stopped.
  final Future<int?> exitCode;

  /// Stops the command and closes its channel.
  final Future<void> Function() onStop;

  Future<void> stop() => onStop();
}

/// Runs shell commands somewhere: on a server over SSH, or in tests on a
/// fake.
///
/// Commands are POSIX `sh` syntax. Values inserted into them must be
/// validated (`Validators`) and quoted (`shellQuote`).
abstract interface class CommandRunner {
  /// Who and where, for messages: `deploy@web-1`.
  String get label;

  /// Runs [command] to completion and collects its output.
  ///
  /// Throws an [AppException] of kind [FailureKind.timeout] after
  /// [timeout], [FailureKind.cancelled] when [cancel] fires, and
  /// [FailureKind.disconnected] when the connection drops. A non-zero exit
  /// status is not an error here: check [CommandResult.ok] or call
  /// [CommandResult.orThrow].
  Future<CommandResult> run(
    String command, {
    Duration timeout = const Duration(seconds: 30),
    CancellationToken? cancel,
    Elevation elevation = Elevation.none,
    String? input,
    int maxOutputBytes = 4 << 20,
  });

  /// Starts a long-running command (`journalctl -f`, `docker logs -f`) and
  /// streams its output. Stopping it hangs it up on the server.
  Future<RunningCommand> stream(String command, {Elevation elevation = Elevation.none});
}

/// Collects bytes up to a limit, discarding the rest.
class OutputBuffer {
  OutputBuffer(this.limit);
  final int limit;
  final _builder = BytesBuilder(copy: false);
  bool truncated = false;

  void add(List<int> chunk) {
    final room = limit - _builder.length;
    if (room <= 0) {
      truncated = true;
      return;
    }
    if (chunk.length > room) {
      _builder.add(Uint8List.sublistView(Uint8List.fromList(chunk), 0, room));
      truncated = true;
    } else {
      _builder.add(chunk);
    }
  }

  String text() => const Utf8Decoder(allowMalformed: true).convert(_builder.toBytes());
}

/// Redacts what a command printed before it is logged or shown in history.
String redactOutput(String text, Iterable<String?> secrets) => redactKnown(text, secrets);
