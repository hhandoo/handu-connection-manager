import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/core/logging/app_logger.dart';
import 'package:handu_link/core/platform/capabilities.dart';
import 'package:handu_link/core/platform/local_process.dart';
import 'package:handu_link/core/utilities/cancellation.dart';

void main() {
  final posix = !Platform.isWindows;
  final sh = posix ? '/bin/sh' : '';

  group('check', () {
    test('only full paths are started', () {
      final r = LocalProcessRunner(os: HostOs.linux);
      expect(r.check('sh', []), isNotNull);
      expect(r.check('./sh', []), isNotNull);
      expect(r.check('', []), isNotNull);
      expect(r.check('/bin/sh', ['-c', 'x']), isNull);
      final w = LocalProcessRunner(os: HostOs.windows);
      expect(w.check(r'C:\Tools\aws.exe', []), isNull);
      expect(w.check('aws.exe', []), isNotNull);
      expect(w.check('/usr/bin/aws', []), isNotNull);
      expect(w.check(r'\\server\share\aws.exe', []), isNull);
    });

    test('NUL characters are refused', () {
      expect(LocalProcessRunner(os: HostOs.linux).check('/bin/echo', ['a\x00b']), isNotNull);
    });

    test('.cmd and .bat arguments that cmd.exe would read are refused', () {
      final w = LocalProcessRunner(os: HostOs.windows);
      const az = r'C:\Program Files\Azure\az.cmd';
      expect(w.check(az, ['vm', 'list', '--output', 'json']), isNull);
      for (final bad in ['a"b', '%PATH%', 'a^b', 'a&calc', 'a|b', '<x', '>x', '!x!', 'a\nb', 'a\rb']) {
        expect(w.check(az, ['vm', bad]), isNotNull, reason: bad);
      }
      expect(w.check(r'C:\a&b\az.BAT', []), isNotNull);
      // The same arguments are fine for a real program.
      expect(w.check(r'C:\Tools\aws.exe', ['a&b', '%x%']), isNull);
      // And on other systems, where no cmd.exe is involved.
      expect(LocalProcessRunner(os: HostOs.linux).check('/opt/az.cmd', ['a&b']), isNull);
      expect(LocalProcessRunner.isBatchFile(r'C:\x\AZ.CMD'), isTrue);
      expect(LocalProcessRunner.isBatchFile(r'C:\x\az.exe'), isFalse);
    });

    test('a batch file is recognised whatever Windows drops from its name', () {
      for (final path in [r'C:\x\a.CMD', r'C:\x\a.cmd.', r'C:\x\a.cmd ', r'C:\x\a.bat. .', r'C:\x\a.cmd:x']) {
        expect(LocalProcessRunner.isBatchFile(path), isTrue, reason: path);
      }
      final w = LocalProcessRunner(os: HostOs.windows);
      for (final path in [r'C:\x\a.cmd.', r'C:\x\a.cmd ', r'C:\x\a.exe:x']) {
        expect(w.check(path, ['vm', 'list']), isNotNull, reason: path);
        expect(w.check(path, ['a&calc']), isNotNull, reason: path);
      }
      expect(w.check(r'C:\x\a.cmd', ['vm', 'list']), isNull);
    });
  });

  test('descendants are found deepest first, without loops', () {
    // 1 → 2 → 3, 1 → 4, 5 unrelated, 6 ↔ 7 loop.
    final tree = LocalProcessRunner.descendantsOf(1, {2: 1, 3: 2, 4: 1, 5: 9, 6: 7, 7: 6});
    expect(tree, [3, 2, 4]);
    expect(LocalProcessRunner.descendantsOf(6, {6: 7, 7: 6}), [7]);
  });

  group('running', () {
    final runner = LocalProcessRunner(killGrace: const Duration(milliseconds: 500));

    test('arguments reach the program literally, without a shell', () async {
      final r = await runner.run('/bin/echo', [r'$(id)', '`id`', 'a;b', '"q"', "it's"]);
      expect(r.ok, isTrue);
      expect(
        r.stdout.trim(),
        r'$(id) `id` a;b "q" '
        "it's",
      );
    }, skip: !posix);

    test('exit codes, stderr and stdin come back', () async {
      final r = await runner.run(sh, ['-c', 'cat; echo oops >&2; exit 3'], stdin: 'hello');
      expect(r.exitCode, 3);
      expect(r.ok, isFalse);
      expect(r.stdout, 'hello');
      expect(r.stderr.trim(), 'oops');
    }, skip: !posix);

    test('the child gets exactly the environment given', () async {
      final r = await runner.run('/usr/bin/env', [], environment: {'ONLY': 'this'});
      expect(r.stdout.trim(), 'ONLY=this');
    }, skip: !posix || !File('/usr/bin/env').existsSync());

    test('by default the AppImage variables are left out', () async {
      final r = await runner.run('/usr/bin/env', []);
      for (final name in ['APPDIR=', 'APPIMAGE=', 'ARGV0=', 'OWD=']) {
        expect(r.stdout.split('\n').any((l) => l.startsWith(name)), isFalse);
      }
    }, skip: !posix || !File('/usr/bin/env').existsSync());

    test('output beyond the limit is dropped', () async {
      final r = await runner.run(sh, ['-c', 'head -c 100000 /dev/zero | tr "\\0" a'], maxOutputBytes: 1000);
      expect(r.stdout.length, 1000);
      expect(r.stdoutTruncated, isTrue);
      expect(r.stderrTruncated, isFalse);
    }, skip: !posix);

    test('relative paths and missing programs are refused before anything starts', () async {
      await expectLater(
        runner.run('sh', ['-c', 'true']),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.validation)),
      );
      await expectLater(
        // A full path on this system that names nothing.
        runner.run(Platform.isWindows ? r'C:\no\such\program.exe' : '/no/such/program', []),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.notFound)),
      );
    });

    test('a timeout stops the program and its children', () async {
      final dir = await Directory.systemTemp.createTemp('lp-');
      addTearDown(() => dir.delete(recursive: true));
      final pidFile = '${dir.path}/child.pid';
      final watch = Stopwatch()..start();
      await expectLater(
        runner.run(sh, ['-c', 'sleep 30 & echo \$! > $pidFile; wait'], timeout: const Duration(milliseconds: 600)),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.timeout)),
      );
      expect(watch.elapsed, lessThan(const Duration(seconds: 10)));
      final child = int.parse(File(pidFile).readAsStringSync().trim());
      // The grandchild (sleep) is gone too, not orphaned.
      await Future<void>.delayed(const Duration(milliseconds: 200));
      // Gone, or a zombie waiting for init to reap it.
      final stat = File('/proc/$child/stat');
      if (stat.existsSync()) {
        final text = stat.readAsStringSync();
        expect(text.substring(text.lastIndexOf(')') + 2)[0], 'Z');
      }
    }, skip: !Platform.isLinux);

    test('a program that ignores SIGTERM is killed', () async {
      await expectLater(
        runner.run(sh, ['-c', 'trap "" TERM; sleep 30'], timeout: const Duration(milliseconds: 300)),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.timeout)),
      );
    }, skip: !posix);

    test('cancelling stops the program', () async {
      final cancel = CancellationToken();
      final run = runner.run(sh, ['-c', 'sleep 30'], cancel: cancel);
      await Future<void>.delayed(const Duration(milliseconds: 200));
      cancel.cancel();
      await expectLater(run, throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.cancelled)));
    }, skip: !posix);

    test('only the name, exit code, duration and sizes are logged', () async {
      AppLogging.init();
      await runner.run('/bin/echo', ['secret-argument-value']);
      final logged = AppLogging.entries.where((e) => e.logger == 'local_process').toList();
      expect(logged, isNotEmpty);
      final last = logged.last;
      expect(last.context['program'], 'echo');
      expect(last.context.keys, containsAll(['exitCode', 'ms', 'stdoutBytes', 'stderrBytes']));
      final text = logged.map((e) => e.toJson().toString()).join();
      expect(text, isNot(contains('secret-argument-value')));
      expect(text, isNot(contains('/bin/')));
    }, skip: !posix);
  });

  test('Windows trees are stopped with taskkill /T /F', () async {
    final started = <(String, List<String>)>[];
    final fake = _FakeProcess();
    final runner = LocalProcessRunner(
      os: HostOs.windows,
      fileExists: (_) => true,
      start: (exe, args, {workingDirectory, environment, includeParentEnvironment = true, runInShell = false}) async {
        started.add((exe, args));
        return exe.toLowerCase().endsWith('taskkill.exe') ? _FakeProcess(exitWith: 0) : fake;
      },
    );
    await expectLater(
      runner.run(r'C:\Tools\aws.exe', ['ec2'], timeout: const Duration(milliseconds: 50)),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.timeout)),
    );
    expect(started.last.$1.toLowerCase(), endsWith(r'\system32\taskkill.exe'));
    expect(started.last.$2, ['/PID', '${fake.pid}', '/T', '/F']);
  });
}

class _FakeProcess implements Process {
  _FakeProcess({int? exitWith}) {
    if (exitWith != null) _exit.complete(exitWith);
  }

  final _exit = Completer<int>();
  final _out = StreamController<List<int>>();
  final _err = StreamController<List<int>>();

  @override
  int get pid => 4242;

  @override
  Future<int> get exitCode => _exit.future;

  @override
  Stream<List<int>> get stdout => _out.stream;

  @override
  Stream<List<int>> get stderr => _err.stream;

  @override
  IOSink get stdin => IOSink(StreamController<List<int>>().sink);

  @override
  bool kill([ProcessSignal signal = ProcessSignal.sigterm]) {
    if (!_exit.isCompleted) _exit.complete(-1);
    unawaited(_out.close());
    unawaited(_err.close());
    return true;
  }
}
