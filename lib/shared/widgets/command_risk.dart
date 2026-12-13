import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../app/theme/app_theme.dart';
import '../../core/security/command_policy.dart';
import '../../domain/services/execution_gate.dart';
import 'common.dart';

/// What a command can do and, once a server is chosen, what that server's
/// policy makes of it. Shown wherever the app is about to run a command
/// without a terminal, so that approving it is an informed choice.
class CommandRiskNote extends StatelessWidget {
  const CommandRiskNote({super.key, required this.assessment, this.decision, this.server});

  final CommandAssessment assessment;

  /// The policy's verdict for the chosen server; null before one is chosen.
  final ExecutionDecision? decision;

  /// The chosen server's name.
  final String? server;

  /// The label for the button that starts the command.
  static String actionLabel(ExecutionDecision? decision, {String run = 'Run'}) =>
      decision is ExecutionNeedsApproval ? 'Approve and run' : run;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // Colour always comes with an icon and a word.
    final (icon, color) = switch (assessment.risk) {
      CommandRisk.readOnly => (LucideIcons.eye, theme.colorScheme.mutedForeground),
      CommandRisk.modifying => (LucideIcons.pencilLine, StatusColors.warning),
      CommandRisk.destructive => (LucideIcons.triangleAlert, StatusColors.danger),
    };
    final reasons = assessment.reasons.take(3).join('; ');
    return Semantics(
      container: true,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(icon, size: 14, color: color),
              ),
              const SizedBox(width: Space.xs),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: assessment.risk.label,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      if (reasons.isNotEmpty) TextSpan(text: ': $reasons'),
                    ],
                  ),
                ).xSmall(),
              ),
            ],
          ),
          if (assessment.readsSecrets) ...[
            const SizedBox(height: Space.xs),
            Text(
              'Its output may contain secrets (${assessment.sensitive.join(', ')}). '
              'It is kept in the job log on this computer only.',
            ).xSmall().muted(),
          ],
          switch (decision) {
            ExecutionRefused(:final reason) => Padding(
              padding: const EdgeInsets.only(top: Space.sm),
              // The reason names the server; the server was just chosen above.
              child: ErrorPanel(message: 'Not allowed on this server.', hint: reason),
            ),
            ExecutionNeedsApproval() => Padding(
              padding: const EdgeInsets.only(top: Space.xs),
              child: Text(
                '${server ?? 'This server'} asks before commands that may change the system. '
                '"Approve and run" approves this run only.',
              ).xSmall().muted(),
            ),
            ExecutionAllowed() || null => const SizedBox.shrink(),
          },
        ],
      ),
    );
  }
}
