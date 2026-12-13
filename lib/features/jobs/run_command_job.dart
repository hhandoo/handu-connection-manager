import 'dart:convert';

import '../../core/errors/app_exception.dart';
import '../../domain/entities/job.dart';
import '../../domain/interfaces/repositories.dart';
import '../../domain/services/execution_gate.dart';
import '../remote/command_runner.dart';
import '../remote/remote_access.dart';
import 'job_engine.dart';

/// Runs one shell command on one saved server and keeps its output in the
/// job log.
///
/// The user starts it (a snippet run in the background); nothing creates
/// these jobs on its own. Destructive commands are confirmed before the job
/// is submitted, and the job is never retried automatically, because a
/// command is not known to be safe to run twice.
///
/// The server's execution policy is applied again just before the command
/// is sent, since it may have changed while the job waited: a command that
/// may change the system runs only if the user approved it when starting
/// the job, and never on a read-only server or one with commands off.
class RunCommandJob implements JobHandler {
  RunCommandJob({required this.connections, required this.access});

  static const id = 'command.run';

  final ConnectionRepository connections;
  final RemoteAccess access;

  /// Parameters for [JobEngine.submit].
  ///
  /// [approved] records that the user approved a command that may change
  /// the system; set it only from a person's explicit approval.
  static Map<String, Object?> params({
    required String command,
    Elevation elevation = Elevation.none,
    Duration timeout = const Duration(minutes: 10),
    bool approved = false,
  }) => {
    'command': command,
    'elevation': elevation.name,
    'timeoutSeconds': timeout.inSeconds,
    if (approved) 'approved': true,
  };

  @override
  String get kind => id;

  @override
  Future<Map<String, Object?>?> run(JobContext context) async {
    final job = context.job;
    final command = job.params['command'];
    if (command is! String || command.trim().isEmpty) {
      throw AppException(FailureKind.validation, 'The job has no command to run.');
    }
    final elevation = job.params['elevation'] == Elevation.sudo.name ? Elevation.sudo : Elevation.none;
    final timeout = Duration(seconds: (job.params['timeoutSeconds'] as num?)?.toInt() ?? 600);
    final connectionId = job.connectionId;
    final profile = connectionId == null ? null : await connections.getById(connectionId);
    if (profile == null) {
      throw AppException(FailureKind.notFound, 'The server of this job is no longer saved.');
    }

    final approved = job.params['approved'] == true;
    final decision = ExecutionGate.decide(
      policy: profile.executionPolicy,
      command: command,
      server: profile.name,
      approved: approved,
    );
    switch (decision) {
      case ExecutionRefused(:final reason):
        throw AppException(FailureKind.notAllowed, reason);
      case ExecutionNeedsApproval():
        throw AppException(
          FailureKind.notAllowed,
          '${profile.name} asks before commands that may change the system, and this one was not approved.',
          hint: 'Use "Run again" to see the command and approve it.',
        );
      case ExecutionAllowed(:final assessment):
        context.log(
          'Commands from the app on ${profile.name}: ${profile.executionPolicy.label}. '
          'This command: ${assessment.risk.label.toLowerCase()}'
          '${!assessment.isReadOnly && approved ? ', approved when the job was started' : ''}.',
        );
    }

    context.log('Connecting to ${profile.name} (${profile.username}@${profile.host}).');
    final lease = await access.lease(profile);
    try {
      context.log('${elevation == Elevation.sudo ? '# (sudo) ' : r'$ '}$command');
      final result = await lease.runner.run(
        command,
        timeout: timeout,
        cancel: context.cancel,
        elevation: elevation,
        maxOutputBytes: 1 << 20,
      );
      context.output(const LineSplitter().convert(result.stdout));
      if (result.stdoutTruncated) context.log('Output beyond 1 MiB was not kept.', level: JobLogLevel.warning);
      for (final line in const LineSplitter().convert(result.stderr)) {
        context.log(line, level: JobLogLevel.warning);
      }
      result.orThrow(action: 'The command');
      return {'exitCode': result.exitCode, 'durationMs': result.duration.inMilliseconds};
    } finally {
      await lease.release();
    }
  }
}
