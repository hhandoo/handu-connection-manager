import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:logging/logging.dart';

import '../../core/errors/app_exception.dart';
import '../../core/logging/app_logger.dart';
import '../../core/security/shell.dart';
import '../../core/utilities/cancellation.dart';
import '../ssh/ssh_connection.dart';
import 'command_runner.dart';
import 'marker_filter.dart';

final _log = Logger('remote.exec');

/// Asks for the sudo password of the connection's user. [retry] is true
/// after sudo rejected the previous answer. Returns null when the user
/// cancels.
typedef SudoPasswordSource = Future<String?> Function({required bool retry});

/// Runs commands over exec channels of an [SshConnection].
///
/// Each command gets its own channel, so many can run at once on one
/// connection (OpenSSH allows 10 sessions per connection by default; callers
/// keep their own concurrency below that). Commands are run through `sh -c`,
/// handed past the login shell with [loginShellCommand], so they behave the
/// same whatever the user's login shell is (fish included).
///
/// sudo: a command is first tried with `sudo -n`. Only when sudo says a
/// password is required is one asked for, and it is written to sudo's
/// standard input after sudo prints a unique prompt; it is never put on a
/// command line, logged or kept beyond the connection.
///
/// Stopping (timeout or cancel): the command's shell reports its process id
/// on stderr in a marker line, which is removed from the output. On a stop
/// the runner sends TERM through the channel (OpenSSH honours that only for
/// logins that use privilege separation, so not for root, and Dropbear not
/// at all), then sends TERM and two seconds later KILL to the command's
/// process group from a second channel, through sudo when the command was
/// elevated, and closes the channel.
class SshCommandRunner implements CommandRunner {
  SshCommandRunner(this.connection, {this.sudoPassword});

  final SshConnection connection;
  final SudoPasswordSource? sudoPassword;

  static final _random = Random.secure();
  static final _needsPassword = RegExp(
    r'a password is required|a terminal is required|no tty present|no askpass program',
    caseSensitive: false,
  );

  @override
  String get label => connection.target.label;

  @override
  Future<CommandResult> run(
    String command, {
    Duration timeout = const Duration(seconds: 30),
    CancellationToken? cancel,
    Elevation elevation = Elevation.none,
    String? input,
    int maxOutputBytes = 4 << 20,
  }) async {
    final quoted = shellQuote(command);
    if (elevation == Elevation.none) {
      return _exec(command, 'sh -c $quoted', timeout: timeout, cancel: cancel, input: input, limit: maxOutputBytes);
    }
    final first = await _exec(
      command,
      'sh -c $quoted',
      timeout: timeout,
      cancel: cancel,
      input: input,
      limit: maxOutputBytes,
      elevated: true,
    );
    _checkSudoAvailable(first);
    if (first.ok || !_needsPassword.hasMatch(first.stderr)) return first;
    final source = sudoPassword;
    if (source == null) {
      throw AppException(FailureKind.authentication, 'sudo on $label needs a password.');
    }
    for (var attempt = 0; attempt < 3; attempt++) {
      cancel?.throwIfCancelled();
      final password = await source(retry: attempt > 0);
      if (password == null) throw AppException(FailureKind.cancelled, 'The sudo password was not entered.');
      final result = await _exec(
        command,
        'sh -c $quoted',
        timeout: timeout,
        cancel: cancel,
        input: input,
        limit: maxOutputBytes,
        elevated: true,
        password: password,
      );
      if (result case _WrongPassword()) continue;
      _checkSudoAvailable(result);
      return result;
    }
    throw AppException(
      FailureKind.authentication,
      'sudo on $label rejected the password three times.',
      hint: 'Check the password of ${connection.target.username} on that server.',
    );
  }

  void _checkSudoAvailable(CommandResult r) {
    if (r.exitCode == 127 && r.stderr.contains('sudo')) {
      throw AppException(FailureKind.unsupported, 'sudo is not installed on $label.');
    }
    if (r.stderr.contains('is not in the sudoers file') || r.stderr.contains('is not allowed to run sudo')) {
      throw AppException(
        FailureKind.authentication,
        '${connection.target.username} may not use sudo on $label.',
        hint: 'Ask an administrator of that server for sudo rights, or connect as another user.',
      );
    }
  }

