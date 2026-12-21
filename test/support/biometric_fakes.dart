import 'dart:async';

import 'package:handu_link/features/settings/biometric_unlock.dart';

/// A system biometric prompt run by the test: what it answers, whether it
/// waits, and what it was asked.
class FakeBiometricAuthenticator implements BiometricAuthenticator {
  BiometricAvailability available = BiometricAvailability.available;

  /// Answers in order; [answer] once they run out.
  final answers = <BiometricOutcome>[];
  BiometricOutcome answer = BiometricOutcome.success;

  /// While set, a prompt waits for it.
  Completer<BiometricOutcome>? hold;

  /// What [enrollmentState] reports; a reset keeps it.
  String? enrollment = 'enrolled-1';
  int enrollmentResets = 0;

  final prompts = <({String reason, bool allowDeviceCredential})>[];
  int cancels = 0;

  @override
  Future<BiometricAvailability> availability() async => available;

  @override
  Future<BiometricOutcome> authenticate({required String reason, required bool allowDeviceCredential}) async {
    prompts.add((reason: reason, allowDeviceCredential: allowDeviceCredential));
    final waiting = hold;
    if (waiting != null) return waiting.future;
    return answers.isNotEmpty ? answers.removeAt(0) : answer;
  }

  @override
  Future<String?> enrollmentState({bool reset = false}) async {
    if (reset) enrollmentResets++;
    return enrollment;
  }

  @override
  Future<void> cancel() async {
    cancels++;
    final waiting = hold;
    if (waiting != null && !waiting.isCompleted) waiting.complete(BiometricOutcome.cancelled);
  }
}
