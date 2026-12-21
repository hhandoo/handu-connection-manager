import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;

import '../errors/app_exception.dart';
import '../logging/app_logger.dart';
import '../utilities/cancellation.dart';
import '../utilities/output_buffer.dart';
import 'capabilities.dart';
import 'external_tool.dart';

final _log = Logger('local_process');

/// The outcome of a program that ran to the end.
class LocalProcessResult {
  const LocalProcessResult({
    required this.exitCode,
    required this.stdout,
    required this.stderr,
    required this.duration,
    this.stdoutTruncated = false,
    this.stderrTruncated = false,
  });

  final int exitCode;
  final String stdout;
  final String stderr;
  final Duration duration;

  /// The program printed more than the runner keeps; the rest was dropped.
  final bool stdoutTruncated;
  final bool stderrTruncated;

  bool get ok => exitCode == 0;
}

/// One line a program printed.
class ProcessLine {
  const ProcessLine(this.text, {this.isError = false});
  final String text;

  /// Printed on standard error.
  final bool isError;
}

/// How a program started with [LocalProcessRunner.start] ended.
class StreamingResult {
  const StreamingResult({required this.exitCode, required this.duration, this.stoppedBy});
  final int exitCode;
  final Duration duration;

  /// [FailureKind.timeout] or [FailureKind.cancelled] when the app stopped
  /// the program; null when it ended by itself.
  final FailureKind? stoppedBy;

  bool get ok => stoppedBy == null && exitCode == 0;
}

/// A program running with [LocalProcessRunner.start].
class StreamingProcess {
  StreamingProcess._(this.lines, this.result);

  /// Its output, line by line, standard output and error as they come.
  /// Listen once; the stream closes when the program has ended.
  final Stream<ProcessLine> lines;

  /// Completes when the program and its output have ended.
  final Future<StreamingResult> result;
}

/// Starts a process. Matches [Process.start]; tests pass their own.
typedef ProcessStarter = Future<Process> Function(
  String executable,
  List<String> arguments, {
  String? workingDirectory,
  Map<String, String>? environment,
  bool includeParentEnvironment,
  bool runInShell,
});

/// Lists the process ids started by a process, children first. Tests
/// pass their own.
typedef DescendantLister = Future<List<int>> Function(int pid);

/// Runs programs on this computer, safely.
///
/// - The program is given as a full path and its arguments as a list: no
///   shell ever reads them, so `$(…)`, `;` and quotes reach the program
///   as typed.
/// - The child gets exactly the environment it is given (by default this
///   app's, without AppImage variables), never more.
/// - A timeout or a cancellation stops the program and everything it
///   started (`taskkill /T /F` on Windows; SIGTERM, then SIGKILL, to the
///   whole tree elsewhere).
/// - Output is kept up to a limit; the rest is dropped.
/// - Only the program's file name, exit code, duration and byte counts are
///   logged, never its arguments or output (they can carry account names).
/// - On Windows, `.cmd` and `.bat` programs run through cmd.exe, which
///   reads `%`, `^`, `&`, `|`, `<`, `>`, `!` and `"` in their arguments
///   itself; such arguments are refused.
class LocalProcessRunner {
  LocalProcessRunner({
    HostOs? os,
    ProcessStarter? start,
    DescendantLister? descendants,
    bool Function(String path)? fileExists,
    this.killGrace = const Duration(seconds: 2),
  }) : os = os ?? HostOs.current,
       _start = start ?? Process.start,
       _descendants = descendants ?? ((os ?? HostOs.current) == HostOs.linux ? linuxDescendants : psDescendants),
       _exists = fileExists ?? ((path) => File(path).existsSync());

  final HostOs os;
  final ProcessStarter _start;
  final DescendantLister _descendants;
  final bool Function(String path) _exists;

  /// How long a program gets to exit after SIGTERM before SIGKILL.
  final Duration killGrace;

  /// The default limit of kept output, per stream.
  static const defaultMaxOutputBytes = 16 << 20;

  static final _batchSpecial = RegExp(r'["%^&|<>!\r\n]');

