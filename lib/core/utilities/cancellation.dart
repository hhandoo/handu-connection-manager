import 'dart:async';

import '../errors/app_exception.dart';

/// Lets a caller stop work it started: a command, a job step, a transfer.
///
/// Work checks [isCancelled] between steps, or listens to [whenCancelled]
/// to abort something in progress (close a channel, kill a process).
class CancellationToken {
  final _completer = Completer<void>();

  bool get isCancelled => _completer.isCompleted;

  /// Completes when [cancel] is called; never completes otherwise.
  Future<void> get whenCancelled => _completer.future;

  void cancel() {
    if (!_completer.isCompleted) _completer.complete();
  }

  /// Throws a [FailureKind.cancelled] exception when cancelled.
  void throwIfCancelled([String message = 'Cancelled.']) {
    if (isCancelled) throw AppException(FailureKind.cancelled, message);
  }
}
