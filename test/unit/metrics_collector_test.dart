import 'dart:io';
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_connection_manager/core/errors/app_exception.dart';
import 'package:handu_connection_manager/core/utilities/cancellation.dart';
import 'package:handu_connection_manager/domain/entities/execution_policy.dart';
import 'package:handu_connection_manager/domain/entities/server_metrics.dart';
import 'package:handu_connection_manager/domain/services/server_readings.dart';
import 'package:handu_connection_manager/features/remote/command_runner.dart';
import 'package:handu_connection_manager/features/remote/local_process_runner.dart';
import 'package:handu_connection_manager/features/server_monitoring/metrics_collector.dart';

/// Answers with whatever [reply] returns for the script it was given.
class _ScriptedRunner implements CommandRunner {
  _ScriptedRunner(this.reply);
  final (String, String) Function(String script) reply;
  final scripts = <String>[];

  @override
  String get label => 'deploy@web-1';

  @override
  Future<CommandResult> run(
    String command, {
    Duration timeout = const Duration(seconds: 30),
    CancellationToken? cancel,
    Elevation elevation = Elevation.none,
    String? input,
    int maxOutputBytes = 4 << 20,
  }) async {
    scripts.add(command);
    final (stdout, stderr) = reply(command);
    return CommandResult(
      command: command,
      exitCode: stderr.isEmpty ? 0 : 127,
      stdout: stdout,
      stderr: stderr,
      duration: Duration.zero,
    );
  }

  @override
  Future<RunningCommand> stream(String command, {Elevation elevation = Elevation.none}) => throw UnimplementedError();
}

/// Runs scripts with this computer's own `sh`, as a server would.
class _LocalShell implements CommandRunner {
  @override
  String get label => 'this computer';

  @override
  Future<CommandResult> run(
    String command, {
    Duration timeout = const Duration(seconds: 30),
    CancellationToken? cancel,
    Elevation elevation = Elevation.none,
    String? input,
    int maxOutputBytes = 4 << 20,
  }) => const LocalProcessRunner().run('sh', ['-c', command], timeout: timeout, maxOutputBytes: maxOutputBytes);

  @override
  Future<RunningCommand> stream(String command, {Elevation elevation = Elevation.none}) => throw UnimplementedError();
}

/// The nonce of a script: the text after `@@hcm-` up to the colon.
String nonceOf(String script) => RegExp(r'@@hcm-([a-z0-9]+):').firstMatch(script)!.group(1)!;