  /// What makes [executable] with [arguments] unsafe to start, or null.
  String? check(String executable, List<String> arguments) {
    final absolute = ExternalToolLocator.isFullPath(executable, os);
    if (executable.trim().isEmpty || !absolute) {
      return 'Programs are started by their full path only.';
    }
    if (executable.contains('\x00') || arguments.any((a) => a.contains('\x00'))) {
      return 'A NUL character cannot be passed to a program.';
    }
    if (os == HostOs.windows && ExternalToolLocator.hasAmbiguousWindowsName(executable)) {
      return 'The program\'s name cannot end with a dot or a space, or contain ":" after the drive letter.';
    }
    if (os == HostOs.windows && isBatchFile(executable)) {
      if (_batchSpecial.hasMatch(executable)) {
        return 'The program\'s path contains a character cmd.exe would interpret.';
      }
      for (final a in arguments) {
        if (_batchSpecial.hasMatch(a)) {
          return 'An argument contains a character that cmd.exe would interpret '
              '(" % ^ & | < > ! or a line break), so the .cmd program was not started.';
        }
      }
    }
    return null;
  }

  /// Whether Windows runs [executable] through cmd.exe.
  ///
  /// Windows drops dots and spaces at the end of a file name, and anything
  /// after a `:` names a stream, so `az.cmd.`, `az.cmd ` and `az.cmd:x` all
  /// count as batch files too.
  static bool isBatchFile(String executable) {
    final name = p.windows.basename(executable).split(':').first.replaceFirst(RegExp(r'[. ]+$'), '');
    final ext = p.windows.extension(name).toLowerCase();
    return ext == '.cmd' || ext == '.bat';
  }

