import 'package:flutter/services.dart';
import 'package:logging/logging.dart';

import '../logging/app_logger.dart';
import 'platform_info.dart';

final _log = Logger('android');

/// Calls into `MainActivity.kt`. Every method does nothing on desktop.
class AndroidBridge {
  const AndroidBridge._();

  static const channel = MethodChannel('handu_link/android');

  /// Runs [onDisconnectAll] when the user taps "Disconnect all" in the
  /// notification.
  static void listen({required void Function() onDisconnectAll}) {
    if (!PlatformInfo.isAndroid) return;
    channel.setMethodCallHandler((call) async {
      if (call.method == 'disconnectAll') onDisconnectAll();
    });
  }

  /// Keeps the process alive in the background and shows [text] in a
  /// notification. Call again to change the text. The first time something
  /// is [connected], Android asks whether notifications are allowed.
  static Future<void> startSessions(String text, {required bool connected}) async {
    if (!PlatformInfo.isAndroid) return;
    final ok = await _call<bool>('startSessions', {'text': text, 'connected': connected});
    if (ok == false) _log.warn('Android refused the background service');
  }

  static Future<void> stopSessions() => _call<void>('stopSessions');

  /// Shows the home screen and leaves the app running.
  static Future<void> moveToBackground() => _call<bool>('moveToBackground');

  /// Lets the user choose where to save a copy of [path]. Returns false when
  /// they cancel; throws [PlatformException] when writing fails.
  static Future<bool> saveToPhone(String path) async =>
      await channel.invokeMethod<bool>('saveToPhone', {'path': path}) ?? false;

  /// Hands the APK at [path] to Android's installer, which asks the user to
  /// confirm. Returns `needsPermission` when the user must first allow this
  /// app to install apps (the settings page is then open), else `started`.
  static Future<String> installApk(String path) async =>
      await channel.invokeMethod<String>('installApk', {'path': path}) ?? 'started';

  /// The state of the Keystore canary that Android invalidates when a
  /// fingerprint or face is added or the screen lock is removed: `valid`,
  /// `invalidated`, `missing`, or null when none can be made (nothing
  /// enrolled) or the call failed. [reset] makes a new canary first.
  static Future<String?> biometricCanary({bool reset = false}) => _call<String>('biometricCanary', {'reset': reset});

  static Future<T?> _call<T>(String method, [Map<String, Object?>? arguments]) async {
    if (!PlatformInfo.isAndroid) return null;
    try {
      return await channel.invokeMethod<T>(method, arguments);
    } on Object catch (e) {
      _log.warn('Android call failed', error: e, context: {'method': method});
      return null;
    }
  }
}