  static String _marker(String kind) => 'handu-$kind-${_random.nextInt(1 << 32).toRadixString(16)}:';

  /// Runs [program] (`sh -c …`) on a channel of its own.
  ///
  /// With [elevated] it runs through sudo: `sudo -n` without a [password],
  /// otherwise `sudo -S` with the password written after sudo's prompt.
  /// [stoppable] is false for the runner's own clean-up commands, which are
  /// not stopped in turn.
  Future<CommandResult> _exec(
    String command,
    String program, {
    required Duration timeout,
    required CancellationToken? cancel,
    required String? input,
    required int limit,
    bool elevated = false,
    String? password,
    bool stoppable = true,
  }) async {
    if (!connection.isConnected) {
      throw AppException(FailureKind.disconnected, 'The connection to $label is closed.');
    }
    cancel?.throwIfCancelled();
    final pidMarker = _marker('pid');
    final promptMarker = password == null ? null : _marker('sudo');
    final run = switch ((elevated, promptMarker)) {
      (false, _) => program,
      (true, null) => 'sudo -n -- $program',
      (true, final String m) => 'sudo -S -p ${shellQuote(m)} -- $program',
    };
    final wire = loginShellCommand('echo $pidMarker\$\$ >&2; exec $run');
    final watch = Stopwatch()..start();
    final SSHSession session;
    final opening = connection.client.execute(wire);
    try {
      session = await opening.timeout(timeout);
    } on TimeoutException {
      opening.then((s) => s.channel.destroy(), onError: (Object _) {}).ignore();
      throw AppException(
        FailureKind.timeout,
        'The server $label did not start the command within ${timeout.inSeconds} s.',
      );
    } on Object catch (e) {
      throw _mapError(e, 'Starting a command');
    }
    final out = OutputBuffer(limit);
    final err = OutputBuffer(limit);
    final filter = MarkerFilter(pidMarker, promptMarker);
    final outcome = Completer<int?>();
    var prompts = 0;

    void writeInput() {
      if (input != null) session.stdin.add(Uint8List.fromList(utf8.encode(input)));
      unawaited(session.stdin.close());
    }

    final stdoutDone = session.stdout.listen(out.add).asFuture<void>();
    final stderrDone = session.stderr.listen((chunk) {
      final (clean, found) = filter.feed(chunk);
      err.add(clean);
      for (var i = 0; i < found; i++) {
        prompts++;
        if (prompts == 1) {
          session.stdin.add(Uint8List.fromList(utf8.encode('$password\n')));
          writeInput();
        } else {
          // sudo asks again: the password was wrong. Stop here instead of
          // feeding it more attempts; sudo exits when its input closes.
          _close(session);
          if (!outcome.isCompleted) outcome.complete(null);
        }
      }
    }).asFuture<void>();
    if (promptMarker == null) writeInput();

    final timer = Timer(timeout, () {
      if (!outcome.isCompleted) outcome.completeError(_Stop.timeout);
    });
    unawaited(
      cancel?.whenCancelled.then((_) {
        if (!outcome.isCompleted) outcome.completeError(_Stop.cancelled);
      }),
    );
    Future.wait([stdoutDone, stderrDone])
        .then((_) {
          err.add(filter.flush());
          return session.waitForExit(timeout: const Duration(seconds: 5)).then((code) {
            if (!outcome.isCompleted) outcome.complete(code);
          });
        })
        .catchError((Object e, StackTrace st) {
          if (!outcome.isCompleted) outcome.completeError(e, st);
        })
        .ignore();

    try {
      final code = await outcome.future;
      if (prompts > 1) return _WrongPassword(command);
      if (code == null && session.exitSignal == null && !connection.isConnected) {
        throw AppException(FailureKind.disconnected, 'The connection to $label was lost while running a command.');
      }
      return CommandResult(
        command: command,
        exitCode: code,
        exitSignal: session.exitSignal?.signalName,
        stdout: out.text(),
        stderr: redactOutput(err.text(), [password]).trimRight(),
        duration: watch.elapsed,
        stdoutTruncated: out.truncated,
        stderrTruncated: err.truncated,
      );
    } on _Stop catch (stop) {
      _log.event('Stopping a command', {'host': label, 'reason': stop.name, 'elevated': elevated});
      try {
        session.kill(SSHSignal.TERM);
      } on Object {
        // Not every server takes signals; the process group is killed next.
      }
      final pid = filter.pid;
      if (stoppable && pid != null && pid > 1 && connection.isConnected) {
        unawaited(_killGroup(pid, elevated: elevated, password: password));
      }
      _close(session);
      throw switch (stop) {
        _Stop.timeout => AppException(
          FailureKind.timeout,
          'The command on $label did not finish within ${timeout.inSeconds} s.',
          hint: 'It was stopped. Raise the timeout if it needs longer.',
        ),
        _Stop.cancelled => AppException(FailureKind.cancelled, 'The command on $label was cancelled.'),
      };
    } on AppException {
      rethrow;
    } on Object catch (e) {
      throw _mapError(e, 'Running a command');
    } finally {
      timer.cancel();
    }
  }

