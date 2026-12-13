import 'dart:async';
import 'dart:collection';
import 'dart:math';

import 'package:logging/logging.dart';
import 'package:uuid/uuid.dart';

import '../../core/errors/app_exception.dart';
import '../../core/logging/app_logger.dart';
import '../../core/security/redaction.dart';
import '../../core/utilities/cancellation.dart';
import '../../domain/entities/activity_event.dart';
import '../../domain/entities/job.dart';
import '../../domain/interfaces/repositories.dart';
import '../activity/activity_recorder.dart';

final _log = Logger('jobs');
const _uuid = Uuid();

/// What a running job can do: write to its log, report progress and notice
/// that it was cancelled.
class JobContext {
  JobContext._(this.job, this._engine, this.cancel);

  /// The job as it was when this attempt started.
  final JobRecord job;

  /// Fires when the user cancels the job or its timeout passes. Pass it on
  /// to command runners so the work on the server stops too.
  final CancellationToken cancel;
  final JobEngine _engine;

  /// Adds a line to the job's log. Text is redacted before it is stored.
  void log(String message, {JobLogLevel level = JobLogLevel.info}) => _engine._append(job.id, level, message);

  /// Adds lines of command output.
  void output(Iterable<String> lines) {
    for (final l in lines) {
      _engine._append(job.id, JobLogLevel.output, l);
    }
  }

  /// [fraction] from 0 to 1, or null when it cannot be told.
  Future<void> progress(double? fraction, {String label = ''}) => _engine._progress(job.id, fraction, label);
}

/// Runs one kind of job.
abstract interface class JobHandler {
  /// The [JobRecord.kind] this handler runs.
  String get kind;

  /// Does the work. Returns a JSON-compatible result without secrets, or
  /// null. Throws to fail the job; [AppException]s that are retryable are
  /// retried when the job allows it.
  Future<Map<String, Object?>?> run(JobContext context);
}

/// Runs background jobs and keeps their state in the database.
///
/// - At most [concurrency] jobs run at once; the rest wait in order.
/// - A job left running by an earlier run of the app (closed or crashed) is
///   marked interrupted by [recover]: whether its work finished is unknown.
///   Jobs that were queued are left queued and not started: the app does
///   nothing on servers at start-up without the user, who resumes them.
/// - A failure is retried only for retryable errors (network, timeout,
///   disconnection) of a job marked idempotent, with exponential backoff.
/// - Log lines are redacted, shortened, capped per job and written in
///   batches.
class JobEngine {
  JobEngine({
    required this.repository,
    required Iterable<JobHandler> handlers,
    this.activity,
    this.concurrency = 3,
    DateTime Function()? clock,
    this.retryDelay = _defaultRetryDelay,
  }) : _clock = clock ?? DateTime.now {
    for (final h in handlers) {
      _handlers[h.kind] = h;
    }
  }

  static Duration _defaultRetryDelay(int attempt) => Duration(seconds: min(60, 2 << attempt));

  static const maxLogLines = 20000;
  static const maxLineLength = 4000;

  final JobRepository repository;
  final ActivityRecorder? activity;
  final int concurrency;
  final Duration Function(int attempt) retryDelay;
  final DateTime Function() _clock;

  final _handlers = <String, JobHandler>{};
  final _queue = Queue<String>();
  final _running = <String, CancellationToken>{};
  final _retryTimers = <String, Timer>{};
  final _inflight = <Future<void>>{};
  final _pendingLog = <String, List<({JobLogLevel level, String message, DateTime at})>>{};
  final _logCounts = <String, int>{};
  final _changes = StreamController<void>.broadcast();
  Timer? _flushTimer;
  bool _disposed = false;
  Future<int>? _recovery;
  bool _recovering = false;

  Iterable<String> get kinds => _handlers.keys;

  /// Fires when which jobs are running or waiting changes.
  Stream<void> get changes => _changes.stream;

