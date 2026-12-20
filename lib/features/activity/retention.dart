import 'dart:async';

import 'package:logging/logging.dart';

import '../../core/logging/app_logger.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/interfaces/repositories.dart';

final _log = Logger('retention');

/// What one pruning pass removed.
class RetentionResult {
  const RetentionResult({required this.activity, required this.history, required this.jobs, required this.metrics});
  final int activity;
  final int history;
  final int jobs;
  final int metrics;
}

/// Keeps local history bounded: activity events, connection (session)
/// history, finished jobs with their logs, and monitoring samples older than
/// the periods in the settings are deleted. Connection history is kept as
/// long as activity. Runs some seconds after start-up and then once a day; it
/// only touches the local database.
class RetentionService {
  RetentionService({
    required this.activity,
    required this.history,
    required this.jobs,
    required this.metrics,
    required this.settings,
    DateTime Function()? clock,
  }) : _clock = clock ?? DateTime.now;

  final ActivityRepository activity;
  final SessionHistoryRepository history;
  final JobRepository jobs;
  final MetricRepository metrics;
  final AppSettings Function() settings;
  final DateTime Function() _clock;
  Timer? _timer;
  int _generation = 0;

  Future<RetentionResult> prune() async {
    final s = settings();
    final now = _clock();
    final activityCutoff = now.subtract(Duration(days: s.activityRetentionDays));
    final result = RetentionResult(
      activity: await activity.deleteBefore(activityCutoff),
      history: await history.deleteBefore(activityCutoff),
      jobs: await jobs.deleteFinishedBefore(now.subtract(Duration(days: s.jobRetentionDays))),
      metrics: await metrics.deleteBefore(now.subtract(Duration(days: s.metricRetentionDays))),
    );
    if (result.activity + result.history + result.jobs + result.metrics > 0) {
      _log.event('Pruned local history', {
        'activity': result.activity,
        'history': result.history,
        'jobs': result.jobs,
        'metrics': result.metrics,
      });
    }
    return result;
  }

  /// Prunes after [delay] and then every [every].
  void start({Duration delay = const Duration(seconds: 30), Duration every = const Duration(hours: 24)}) {
    stop();
    final generation = _generation;
    _timer = Timer(delay, () async {
      await _safePrune();
      // stop() or start() may have been called while pruning.
      if (generation != _generation) return;
      _timer = Timer.periodic(every, (_) => _safePrune());
    });
  }

  bool get isStarted => _timer != null;

  void stop() {
    _generation++;
    _timer?.cancel();
    _timer = null;
  }

  Future<void> _safePrune() async {
    try {
      await prune();
    } on Object catch (e) {
      _log.warn('Pruning local history failed', error: e);
    }
  }
}
