import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_connection_manager/core/errors/app_exception.dart';
import 'package:handu_connection_manager/domain/protocols/reconnect_policy.dart';

void main() {
  const exact = ReconnectPolicy(maxAttempts: 10, jitter: 0);

  test('doubles from the first delay up to the cap', () {
    expect([for (var i = 1; i <= 8; i++) exact.delayBefore(i)!.inSeconds], [2, 4, 8, 16, 32, 60, 60, 60]);
  });

  test('stops after the last attempt', () {
    expect(exact.delayBefore(0), isNull);
    expect(exact.delayBefore(10), isNotNull);
    expect(exact.delayBefore(11), isNull);
    expect(const ReconnectPolicy(maxAttempts: 0).delayBefore(1), isNull);
  });

  test('retries network failures, timeouts and drops only', () {
    for (final kind in [FailureKind.network, FailureKind.timeout, FailureKind.disconnected]) {
      expect(exact.delayBefore(1, failure: AppException(kind, 'x')), isNotNull, reason: kind.name);
    }
    for (final kind in [
      FailureKind.authentication,
      FailureKind.hostKeyRejected,
      FailureKind.hostKeyChanged,
      FailureKind.cancelled,
      FailureKind.validation,
    ]) {
      expect(exact.delayBefore(1, failure: AppException(kind, 'x')), isNull, reason: kind.name);
    }
  });

  test('jitter stays within its fraction and varies', () {
    const policy = ReconnectPolicy(maxAttempts: 5, initialDelay: Duration(seconds: 10));
    final random = Random(42);
    final delays = [for (var i = 0; i < 200; i++) policy.delayBefore(1, random: random)!.inMilliseconds];
    expect(delays.every((d) => d >= 8000 && d <= 12000), isTrue);
    expect(delays.toSet().length, greaterThan(50));
  });

  test('large attempt numbers do not overflow', () {
    const many = ReconnectPolicy(maxAttempts: 100, jitter: 0);
    expect(many.delayBefore(64), const Duration(minutes: 1));
    expect(many.delayBefore(100), const Duration(minutes: 1));
  });
}
