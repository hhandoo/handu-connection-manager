import 'package:flutter/widgets.dart';
import 'package:logging/logging.dart';
import 'package:window_manager/window_manager.dart';

import '../logging/app_logger.dart';
import 'platform_info.dart';

final _log = Logger('window');

/// Thin wrapper over window_manager (0.5.x plugin API). Every call is
/// guarded: window management is cosmetic and must never stop the app.
///
/// 0.5.x is used instead of 0.7.x because 0.7's nativeapi dependency
/// compiles C++ in a build hook even for `flutter test`.
class AppWindow {
  const AppWindow._();

  static Future<void> configure({required String title, Size minimumSize = const Size(960, 600)}) async {
    if (PlatformInfo.isAndroid) return; // Android has no window to manage.
    try {
      await windowManager.ensureInitialized();
      final options = WindowOptions(
        size: const Size(1360, 860),
        minimumSize: minimumSize,
        center: true,
        title: title,
        backgroundColor: const Color(0xFF0C0C0E),
      );
      await windowManager.waitUntilReadyToShow(options, () async {
        await windowManager.show();
        await windowManager.focus();
      });
    } on Object catch (e) {
      _log.warn('Window setup failed', error: e);
    }
  }

  static Future<void> toggleFullScreen() async {
    if (PlatformInfo.isAndroid) return;
    try {
      await windowManager.setFullScreen(!await windowManager.isFullScreen());
    } on Object catch (e) {
      _log.warn('Full screen not supported', error: e);
    }
  }
}
