import '../../core/security/command_policy.dart';
import '../entities/execution_policy.dart';

/// What [ExecutionGate.decide] concluded about one command on one server.
sealed class ExecutionDecision {
  const ExecutionDecision(this.assessment);

  /// What the command can do, whatever the decision.
  final CommandAssessment assessment;
}

/// The command may run.
final class ExecutionAllowed extends ExecutionDecision {
  const ExecutionAllowed(super.assessment);
}

/// The command may run once a person approves it in the app. Nothing that
/// runs on its own (a schedule, the assistant, an MCP client) can give that
/// approval.
final class ExecutionNeedsApproval extends ExecutionDecision {
  const ExecutionNeedsApproval(super.assessment);
}

/// The server's policy does not let the command run, approved or not.
final class ExecutionRefused extends ExecutionDecision {
  const ExecutionRefused(super.assessment, this.reason);

  /// For the user: what the policy is and why the command falls outside it.
  final String reason;
}

/// Applies a server's [ExecutionPolicy] to a command the app is about to run
/// there without a terminal.
///
/// Every path that runs such commands asks it twice: before the work is
/// started, so the user can approve or is told why not, and again just
/// before the command is sent, because the policy may have changed in
/// between. The second check cannot ask anyone: it only honours an approval
/// given at the first.
abstract final class ExecutionGate {
  static ExecutionDecision decide({
    required ExecutionPolicy policy,
    required String command,
    required String server,
    bool approved = false,
  }) {
    final assessment = CommandPolicy.assess(command);
    switch (policy) {
      case ExecutionPolicy.off:
        return ExecutionRefused(
          assessment,
          'Commands from the app are off for $server. Change this in the connection under '
          '"Commands from the app".',
        );
      case ExecutionPolicy.readOnly:
        if (assessment.isReadOnly) return ExecutionAllowed(assessment);
        final why = assessment.reasons.isEmpty ? '' : ': ${assessment.reasons.first}';
        return ExecutionRefused(
          assessment,
          '$server allows only read-only commands from the app, and this command '
          '${assessment.isDestructive ? 'looks destructive' : 'may change the system'}$why.',
        );
      case ExecutionPolicy.approval:
        if (assessment.isReadOnly || approved) return ExecutionAllowed(assessment);
        return ExecutionNeedsApproval(assessment);
    }
  }
}
