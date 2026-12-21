import '../../core/errors/app_exception.dart';
import '../../core/utilities/cancellation.dart';
import '../../domain/entities/entities.dart';
import '../../domain/protocols/check_result.dart';
import '../activity/activity_recorder.dart';
import '../ssh/ssh_target.dart';
import 'check_support.dart';
import 'ssh_check.dart';

/// Checks that a saved SSH connection's server answers, without logging in.
///
/// A connection through jump hosts cannot be checked from here without
/// logging in to them, so the first jump host, the one this device
/// connects to, is checked instead, and the result says so.
///
/// A connection that goes through a proxy is not checked at all: a direct
/// check would look up and contact the server from this device, which is
/// exactly what the proxy is there to prevent.
class ConnectionChecker {
  ConnectionChecker({required this.resolveTarget, this.activity, SshCheck Function(Duration timeout)? sshCheck})
    : _sshCheck = sshCheck ?? ((timeout) => SshCheck(timeout: timeout));

  final Future<SshTarget> Function(ConnectionProfile profile) resolveTarget;
  final ActivityRecorder? activity;
  final SshCheck Function(Duration timeout) _sshCheck;

  Future<CheckResult> check(ConnectionProfile profile, {CancellationToken? cancel}) async {
    final SshTarget target;
    try {
      target = await resolveTarget(profile);
    } on AppException catch (e) {
      return CheckResult(
        at: DateTime.now(),
        target: profile.displayAddress,
        outcome: CheckOutcome.failed,
        summary: e.message,
        failure: e,
      );
    }
    final hop = target.jumpChain.isEmpty ? target : target.jumpChain.first;
    final proxy = target.firstHopProxy;
    if (proxy != null) {
      final result = CheckResult(
        at: DateTime.now(),
        target: hostPort(hop.host, hop.port),
        outcome: CheckOutcome.warning,
        summary: 'Not checked: this connection goes through the proxy "${proxy.name}"',
        notes: [
          'A direct check would contact ${hostPort(hop.host, hop.port)} from this device, bypassing the proxy. '
              'Connect to "${profile.name}" to test it through the proxy.',
        ],
      );
      await _record(profile, result);
      return result;
    }
    final notes = [
      if (target.jumpChain.isNotEmpty)
        'Checked the first jump host, ${hop.label} (${hostPort(hop.host, hop.port)}). '
            '"${profile.name}" is reached through it and was not checked itself.',
    ];
    final result = await _sshCheck(hop.connectTimeout).run(hop.host, hop.port, cancel: cancel, notes: notes);
    await _record(profile, result);
    return result;
  }

  Future<void> _record(ConnectionProfile profile, CheckResult result) async {
    await activity?.record(
      ActivityCategory.connection,
      'reachability_check',
      outcome: switch (result.outcome) {
        _ when result.failure?.kind == FailureKind.cancelled => ActivityOutcome.cancelled,
        CheckOutcome.ok => ActivityOutcome.success,
        CheckOutcome.warning => ActivityOutcome.info,
        CheckOutcome.failed => ActivityOutcome.failure,
      },
      summary: 'Checked "${profile.name}": ${result.summary}',
      connectionId: profile.id,
      target: result.target,
      duration: result.latency,
      details: {if (result.notes.isNotEmpty) 'notes': result.notes.join(' ')},
    );
  }
}