  /// Ends a stopped command's processes: TERM to its process group, KILL to
  /// what is left two seconds later. sshd starts every command in a session
  /// of its own, so the group holds only this command's processes. When the
  /// login shell did not exec the command (fish, csh) its shell is not a
  /// group leader, and the shell and its children are signalled instead.
  Future<void> _killGroup(int pid, {required bool elevated, String? password}) async {
    String signal(String sig) =>
        'kill -$sig -$pid 2>/dev/null || { pkill -$sig -P $pid; kill -$sig $pid; } 2>/dev/null';
    final script = '${signal('TERM')}; sleep 2; ${signal('KILL')}; true';
    try {
      await _exec(
        'stop process group $pid',
        'sh -c ${shellQuote(script)}',
        timeout: const Duration(seconds: 15),
        cancel: null,
        input: null,
        limit: 64 << 10,
        elevated: elevated,
        password: password,
        stoppable: false,
      );
    } on Object catch (e) {
      _log.warn('Could not stop a command on $label', error: e);
    }
  }

  @override
  Future<RunningCommand> stream(String command, {Elevation elevation = Elevation.none}) async {
    if (!connection.isConnected) {
      throw AppException(FailureKind.disconnected, 'The connection to $label is closed.');
    }
    final quoted = shellQuote(command);
    final wire = loginShellCommand(
      elevation == Elevation.sudo ? 'exec sudo -n -- sh -c $quoted' : 'exec sh -c $quoted',
    );
    final SSHSession session;
    try {
      // A terminal makes the server hang the command up when the channel
      // closes (SIGHUP to its process group, sudo passes it on); without
      // one, `tail -f` would keep running after we leave.
      session = await connection.client.execute(wire, pty: const SSHPtyConfig(type: 'dumb', width: 1000, height: 50));
    } on Object catch (e) {
      throw _mapError(e, 'Starting a command');
    }
    final lines = session.stdout
        .cast<List<int>>()
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .map((l) => l.endsWith('\r') ? l.substring(0, l.length - 1) : l);
    final exit = session.done.then((_) => session.exitCode, onError: (Object _) => null);
    return RunningCommand(
      lines: lines,
      exitCode: exit,
      onStop: () async {
        _close(session);
        await exit;
      },
    );
  }

  /// Closes a channel at once, without waiting for the command to end.
  static void _close(SSHSession session) => session.channel.destroy();

  AppException _mapError(Object e, String action) {
    if (!connection.isConnected) {
      return AppException(FailureKind.disconnected, 'The connection to $label was lost.', cause: e);
    }
    return AppException.from(e, action: action);
  }
}

enum _Stop { timeout, cancelled }

/// Marker result: sudo asked for the password a second time.
class _WrongPassword extends CommandResult {
  _WrongPassword(String command)
    : super(command: command, exitCode: 1, stdout: '', stderr: '', duration: Duration.zero);
}