  bool isRunning(String id) => _running.containsKey(id);

  /// Jobs running or waiting to run in this session.
  int get activeCount => _running.length + _queue.length + _retryTimers.length;

  /// Waiting to run in this session (as opposed to queued in an earlier
  /// session and waiting for the user to resume it).
  bool isScheduled(String id) => _queue.contains(id) || _retryTimers.containsKey(id) || _running.containsKey(id);

  /// Marks jobs that were running when the app last stopped as interrupted.
  /// Returns how many. Nothing starts until this has finished, so a job of
  /// this session is never mistaken for a leftover. Safe to call again.
  Future<int> recover() => _recovery ??= _recover();

  Future<int> _recover() async {
    _recovering = true;
    try {
      return await _markInterrupted();
    } finally {
      _recovering = false;
      _pump();
    }
  }

  Future<int> _markInterrupted() async {
    final stale = await repository.inStates({JobState.running});
    final now = _clock();
    for (final job in stale) {
      await repository.upsert(
        job.copyWith(
          state: JobState.interrupted,
          updatedAt: now,
          finishedAt: () => now,
          errorMessage: () => _interruptedMessage(job),
        ),
      );
      await repository.appendLog(job.id, JobLogLevel.warning, _interruptedMessage(job), at: now);
    }
    if (stale.isNotEmpty) _log.event('Marked interrupted jobs', {'count': stale.length});
    return stale.length;
  }

  static String _interruptedMessage(JobRecord job) => switch (job.executionMode) {
    JobExecutionMode.sshSession =>
      'The app closed while this job was running. Whether the work finished on the server is not known.',
    JobExecutionMode.external => 'The app closed while this job was running, which stopped the program it ran.',
    JobExecutionMode.local => 'The app closed while this job was running.',
  };

  /// Stores a new job and queues it. Returns its id.
  Future<String> submit({
    required String kind,
    required String title,
    JobExecutionMode mode = JobExecutionMode.local,
    String? connectionId,
    Map<String, Object?> params = const {},
    int maxAttempts = 1,
    Duration? timeout,
    bool idempotent = false,
  }) async {
    _checkOpen();
    if (!_handlers.containsKey(kind)) throw ArgumentError.value(kind, 'kind', 'no handler');
    final now = _clock();
    final job = JobRecord(
      id: _uuid.v4(),
      kind: kind,
      title: title,
      state: JobState.queued,
      executionMode: mode,
      connectionId: connectionId,
      params: params,
      maxAttempts: max(1, maxAttempts),
      timeout: timeout,
      idempotent: idempotent,
      createdAt: now,
      updatedAt: now,
    );
    await repository.upsert(job);
    _queue.add(job.id);
    _notify();
    _pump();
    return job.id;
  }

  /// Cancels a waiting or running job. A running job's handler is asked to
  /// stop through its [JobContext.cancel] token.
  Future<void> cancel(String id) async {
    final token = _running[id];
    if (token != null) {
      token.cancel();
      return;
    }
    final inQueue = _queue.remove(id);
    final retry = _retryTimers.remove(id)?..cancel();
    final waiting = inQueue || retry != null;
    if (waiting) _notify();
    final job = await repository.get(id);
    if (job == null || job.state.isFinished) return;
    if (!waiting && job.state != JobState.queued) return;
    await _finish(job, JobState.cancelled, message: 'Cancelled before it ran.');
  }

  /// Runs a job again: one queued in an earlier session, or one that failed,
  /// was cancelled or was interrupted. Its log is kept. [params], when given,
  /// replace the job's own, for example to record a new approval.
  Future<void> resume(String id, {Map<String, Object?>? params}) async {
    _checkOpen();
    if (isScheduled(id)) return;
    final job = await repository.get(id);
    if (job == null || job.state == JobState.running || job.state == JobState.completed) return;
    if (!_handlers.containsKey(job.kind)) {
      throw AppException(FailureKind.unsupported, 'This version of the app cannot run "${job.kind}" jobs.');
    }
    await repository.upsert(
      job.copyWith(
        state: JobState.queued,
        params: params,
        attempts: job.state == JobState.queued ? job.attempts : 0,
        progress: () => null,
        progressLabel: '',
        errorMessage: () => null,
        updatedAt: _clock(),
        finishedAt: () => null,
      ),
    );
    _append(id, JobLogLevel.info, 'Queued again by the user.');
    _queue.add(id);
    _notify();
    _pump();
  }

