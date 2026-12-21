import 'dart:io';

import 'package:path/path.dart' as p;

/// What a fake program prints for one command.
class FakeCliResponse {
  const FakeCliResponse({this.fixture, this.stdout = '', this.stderr = '', this.exitCode = 0, this.sleepSeconds = 0});

  /// A file under test/fixtures/cloud (or any path) printed to stdout.
  final String? fixture;

  /// Printed to stdout after [fixture].
  final String stdout;
  final String stderr;
  final int exitCode;

  /// Waits this long first, for timeout and cancel tests.
  final int sleepSeconds;
}

/// Fake `aws`, `doctl`, `az` and `ansible-playbook` programs: shell scripts
/// in a temporary directory that record how they were called and print
/// canned answers. Nothing reaches a cloud.
class FakeCli {
  FakeCli._(this.dir);

  /// The directory holding the programs; put it on PATH or use [path].
  final Directory dir;

  static bool get available => !Platform.isWindows;

  /// The fixtures directory of the repository.
  static String fixture(String name) => p.join(Directory.current.path, 'test', 'fixtures', 'cloud', name);

  static Future<FakeCli> create() async => FakeCli._(await Directory.systemTemp.createTemp('fake-cli-'));

  String path(String program) => p.join(dir.path, program);

  /// Writes [program]. A call whose arguments start with a key of
  /// [responses] (arguments joined by spaces) gets that response; anything
  /// else gets [fallback]. With [captureFileAfter] (such as `-i`), the
  /// file named by the argument after it is copied to [capturedFile], so a
  /// test can read an inventory the caller deleted.
  Future<String> install(
    String program, {
    Map<String, FakeCliResponse> responses = const {},
    FakeCliResponse fallback = const FakeCliResponse(stderr: 'unknown command\n', exitCode: 2),
    String? captureFileAfter,
  }) async {
    var n = 0;
    String body(FakeCliResponse r) {
      final out = File(p.join(dir.path, '$program.out${n++}'))..writeAsStringSync(r.stdout);
      final err = File(p.join(dir.path, '$program.err${n++}'))..writeAsStringSync(r.stderr);
      return [
        if (r.sleepSeconds > 0) 'sleep ${r.sleepSeconds}',
        if (r.fixture != null) "cat '${r.fixture}'",
        "cat '${out.path}'",
        "cat '${err.path}' >&2",
        'exit ${r.exitCode}',
      ].join('; ');
    }

    final script = StringBuffer()
      ..writeln('#!/bin/sh')
      ..writeln(
        "{ printf 'CALL'; for a in \"\$@\"; do printf '\\037%s' \"\$a\"; done; printf '\\036\\n'; } >> '${_log(program)}'",
      )
      ..writeln("env > '${p.join(dir.path, '$program.env')}'");
    if (captureFileAfter != null) {
      script
        ..writeln('prev=')
        ..writeln('for a in "\$@"; do')
        ..writeln("  if [ \"\$prev\" = '$captureFileAfter' ]; then cp \"\$a\" '${capturedFile(program)}'; fi")
        ..writeln('  prev="\$a"')
        ..writeln('done');
    }
    script.writeln('args=" \$* "');
    script.writeln(r'case "$args" in');
    for (final MapEntry(key: prefix, value: r) in responses.entries) {
      script.writeln("  ' $prefix '*) ${body(r)};;");
    }
    script
      ..writeln('  *) ${body(fallback)};;')
      ..writeln('esac');
    final file = File(path(program));
    await file.writeAsString(script.toString());
    await Process.run('chmod', ['755', file.path]);
    return file.path;
  }

  String _log(String program) => p.join(dir.path, '$program.calls');

  /// Where [install]'s `captureFileAfter` copies the file.
  String capturedFile(String program) => p.join(dir.path, '$program.captured');

  /// Every call of [program], as its argument lists, in order.
  List<List<String>> calls(String program) {
    final log = File(_log(program));
    if (!log.existsSync()) return const [];
    return [
      for (final record in log.readAsStringSync().split('\x1e\n'))
        if (record.startsWith('CALL')) record.substring(4).split('\x1f').skip(1).toList(),
    ];
  }

  /// The environment [program] last ran with.
  Map<String, String> lastEnvironment(String program) {
    final file = File(p.join(dir.path, '$program.env'));
    if (!file.existsSync()) return const {};
    return {
      for (final line in file.readAsLinesSync())
        if (line.contains('=')) line.substring(0, line.indexOf('=')): line.substring(line.indexOf('=') + 1),
    };
  }

  Future<void> dispose() => dir.delete(recursive: true);
}

/// A `fileExists` for an `ExternalToolLocator` in tests: the cloud CLIs and
/// Ansible are found only in [fakeDir], never a real copy the machine has
/// (CI runners come with aws, az and ansible installed). Other programs,
/// such as ssh, are found as usual.
bool fakeOnly(String fakeDir, String path) {
  const faked = {'aws', 'az', 'doctl', 'ansible-playbook', 'ansible'};
  if (!File(path).existsSync()) return false;
  return p.isWithin(fakeDir, path) || !faked.contains(p.basename(path));
}
