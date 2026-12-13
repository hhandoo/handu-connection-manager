import 'package:collection/collection.dart';

/// Where a job's work runs, which decides what happens to it when the app
/// closes or the network drops (ARCHITECTURE_EVOLUTION.md → Background jobs).
enum JobExecutionMode {
  /// On this computer, inside the app.
  local,

  /// Commands over SSH channels held by the app; the outcome on the server is
  /// unknown when the app goes away mid-way.
  sshSession,

  /// A program started by the app on this computer (`ansible-playbook`).
  external;

  static JobExecutionMode parse(String? v) =>
      JobExecutionMode.values.firstWhereOrNull((e) => e.name == v) ?? JobExecutionMode.local;
}

enum JobState {
  queued('Queued'),
  running('Running'),
  completed('Completed'),
  failed('Failed'),
  cancelled('Cancelled'),

  /// The app closed or crashed while the job ran. Whether the work finished
  /// is not known.
  interrupted('Interrupted');

  const JobState(this.label);
  final String label;

  bool get isFinished => this != queued && this != running;

  static JobState parse(String? v) => JobState.values.firstWhereOrNull((e) => e.name == v) ?? JobState.interrupted;
}

/// A background job as stored. Parameters and results are JSON-compatible
/// values without secrets.
class JobRecord {
  const JobRecord({
    required this.id,
    required this.kind,
    required this.title,
    required this.state,
    required this.executionMode,
    required this.createdAt,
    required this.updatedAt,
    this.connectionId,
    this.params = const {},
    this.result,
    this.progress,
    this.progressLabel = '',
    this.attempts = 0,
    this.maxAttempts = 1,
    this.timeout,
    this.idempotent = false,
    this.errorMessage,
    this.startedAt,
    this.finishedAt,
  });

  final String id;

  /// The handler that runs it, such as `command.run`.
  final String kind;
  final String title;
  final JobState state;
  final JobExecutionMode executionMode;
  final String? connectionId;
  final Map<String, Object?> params;
  final Map<String, Object?>? result;

  /// 0 to 1, or null when the job cannot tell.
  final double? progress;
  final String progressLabel;
  final int attempts;
  final int maxAttempts;
  final Duration? timeout;

  /// Running it again does no harm; only such jobs are retried
  /// automatically.
  final bool idempotent;

  /// Redacted.
  final String? errorMessage;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? startedAt;
  final DateTime? finishedAt;

  Duration? get duration => startedAt == null ? null : (finishedAt ?? DateTime.now()).difference(startedAt!);

  JobRecord copyWith({
    JobState? state,
    Map<String, Object?>? params,
    Map<String, Object?>? Function()? result,
    double? Function()? progress,
    String? progressLabel,
    int? attempts,
    String? Function()? errorMessage,
    DateTime? updatedAt,
    DateTime? Function()? startedAt,
    DateTime? Function()? finishedAt,
  }) => JobRecord(
    id: id,
    kind: kind,
    title: title,
    state: state ?? this.state,
    executionMode: executionMode,
    connectionId: connectionId,
    params: params ?? this.params,
    result: result != null ? result() : this.result,
    progress: progress != null ? progress() : this.progress,
    progressLabel: progressLabel ?? this.progressLabel,
    attempts: attempts ?? this.attempts,
    maxAttempts: maxAttempts,
    timeout: timeout,
    idempotent: idempotent,
    errorMessage: errorMessage != null ? errorMessage() : this.errorMessage,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    startedAt: startedAt != null ? startedAt() : this.startedAt,
    finishedAt: finishedAt != null ? finishedAt() : this.finishedAt,
  );
}

enum JobLogLevel {
  info,
  warning,
  error,

  /// A line of command output.
  output;

  static JobLogLevel parse(String? v) => JobLogLevel.values.firstWhereOrNull((e) => e.name == v) ?? JobLogLevel.info;
}

class JobLogEntry {
  const JobLogEntry({
    required this.id,
    required this.jobId,
    required this.at,
    required this.level,
    required this.message,
  });
  final int id;
  final String jobId;
  final DateTime at;
  final JobLogLevel level;

  /// Redacted.
  final String message;
}
