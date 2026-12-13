import 'dart:math';

import '../../core/errors/app_exception.dart';

/// When to try again after a connection failed or dropped.
///
/// The delay doubles from [initialDelay] with each attempt, up to [maxDelay],
/// and moves by up to [jitter] (a fraction) either way at random, so that
/// many sessions that dropped together do not all reconnect at once. Only
/// failures that [AppException.isRetryable] accepts are retried (network,
/// timeout, dropped connection): never a rejected login, a rejected host key
/// or a cancel.
class ReconnectPolicy {
  const ReconnectPolicy({
    this.maxAttempts = 3,
    this.initialDelay = const Duration(seconds: 2),
    this.maxDelay = const Duration(minutes: 1),
    this.jitter = 0.2,
  }) : assert(jitter >= 0 && jitter < 1);

  final int maxAttempts;
  final Duration initialDelay;
  final Duration maxDelay;
  final double jitter;

  static final _random = Random();

  /// The wait before retry number [attempt] (1 for the first), or null when
  /// there is to be no such attempt: the attempts are used up, or [failure]
  /// is not worth retrying.
  Duration? delayBefore(int attempt, {AppException? failure, Random? random}) {
    if (attempt < 1 || attempt > maxAttempts) return null;
    if (failure != null && !failure.isRetryable) return null;
    // 2^(attempt - 1) without overflow for large attempt counts.
    final factor = attempt > 30 ? double.infinity : (1 << (attempt - 1)).toDouble();
    final base = min(initialDelay.inMilliseconds * factor, maxDelay.inMilliseconds.toDouble());
    final spread = jitter == 0 ? 0.0 : ((random ?? _random).nextDouble() * 2 - 1) * jitter;
    return Duration(milliseconds: max(0, (base * (1 + spread)).round()));
  }
}
