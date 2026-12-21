import 'package:flutter/services.dart';
import 'package:logging/logging.dart';

import '../logging/app_logger.dart';
import 'platform_info.dart';

final _log = Logger('macos');

/// Calls into `MainFlutterWindow.swift`. Every method does nothing
/// elsewhere.
class MacosBridge {
  const MacosBridge._();

  static const channel = MethodChannel('handu_link/macos');

  /// A hash of the Touch ID enrolment state, which changes when a fingerprint
  /// is added or removed; null without Touch ID or when the call failed.
  static Future<String?> biometricDomainState() async {
    if (!PlatformInfo.isMacOS) return null;
    try {
      return await channel.invokeMethod<String>('biometricDomainState');
    } on Object catch (e) {
      _log.warn('macOS call failed', error: e, context: {'method': 'biometricDomainState'});
      return null;
    }
  }
}
