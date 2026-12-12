import 'package:collection/collection.dart';

enum SessionOutcome {
  connected,
  failed,
  closed;

  static SessionOutcome parse(String? v) =>
      SessionOutcome.values.firstWhereOrNull((e) => e.name == v) ?? SessionOutcome.closed;
}

/// One connection attempt or session, for history and health information.
class SessionHistoryEntry {
  const SessionHistoryEntry({
    required this.id,
    this.connectionId,
    required this.host,
    required this.port,
    required this.username,
    required this.startedAt,
    this.endedAt,
    required this.outcome,
    this.errorMessage,
    this.latencyMs,
  });

  final String id;
  final String? connectionId;
  final String host;
  final int port;
  final String username;
  final DateTime startedAt;
  final DateTime? endedAt;
  final SessionOutcome outcome;

  /// Redacted, user-facing failure description.
  final String? errorMessage;

  /// Handshake + authentication time, in milliseconds.
  final int? latencyMs;

  Duration? get duration => endedAt?.difference(startedAt);
}

/// Aggregate health derived from recent history.
class ConnectionHealth {
  const ConnectionHealth({
    required this.attempts,
    required this.failures,
    this.lastSuccess,
    this.lastFailure,
    this.lastError,
    this.averageLatencyMs,
  });

  final int attempts;
  final int failures;
  final DateTime? lastSuccess;
  final DateTime? lastFailure;
  final String? lastError;
  final int? averageLatencyMs;

  double get successRate => attempts == 0 ? 0 : (attempts - failures) / attempts;

  static ConnectionHealth fromHistory(List<SessionHistoryEntry> entries) {
    final attempts = entries.where((e) => e.outcome != SessionOutcome.closed).toList();
    final failures = attempts.where((e) => e.outcome == SessionOutcome.failed).toList();
    final successes = attempts.where((e) => e.outcome == SessionOutcome.connected).toList();
    final latencies = successes.map((e) => e.latencyMs).whereType<int>().toList();
    return ConnectionHealth(
      attempts: attempts.length,
      failures: failures.length,
      lastSuccess: successes.map((e) => e.startedAt).maxOrNull,
      lastFailure: failures.map((e) => e.startedAt).maxOrNull,
      lastError: failures.sortedBy((e) => e.startedAt).lastOrNull?.errorMessage,
      averageLatencyMs: latencies.isEmpty ? null : (latencies.sum / latencies.length).round(),
    );
  }
}