  /// Removes a job that is not running or waiting, with its log.
  Future<void> delete(String id) async {
    if (isScheduled(id)) {
      throw AppException(FailureKind.validation, 'Cancel the job before removing it.');
    }
    await repository.delete(id);
  }

  void _pump() {
    while (!_disposed && !_recovering && _running.length < concurrency && _queue.isNotEmpty) {
      final id = _queue.removeFirst();
      final token = CancellationToken();
      _running[id] = token;
      _notify();
      late final Future<void> run;
      run = _execute(id, token)
          .catchError((Object e, StackTrace st) {
            // Only reached when the database itself fails (for example
            // while the app shuts down); the job is recovered next start.
            _log.failure('Running a job failed', error: e, stackTrace: st);
          })
          .whenComplete(() {
            _inflight.remove(run);
            _running.remove(id);
            _notify();
            _pump();
          });
      _inflight.add(run);
    }
  }

  Future<void> _execute(String id, CancellationToken token) async {
    final queued = await repository.get(id);
    if (queued == null || queued.state != JobState.queued) return;
    final handler = _handlers[queued.kind];
    if (handler == null) {
      await _finish(queued, JobState.failed, message: 'This version of the app cannot run "${queued.kind}" jobs.');
      return;
    }
    final started = _clock();
    final firstStart = queued.startedAt ?? started;
    final job = queued.copyWith(
      state: JobState.running,
      attempts: queued.attempts + 1,
      startedAt: () => firstStart,
      updatedAt: started,
      errorMessage: () => null,
    );
    await repository.upsert(job);
    _append(id, JobLogLevel.info, 'Started (attempt ${job.attempts} of ${job.maxAttempts}).');

    var timedOut = false;
    final timeout = job.timeout;
    final timer = timeout == null
        ? null
        : Timer(timeout, () {
            timedOut = true;
            token.cancel();
          });
    try {
      final result = await handler.run(JobContext._(job, this, token));
      await _finish(job, JobState.completed, result: result);
    } on Object catch (e, st) {
      final message = e is AppException ? e.message : redact('$e');
      if (_disposed) {
        await _finish(job, JobState.interrupted, message: 'The app closed while this job was running.');
      } else if (timedOut) {
        await _finish(job, JobState.failed, message: 'Stopped after ${_describe(timeout!)}: the time limit passed.');
      } else if (token.isCancelled) {
        await _finish(job, JobState.cancelled, message: 'Cancelled.');
      } else if (e is AppException && e.isRetryable && job.idempotent && job.attempts < job.maxAttempts) {
        final delay = retryDelay(job.attempts);
        _append(id, JobLogLevel.warning, '$message Trying again in ${_describe(delay)}.');
        await repository.upsert(job.copyWith(state: JobState.queued, updatedAt: _clock(), errorMessage: () => message));
        _retryTimers[id] = Timer(delay, () {
          _retryTimers.remove(id);
          if (_disposed) return;
          _queue.add(id);
          _pump();
        });
      } else {
        if (e is! AppException) _log.failure('Job failed', error: e, stackTrace: st, context: {'kind': job.kind});
        await _finish(job, JobState.failed, message: message);
      }
    } finally {
      timer?.cancel();
      await _flush(id);
    }
  }