  /// Runs [executable] with [arguments] to the end.
  ///
  /// [environment] is the child's whole environment; by default this app's
  /// own without AppImage variables. A non-zero exit code is not an error:
  /// check [LocalProcessResult.ok]. Throws an [AppException] of kind
  /// [FailureKind.validation] when [check] refuses, [FailureKind.notFound]
  /// when the program is missing, [FailureKind.timeout] after [timeout] and
  /// [FailureKind.cancelled] when [cancel] fires.
  Future<LocalProcessResult> run(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Map<String, String>? environment,
    String? stdin,
    Duration timeout = const Duration(minutes: 2),
    CancellationToken? cancel,
    int maxOutputBytes = defaultMaxOutputBytes,
  }) async {
    final name = os == HostOs.windows ? p.windows.basename(executable) : p.posix.basename(executable);
    if (check(executable, arguments) case final problem?) {
      throw AppException(FailureKind.validation, problem);
    }
    if (!_exists(executable)) {
      throw AppException(FailureKind.notFound, '$name was not found at the saved path.');
    }
    cancel?.throwIfCancelled();
    final watch = Stopwatch()..start();
    final Process process;
    try {
      process = await _start(
        executable,
        arguments,
        workingDirectory: workingDirectory,
        environment: environment ?? ExternalToolLocator.cleanEnvironment(Platform.environment),
        includeParentEnvironment: false,
        runInShell: false,
      );
    } on ProcessException catch (e) {
      _log.warn('Could not start a program', context: {'program': name, 'code': e.errorCode});
      throw AppException(FailureKind.notFound, 'Could not start $name.', cause: e);
    }
    final out = OutputBuffer(maxOutputBytes);
    final err = OutputBuffer(maxOutputBytes);
    final stdoutSub = process.stdout.listen(out.add, onError: (Object _) {});
    final stderrSub = process.stderr.listen(err.add, onError: (Object _) {});
    final stdoutDone = stdoutSub.asFuture<void>().catchError((Object _) {});
    final stderrDone = stderrSub.asFuture<void>().catchError((Object _) {});
    // A program that exits without reading its input breaks the pipe.
    unawaited(process.stdin.done.catchError((Object _) {}));
    if (stdin != null) {
      process.stdin.add(utf8.encode(stdin));
    }
    unawaited(process.stdin.close().catchError((Object _) {}));

    FailureKind? stoppedBy;
    final stop = Completer<void>();
    final timer = Timer(timeout, () {
      stoppedBy ??= FailureKind.timeout;
      if (!stop.isCompleted) stop.complete();
    });
    unawaited(
      cancel?.whenCancelled.then((_) {
        stoppedBy ??= FailureKind.cancelled;
        if (!stop.isCompleted) stop.complete();
      }),
    );
    final exited = process.exitCode;
    final first = await Future.any<Object?>([exited, stop.future]);
    timer.cancel();
    int code;
    if (first is int) {
      code = first;
      // Finished before a cancel or timeout that came too late to matter.
      stoppedBy = null;
    } else {
      await killTree(process);
      code = await exited.timeout(killGrace * 2, onTimeout: () => -1);
    }
    // Pipes can stay open while a grandchild holds them; do not wait forever.
    await Future.wait([stdoutDone, stderrDone]).timeout(const Duration(seconds: 2), onTimeout: () => const []);
    await stdoutSub.cancel();
    await stderrSub.cancel();
    watch.stop();
    _log.event('Program finished', {
      'program': name,
      'exitCode': code,
      'ms': watch.elapsedMilliseconds,
      'stdoutBytes': out.length,
      'stderrBytes': err.length,
      if (out.truncated || err.truncated) 'truncated': true,
      if (stoppedBy != null) 'stopped': stoppedBy!.name,
    });
    switch (stoppedBy) {
      case FailureKind.timeout:
        throw AppException(FailureKind.timeout, '$name did not finish within ${_describe(timeout)} and was stopped.');
      case FailureKind.cancelled:
        throw AppException(FailureKind.cancelled, '$name was stopped.');
      default:
        return LocalProcessResult(
          exitCode: code,
          stdout: out.text(),
          stderr: err.text(),
          duration: watch.elapsed,
          stdoutTruncated: out.truncated,
          stderrTruncated: err.truncated,
        );
    }
  }

  /// Starts [executable] and hands its output over line by line while it
  /// runs (an Ansible run, say), instead of all at the end.
  ///
  /// The same checks, environment and logging as [run]. [timeout] (none by
  /// default) and [cancel] stop the program and everything it started; the
  /// handle's [StreamingProcess.result] then says why. Lines longer than
  /// [maxLineLength] are cut.
  Future<StreamingProcess> start(
    String executable,
    List<String> arguments, {
    String? workingDirectory,
    Map<String, String>? environment,
    Duration? timeout,
    CancellationToken? cancel,
    int maxLineLength = 4096,
  }) async {
    final name = os == HostOs.windows ? p.windows.basename(executable) : p.posix.basename(executable);
    if (check(executable, arguments) case final problem?) {
      throw AppException(FailureKind.validation, problem);
    }
    if (!_exists(executable)) {
      throw AppException(FailureKind.notFound, '$name was not found at the saved path.');
    }
    cancel?.throwIfCancelled();
    final watch = Stopwatch()..start();
    final Process process;
    try {
      process = await _start(
        executable,
        arguments,
        workingDirectory: workingDirectory,
        environment: environment ?? ExternalToolLocator.cleanEnvironment(Platform.environment),
        includeParentEnvironment: false,
        runInShell: false,
      );
    } on ProcessException catch (e) {
      _log.warn('Could not start a program', context: {'program': name, 'code': e.errorCode});
      throw AppException(FailureKind.notFound, 'Could not start $name.', cause: e);
    }
    unawaited(process.stdin.done.catchError((Object _) {}));
    unawaited(process.stdin.close().catchError((Object _) {}));
    final lines = StreamController<ProcessLine>();
    var bytes = 0;
    Stream<ProcessLine> read(Stream<List<int>> s, bool isError) => s
        .map((chunk) {
          bytes += chunk.length;
          return chunk;
        })
        .transform(const Utf8Decoder(allowMalformed: true))
        .transform(const LineSplitter())
        .map((l) => ProcessLine(l.length > maxLineLength ? '${l.substring(0, maxLineLength)}…' : l, isError: isError));
    final outDone = Completer<void>();
    final errDone = Completer<void>();
    // A grandchild can hold a pipe open after the program ends; lines after
    // the handle closed are dropped.
    void add(ProcessLine l) {
      if (!lines.isClosed) lines.add(l);
    }

    read(process.stdout, false).listen(add, onError: (Object _) {}, onDone: outDone.complete);
    read(process.stderr, true).listen(add, onError: (Object _) {}, onDone: errDone.complete);

    FailureKind? stoppedBy;
    final stop = Completer<void>();
    final timer = timeout == null
        ? null
        : Timer(timeout, () {
            stoppedBy ??= FailureKind.timeout;
            if (!stop.isCompleted) stop.complete();
          });
    unawaited(
      cancel?.whenCancelled.then((_) {
        stoppedBy ??= FailureKind.cancelled;
        if (!stop.isCompleted) stop.complete();
      }),
    );
    Future<StreamingResult> finish() async {
      final exited = process.exitCode;
      final first = await Future.any<Object?>([exited, stop.future]);
      timer?.cancel();
      int code;
      if (first is int) {
        code = first;
        stoppedBy = null;
      } else {
        await killTree(process);
        code = await exited.timeout(killGrace * 2, onTimeout: () => -1);
      }
      await Future.wait([outDone.future, errDone.future])
          .timeout(const Duration(seconds: 2), onTimeout: () => const []);
      await lines.close();
      watch.stop();
      _log.event('Program finished', {
        'program': name,
        'exitCode': code,
        'ms': watch.elapsedMilliseconds,
        'outputBytes': bytes,
        if (stoppedBy != null) 'stopped': stoppedBy!.name,
      });
      return StreamingResult(exitCode: code, duration: watch.elapsed, stoppedBy: stoppedBy);
    }

    return StreamingProcess._(lines.stream, finish());
  }

  /// Stops [process] and everything it started.
  Future<void> killTree(Process process) async {
    final pid = process.pid;
    if (os == HostOs.windows) {
      final root = Platform.environment['SystemRoot'] ?? r'C:\Windows';
      try {
        await _start(
          p.windows.join(root, 'System32', 'taskkill.exe'),
          ['/PID', '$pid', '/T', '/F'],
          includeParentEnvironment: true,
          runInShell: false,
        ).then((k) => k.exitCode).timeout(const Duration(seconds: 10));
      } on Object catch (e) {
        _log.warn('taskkill failed', error: e);
      }
      process.kill();
      return;
    }
    // The tree is listed before the parent dies: orphans move to init and
    // could no longer be found from it.
    final tree = await _listDescendants(pid);
    void signal(ProcessSignal s) {
      for (final child in tree) {
        Process.killPid(child, s);
      }
      process.kill(s);
    }

    signal(ProcessSignal.sigterm);
    final gone = await process.exitCode.then((_) => true).timeout(killGrace, onTimeout: () => false);
    // Children can outlive the parent; they get SIGKILL either way.
    if (!gone) {
      final later = await _listDescendants(pid);
      tree.addAll(later.where((c) => !tree.contains(c)));
    }
    signal(ProcessSignal.sigkill);
  }

  Future<List<int>> _listDescendants(int pid) async {
    try {
      return await _descendants(pid);
    } on Object catch (e) {
      _log.warn('Could not list child processes', error: e);
      return [];
    }
  }

  /// Descendants of [pid] read from /proc, deepest first.
  static Future<List<int>> linuxDescendants(int pid) async {
    final parents = <int, int>{};
    for (final entry in Directory('/proc').listSync(followLinks: false)) {
      final id = int.tryParse(p.basename(entry.path));
      if (id == null) continue;
      try {
        final stat = File('${entry.path}/stat').readAsStringSync();
        // pid (comm) state ppid ...; comm can hold spaces and parentheses.
        final fields = stat.substring(stat.lastIndexOf(')') + 2).split(' ');
        parents[id] = int.parse(fields[1]);
      } on Object {
        // The process ended while being read.
      }
    }
    return descendantsOf(pid, parents);
  }

  /// Descendants of [pid] from `ps` (macOS), deepest first.
  static Future<List<int>> psDescendants(int pid) async {
    final r = await Process.run('/bin/ps', ['-A', '-o', 'pid=,ppid='], includeParentEnvironment: true);
    final parents = <int, int>{};
    for (final line in '${r.stdout}'.split('\n')) {
      final parts = line.trim().split(RegExp(r'\s+'));
      if (parts.length != 2) continue;
      final (child, parent) = (int.tryParse(parts[0]), int.tryParse(parts[1]));
      if (child != null && parent != null) parents[child] = parent;
    }
    return descendantsOf(pid, parents);
  }

  /// Every process below [pid] in a child → parent map, deepest first.
  static List<int> descendantsOf(int pid, Map<int, int> parents) {
    final children = <int, List<int>>{};
    parents.forEach((child, parent) => children.putIfAbsent(parent, () => []).add(child));
    final out = <int>[];
    final seen = <int>{pid};
    void walk(int id) {
      for (final c in children[id] ?? const <int>[]) {
        if (!seen.add(c)) continue;
        walk(c);
        out.add(c);
      }
    }

    walk(pid);
    return out;
  }

  static String _describe(Duration d) => d.inSeconds >= 1 ? '${d.inSeconds} s' : '${d.inMilliseconds} ms';
}
