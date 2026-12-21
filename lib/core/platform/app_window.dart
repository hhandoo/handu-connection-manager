import 'dart:ui' show AppExitType;

import 'package:flutter/services.dart';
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

  /// True while the app draws the title bar and the window buttons itself
  /// (desktop only). Widgets that draw them listen to it.
  static final customFrame = ValueNotifier<bool>(false);

  /// Whether this platform has a window whose frame the app can replace.
  static bool get hasDesktopWindow => PlatformInfo.isWindows || PlatformInfo.isLinux || PlatformInfo.isMacOS;

  static Future<void> configure({
    required String title,
    Size minimumSize = const Size(960, 600),
    bool customFrame = true,
  }) async {
    if (!hasDesktopWindow) return; // Android has no window to manage.
    try {
      await windowManager.ensureInitialized();
      final options = WindowOptions(
        size: const Size(1360, 860),
        minimumSize: minimumSize,
        center: true,
        title: title,
        backgroundColor: const Color(0xFF0C0C0E),
        // Set before the window is first shown, so the system title bar
        // never flashes up.
        titleBarStyle: customFrame ? TitleBarStyle.hidden : TitleBarStyle.normal,
        windowButtonVisibility: !customFrame,
      );
      await windowManager.waitUntilReadyToShow(options, () async {
        // The Windows and Linux runners show the window when Flutter has drawn
        // its first frame (the splash screen), so an empty window is never
        // seen. macOS shows it at launch.
        if (!PlatformInfo.isMacOS) return;
        await windowManager.show();
        await windowManager.focus();
      });
      AppWindow.customFrame.value = customFrame;
    } on Object catch (e) {
      // The system frame stays: the window can still be moved and closed.
      AppWindow.customFrame.value = false;
      _log.warn('Window setup failed', error: e);
    }
  }

  /// Switches between the app's title bar and the system's.
  static Future<void> setCustomFrame(bool on) async {
    if (!hasDesktopWindow || customFrame.value == on) return;
    try {
      await windowManager.setTitleBarStyle(
        on ? TitleBarStyle.hidden : TitleBarStyle.normal,
        windowButtonVisibility: !on,
      );
      // On Linux the hidden style only hides GTK's header bar: drop the frame
      // GTK drew around it too, as the window started (my_application.cc).
      if (on && PlatformInfo.isLinux) await windowManager.setAsFrameless();
      customFrame.value = on;
    } on Object catch (e) {
      _log.warn('Could not change the title bar', error: e);
    }
  }

  static Future<void> toggleFullScreen() async {
    if (!hasDesktopWindow) return;
    try {
      await windowManager.setFullScreen(!await windowManager.isFullScreen());
    } on Object catch (e) {
      _log.warn('Full screen not supported', error: e);
    }
  }

  static Future<void> minimize() => _guard('minimize', windowManager.minimize);

  /// Takes the window off the screen (the app is quitting).
  static Future<void> hide() async {
    if (!hasDesktopWindow) return;
    await _guard('hide', windowManager.hide);
  }

  /// Maximizes, or restores a maximized or full-screen window.
  static Future<void> toggleMaximize() => _guard('maximize', () async {
    if (await windowManager.isFullScreen()) {
      await windowManager.setFullScreen(false);
    } else if (await windowManager.isMaximized()) {
      await windowManager.unmaximize();
    } else {
      await windowManager.maximize();
    }
  });

  /// Closes the app the way the system close button does: running work is
  /// stopped and connections are closed first (see the app's exit handler).
  static Future<void> close() =>
      _guard('close', () => ServicesBinding.instance.exitApplication(AppExitType.cancelable));

  static Future<void> startDragging() => _guard('drag', windowManager.startDragging);

  static Future<bool> isMaximized() async {
    try {
      return await windowManager.isMaximized() || await windowManager.isFullScreen();
    } on Object {
      return false;
    }
  }

  static Future<void> _guard(String what, Future<void> Function() action) async {
    try {
      await action();
    } on Object catch (e) {
      _log.warn('Window $what failed', error: e);
    }
  }
}
