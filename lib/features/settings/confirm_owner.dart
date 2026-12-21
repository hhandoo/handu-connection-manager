import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:shadcn_flutter/shadcn_flutter.dart';

import '../../app/providers.dart';
import '../../core/errors/app_exception.dart';
import '../../core/logging/app_logger.dart';
import '../../shared/dialogs/app_dialogs.dart';
import 'app_lock.dart';

final _log = Logger('confirm_owner');

/// Asks the system for a fingerprint, face or Windows Hello check, showing
/// [reason]. True when it passed; false when it failed, was cancelled or
/// cannot be used now, so the passphrase is asked for instead.
typedef BiometricCheck = Future<bool> Function(String reason);

/// The biometric check [confirmOwner] tries first, when biometric unlock is
/// on. None in this build: the biometric unlock feature provides it, and
/// decides itself whether it may be used yet (never before the passphrase
/// was typed once since the app started).
final biometricCheckProvider = Provider<BiometricCheck?>((ref) => null);

/// Makes sure the person at the keyboard owns the app before something only
/// the owner should do: show a saved password, export secrets, clear all
/// command history.
///
/// With the app lock on, biometrics are tried first when they are turned on
/// and available, then the app passphrase is asked for, with [reason] shown.
/// With the app lock off there is no owner secret to check, so this returns
/// true and the action's own confirmation is all there is.
///
/// Returns false when the check is cancelled or fails; a wrong passphrase
/// is reported.
Future<bool> confirmOwner(BuildContext context, WidgetRef ref, {required String reason}) async {
  final settings = ref.read(settingsProvider);
  if (!settings.appLockEnabled) return true;
  if (settings.appLockBiometric) {
    final biometric = ref.read(biometricCheckProvider);
    if (biometric != null) {
      try {
        if (await biometric(reason)) return true;
      } on Object catch (e) {
        _log.warn('Biometric check failed; asking for the passphrase', error: e);
      }
    }
  }
  if (!context.mounted) return false;
  final passphrase = await promptText(
    context,
    title: 'Enter your app passphrase',
    label: reason,
    obscure: true,
    confirmLabel: 'Continue',
  );
  if (passphrase == null || passphrase.isEmpty || !context.mounted) return false;
  final bool ok;
  try {
    ok = await ref.read(appLockVaultProvider).verify(passphrase);
  } on Object catch (e) {
    if (context.mounted) showError(context, e, title: 'Could not check the passphrase');
    return false;
  }
  if (!ok && context.mounted) showError(context, AppException(FailureKind.validation, 'Incorrect passphrase.'));
  return ok;
}
