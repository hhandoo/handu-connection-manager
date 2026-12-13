import 'package:logging/logging.dart';

import '../../core/logging/app_logger.dart';
import '../../core/security/redaction.dart';
import '../../domain/entities/activity_event.dart';
import '../../domain/interfaces/repositories.dart';

final _log = Logger('activity');

/// Writes operations to the local activity history.
///
/// Recording never fails the operation being recorded: a problem is logged
/// and the event dropped. Text is redacted (known secret formats, plus the
/// literal [record] `secrets` the caller passes) and shortened before it is
/// stored. While the user has turned history off nothing is written.
class ActivityRecorder {
  ActivityRecorder(this._repository, {bool Function()? enabled, DateTime Function()? clock})
    : _enabled = enabled ?? _always,
      _clock = clock ?? DateTime.now;

  static bool _always() => true;

  static const maxSummaryLength = 500;
  static const maxDetailLength = 2000;

  final ActivityRepository _repository;
  final bool Function() _enabled;
  final DateTime Function() _clock;

  bool get enabled => _enabled();

  Future<void> record(
    ActivityCategory category,
    String action, {
    required ActivityOutcome outcome,
    required String summary,
    String? connectionId,
    String target = '',
    Map<String, Object?> details = const {},
    Duration? duration,
    String? jobId,
    Iterable<String?> secrets = const [],
  }) async {
    if (!_enabled()) return;
    String clean(Object? value, int max) {
      final text = redactKnown('$value', secrets);
      return text.length > max ? '${text.substring(0, max)}…' : text;
    }

    final at = _clock();
    final cleanSummary = clean(summary, maxSummaryLength);
    final cleanTarget = clean(target, maxSummaryLength);
    final cleanDetails = {
      for (final e in details.entries)
        if (e.value != null) e.key: clean(e.value, maxDetailLength),
    };
    ActivityEvent event(String? server) => ActivityEvent(
      at: at,
      category: category,
      action: action,
      outcome: outcome,
      summary: cleanSummary,
      connectionId: server,
      target: cleanTarget,
      details: cleanDetails,
      duration: duration,
      jobId: jobId,
    );

    try {
      await _repository.add(event(connectionId));
    } on Object catch (e) {
      // The server may have been deleted meanwhile; keep the event without
      // the link rather than lose it.
      if (connectionId != null) {
        try {
          await _repository.add(event(null));
          return;
        } on Object {
          // Reported below.
        }
      }
      _log.warn('Could not record an activity event', error: e, context: {'action': action});
    }
  }
}
