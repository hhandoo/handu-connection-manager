import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../core/errors/app_exception.dart';
import '../../core/utilities/cancellation.dart';
import 'command_runner.dart';

/// Runs programs on this computer: network tools, Git, Ansible.
///
/// Programs get an argument list and are never started through a shell, so
/// arguments cannot be interpreted as shell syntax. The caller names the
/// program; which programs exist is decided with the capability registry.
class LocalProcessRunner {
  const LocalProcessRunner();

  Future<CommandResult> run(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Map<String, String>? environment,
    Duration timeout = const Duration(seconds: 60),
    CancellationToken? cancel,
    int maxOutputBytes = 4 << 20,
  }) async {
    cancel?.throwIfCancelled();
    final shown = [executable, ...arguments].join(' ');
    final watch = Stopwatch()..start();
    final Process process;
    try {
      process = await Process.start(
        executable,
        arguments,
        workingDirectory: workingDirectory,
        environment: environment,
        runInShell: false,
      );
    } on ProcessException catch (e) {
      throw AppException(
        FailureKind.notFound,
        'Could not start $executable: ${e.message}',
        cause: e,
        hint: 'Check that it is installed and on PATH.',
      );
    }
    unawaited(process.stdin.close());
    final out = OutputBuffer(maxOutputBytes);
    final err = OutputBuffer(maxOutputBytes);
    final streams = Future.wait([
      process.stdout.listen(out.add).asFuture<void>(),
      process.stderr.listen(err.add).asFuture<void>(),
    ]);
    final outcome = Completer<int>();
    final timer = Timer(timeout, () {
      if (!outcome.isCompleted) outcome.completeError(TimeoutException(null));
    });
    unawaited(
      cancel?.whenCancelled.then((_) {
        if (!outcome.isCompleted) outcome.completeError(const _Cancelled());
      }),
    );
    process.exitCode.then((code) async {
      await streams;
      if (!outcome.isCompleted) outcome.complete(code);
    }).ignore();
    try {
      final code = await outcome.future;
      return CommandResult(
        command: shown,
        exitCode: code,
        stdout: out.text(),
        stderr: err.text(),
        duration: watch.elapsed,
        stdoutTruncated: out.truncated,
        stderrTruncated: err.truncated,
      );
    } on TimeoutException {
      _kill(process);
      throw AppException(FailureKind.timeout, '$executable did not finish within ${timeout.inSeconds} s.');
    } on _Cancelled {
      _kill(process);
      throw AppException(FailureKind.cancelled, '$executable was cancelled.');
    } finally {
      timer.cancel();
    }
  }

  /// Starts a program and streams its output lines (stdout and stderr).
  Future<RunningCommand> stream(String executable, List<String> arguments, {String? workingDirectory}) async {
    final Process process;
    try {
      process = await Process.start(executable, arguments, workingDirectory: workingDirectory, runInShell: false);
    } on ProcessException catch (e) {
      throw AppException(FailureKind.notFound, 'Could not start $executable: ${e.message}', cause: e);
    }
    unawaited(process.stdin.close());
    final controller = StreamController<String>();
    var open = 2;
    void done() {
      if (--open == 0) unawaited(controller.close());
    }

    for (final s in [process.stdout, process.stderr]) {
      s
          .transform(const Utf8Decoder(allowMalformed: true))
          .transform(const LineSplitter())
          .listen(controller.add, onError: controller.addError, onDone: done);
    }
    return RunningCommand(
      lines: controller.stream,
      exitCode: process.exitCode.then<int?>((c) => c),
      onStop: () async {
        _kill(process);
        await process.exitCode;
      },
    );
  }

  static void _kill(Process process) {
    process.kill();
    Timer(const Duration(seconds: 3), () => process.kill(ProcessSignal.sigkill));
  }
}

class _Cancelled implements Exception {
  const _Cancelled();
}