void main() {
  ShellMetricsCollector collector(CommandRunner runner, {ExecutionPolicy policy = ExecutionPolicy.approval}) =>
      ShellMetricsCollector(runner: runner, server: 'web-1', policy: () async => policy, random: Random(7));

  test('nothing runs on a server with commands from the app off', () async {
    final runner = _ScriptedRunner((_) => ('', ''));
    final c = collector(runner, policy: ExecutionPolicy.off);
    await expectLater(
      c.snapshot(ProbeSection.values.toSet()),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.notAllowed)),
    );
    await expectLater(c.facts(), throwsA(isA<AppException>()));
    expect(runner.scripts, isEmpty);
  });

  test('a read-only server runs the probe, with a new marker every time', () async {
    final runner = _ScriptedRunner((script) {
      final n = nonceOf(script);
      return ('@@hcm-$n:uptime\n100.5 3\n@@hcm-$n:loadavg\n0.5 0.4 0.3 1/90 7\n@@hcm-$n:end\n', '');
    });
    final c = collector(runner, policy: ExecutionPolicy.readOnly);
    final a = await c.snapshot({ProbeSection.load});
    final b = await c.snapshot({ProbeSection.load});
    expect((a.load?.one, a.uptime), (0.5, const Duration(milliseconds: 100500)));
    expect(a.problems, isEmpty);
    expect(b.load?.five, 0.4);
    expect(nonceOf(runner.scripts[0]), isNot(nonceOf(runner.scripts[1])));
  });

  test('output that tries to pose as a section is not believed', () async {
    final runner = _ScriptedRunner((script) {
      final n = nonceOf(script);
      // A process name cannot know this poll's marker; a guessed one is data.
      return ('@@hcm-$n:loadavg\n@@hcm-aaaaaaaaaaaaaaaa:loadavg\n9.9 9.9 9.9\n@@hcm-$n:end\n', '');
    });
    final s = await collector(runner).snapshot({ProbeSection.load});
    expect(s.load, isNull);
    expect(s.problems, ['The load average could not be read.']);
  });

  test('other systems are reported as not supported', () async {
    final freebsd = _ScriptedRunner((script) => ('@@hcm-${nonceOf(script)}:uname\nFreeBSD fw 14.1 amd64\n', ''));
    final facts = await collector(freebsd).facts();
    expect(facts.kernelName, 'FreeBSD');
    expect(
      () => ensureSupported(facts, 'fw'),
      throwsA(
        isA<AppException>()
            .having((e) => e.kind, 'kind', FailureKind.unsupported)
            .having((e) => e.message, 'message', contains('fw runs FreeBSD')),
      ),
    );

    final windows = _ScriptedRunner((_) => ('', "'sh' is not recognized as an internal or external command"));
    await expectLater(
      collector(windows).facts(),
      throwsA(
        isA<AppException>()
            .having((e) => e.kind, 'kind', FailureKind.unsupported)
            .having((e) => e.hint, 'hint', contains('not recognized')),
      ),
    );
    expect(() => ensureSupported(const HostFacts(kernelName: 'Linux'), 'x'), returnsNormally);

    // What the server wrote is shown as it is, never as text that reorders
    // itself or poses as something else.
    final rlo = String.fromCharCode(0x202e), esc = String.fromCharCode(0x1b);
    final hostile = _ScriptedRunner((_) => ('', 'nope ${rlo}txt.exe$esc[2J\r\n\tsecond line'));
    await expectLater(
      collector(hostile).facts(),
      throwsA(isA<AppException>().having((e) => e.hint, 'hint', 'nope ?txt.exe?[2J\n  second line')),
    );
  });

  test('the real scripts work on a Linux system and give rates on the second snapshot', () async {
    final c = collector(_LocalShell(), policy: ExecutionPolicy.readOnly);
    final facts = await c.facts();
    expect(facts.isLinux, isTrue);
    expect(facts.cpuCount, greaterThan(0));
    expect(facts.users, isNotEmpty);
    final all = ProbeSection.values.toSet();
    final first = await c.snapshot(all);
    expect(first.problems, isEmpty);
    expect(first.cpu!.cores, hasLength(greaterThan(0)));
    expect(first.memory!.total, greaterThan(0));
    expect(first.filesystems.map((f) => f.mountPoint), contains('/'));
    expect(first.processes!.map((p) => p.pid), contains(pid));
    expect(first.network.map((n) => n.name), contains('lo'));
    await Future<void>.delayed(const Duration(milliseconds: 300));
    final second = await c.snapshot(all);
    final reading = ServerReadings.between(first, second, facts);
    expect(reading.restarted, isFalse);
    expect(reading.cpuPercent, inInclusiveRange(0, 100));
    expect(reading.processes!.where((p) => p.cpuPercent != null), isNotEmpty);
    final me = reading.processes!.firstWhere((p) => p.process.pid == pid);
    expect(me.memoryBytes, greaterThan(0));
  }, skip: Platform.isLinux ? false : 'needs Linux');

  test('on a real system, a process that renamed itself with a line break is shown as itself', () async {
    final p = await Process.start('sh', ['-c', r'printf "x\n1 (fake" > /proc/$$/comm; sleep 30']);
    addTearDown(p.kill);
    final comm = File('/proc/${p.pid}/comm');
    for (var i = 0; i < 100 && !comm.readAsStringSync().startsWith('x'); i++) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(comm.readAsStringSync(), 'x\n1 (fake\n');
    final s = await collector(_LocalShell(), policy: ExecutionPolicy.readOnly).snapshot({ProbeSection.processes});
    expect(s.problems, isEmpty);
    final byPid = {for (final x in s.processes!) x.pid: x};
    expect(byPid[p.pid]?.name, 'x?1 (fake');
    expect(s.processes!.where((x) => x.name == 'fake'), isEmpty);
  }, skip: Platform.isLinux ? false : 'needs Linux');
}
