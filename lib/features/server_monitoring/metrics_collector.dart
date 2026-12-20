import 'dart:isolate';
import 'dart:math';

import '../../core/errors/app_exception.dart';
import '../../core/utilities/cancellation.dart';
import '../../domain/entities/execution_policy.dart';
import '../../domain/entities/server_metrics.dart';
import '../../domain/services/execution_gate.dart';
import '../../domain/services/linux_probe.dart';
import '../remote/command_runner.dart';

/// Reads what a server reports about itself.
///
/// The implementation today runs shell commands over SSH
/// ([ShellMetricsCollector]). A small agent on the server could implement
/// the same two calls later; nothing above this interface would change.
abstract interface class MetricsCollector {
  /// Who and where, for messages.
  String get label;

  /// What the server is: system, processors, memory page size, users.
  Future<HostFacts> facts({CancellationToken? cancel});

  /// One snapshot of the [sections] asked for.
  Future<ProbeSnapshot> snapshot(Set<ProbeSection> sections, {CancellationToken? cancel});
}

/// Monitoring reads Linux's /proc and /sys; other systems are reported as
/// not supported rather than shown with empty or wrong numbers.
void ensureSupported(HostFacts facts, String server) {
  if (facts.isLinux) return;
  throw AppException(
    FailureKind.unsupported,
    facts.kernelName.isEmpty
        ? '$server did not answer like a Linux server, and monitoring works only with Linux servers for now.'
        : 'Monitoring works only with Linux servers for now; $server runs ${facts.kernelName}.',
  );
}

/// Runs [LinuxProbe]'s read-only scripts through a [CommandRunner].
///
/// Before each run it asks [ExecutionGate] with the server's policy as
/// saved at that moment: the scripts are read-only, so they run unless
/// commands from the app are off for the server.
class ShellMetricsCollector implements MetricsCollector {
  ShellMetricsCollector({
    required this.runner,
    required this.server,
    required this.policy,
    Random? random,
    DateTime Function()? clock,
  }) : _random = random ?? Random.secure(),
       _clock = clock ?? DateTime.now;

  final CommandRunner runner;

  /// The server's name, for messages.
  final String server;

  /// The server's execution policy as saved now.
  final Future<ExecutionPolicy> Function() policy;

  final Random _random;
  final DateTime Function() _clock;

  static const factsTimeout = Duration(seconds: 20);
  static const snapshotTimeout = Duration(seconds: 15);

  @override
  String get label => runner.label;

  @override
  Future<HostFacts> facts({CancellationToken? cancel}) async {
    final nonce = _nonce();
    final result = await _run(LinuxProbe.factsScript(nonce), factsTimeout, 512 << 10, cancel);
    final facts = LinuxProbe.parseFacts(result.stdout, nonce);
    if (facts.kernelName.isEmpty && result.summary.isNotEmpty) {
      throw AppException(
        FailureKind.unsupported,
        '$server did not answer like a Linux server, and monitoring works only with Linux servers for now.',
        hint: result.summary,
      );
    }
    return facts;
  }

  @override
  Future<ProbeSnapshot> snapshot(Set<ProbeSection> sections, {CancellationToken? cancel}) async {
    final nonce = _nonce();
    final limit = sections.contains(ProbeSection.processes) ? 8 << 20 : 1 << 20;
    final result = await _run(LinuxProbe.snapshotScript(nonce, sections), snapshotTimeout, limit, cancel);
    final at = _clock();
    if (!sections.contains(ProbeSection.processes)) {
      return LinuxProbe.parseSnapshot(result.stdout, nonce, sections, at: at);
    }
    // Every process's line is read: tens of milliseconds on a busy server,
    // every few seconds while the list is open, so not on the window's thread.
    final output = result.stdout;
    return Isolate.run(
      () => LinuxProbe.parseSnapshot(output, nonce, sections, at: at),
      debugName: 'Reading the process list',
    );
  }

  Future<CommandResult> _run(String script, Duration timeout, int limit, CancellationToken? cancel) async {
    final decision = ExecutionGate.decide(policy: await policy(), command: script, server: server);
    switch (decision) {
      case ExecutionRefused(:final reason):
        throw AppException(FailureKind.notAllowed, reason);
      case ExecutionNeedsApproval():
        // The scripts are built from read-only commands; a test checks it.
        throw StateError('The monitoring script is not read-only: ${decision.assessment.reasons}');
      case ExecutionAllowed():
        break;
    }
    return runner.run(script, timeout: timeout, cancel: cancel, maxOutputBytes: limit);
  }

  String _nonce() {
    const chars = 'abcdefghijklmnopqrstuvwxyz0123456789';
    return String.fromCharCodes(List.generate(16, (_) => chars.codeUnitAt(_random.nextInt(chars.length))));
  }
}