  Future<void> _finish(JobRecord job, JobState state, {Map<String, Object?>? result, String? message}) async {
    final now = _clock();
    if (message != null) {
      _append(job.id, state == JobState.completed ? JobLogLevel.info : JobLogLevel.error, message);
    } else if (state == JobState.completed) {
      _append(job.id, JobLogLevel.info, 'Completed.');
    }
    await _flush(job.id);
    final latest = await repository.get(job.id) ?? job;
    final done = latest.copyWith(
      state: state,
      result: () => result,
      progress: () => state == JobState.completed ? 1 : latest.progress,
      errorMessage: () => state == JobState.completed ? null : message,
      updatedAt: now,
      finishedAt: () => now,
    );
    await repository.upsert(done);
    _logCounts.remove(job.id);
    await activity?.record(
      ActivityCategory.job,
      'job_${state.name}',
      outcome: switch (state) {
        JobState.completed => ActivityOutcome.success,
        JobState.cancelled => ActivityOutcome.cancelled,
        JobState.failed || JobState.interrupted => ActivityOutcome.failure,
        JobState.queued || JobState.running => ActivityOutcome.info,
      },
      summary: '${job.title}: ${state.label.toLowerCase()}',
      connectionId: job.connectionId,
      jobId: job.id,
      duration: done.duration,
      details: {'kind': job.kind, if (message != null && state != JobState.completed) 'error': message},
    );
  }

  Future<void> _progress(String id, double? fraction, String label) async {
    final job = await repository.get(id);
    if (job == null || job.state != JobState.running) return;
    await repository.upsert(
      job.copyWith(progress: () => fraction?.clamp(0.0, 1.0), progressLabel: label, updatedAt: _clock()),
    );
  }

  void _append(String id, JobLogLevel level, String message) {
    final count = (_logCounts[id] ?? 0) + 1;
    _logCounts[id] = count;
    if (count > maxLogLines + 1) return;
    var text = redact(message);
    if (count == maxLogLines + 1) {
      level = JobLogLevel.warning;
      text = 'The log reached $maxLogLines lines; further lines are not kept.';
    } else if (text.length > maxLineLength) {
      text = '${text.substring(0, maxLineLength)}…';
    }
    (_pendingLog[id] ??= []).add((level: level, message: text, at: _clock()));
    _flushTimer ??= Timer(const Duration(milliseconds: 250), _flushAll);
  }

  Future<void> _flushAll() async {
    _flushTimer = null;
    for (final id in _pendingLog.keys.toList()) {
      await _flush(id);
    }
  }

  Future<void> _flush(String id) async {
    final lines = _pendingLog.remove(id);
    if (lines == null || lines.isEmpty) return;
    try {
      await repository.appendLogs(id, lines);
    } on Object catch (e) {
      // The job may have been removed meanwhile.
      _log.warn('Could not write a job log', error: e);
    }
  }

  void _notify() {
    if (!_changes.isClosed) _changes.add(null);
  }

  void _checkOpen() {
    if (_disposed) throw StateError('The job engine was shut down.');
  }

  static String _describe(Duration d) =>
      d.inMinutes >= 1 && d.inSeconds % 60 == 0 ? '${d.inMinutes} min' : '${d.inSeconds} s';

  /// Stops taking work, cancels running jobs (they are marked interrupted)
  /// and writes pending log lines. Waits up to [grace] for running jobs to
  /// record how they ended; any that do not are marked interrupted at the
  /// next start by [recover].
  Future<void> dispose({Duration grace = const Duration(seconds: 2)}) async {
    if (_disposed) return;
    _disposed = true;
    for (final t in _retryTimers.values) {
      t.cancel();
    }
    _retryTimers.clear();
    _queue.clear();
    for (final token in _running.values) {
      token.cancel();
    }
    if (_inflight.isNotEmpty) {
      await Future.wait(_inflight.toList()).timeout(grace, onTimeout: () => const []);
    }
    _flushTimer?.cancel();
    _flushTimer = null;
    await _flushAll();
    await _changes.close();
  }
}
