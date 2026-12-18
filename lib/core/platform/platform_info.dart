import 'dart:io';

import 'package:path/path.dart' as p;

/// Platform facts used for shortcut labels, default paths and keyring
/// messaging. Kept free of Flutter imports so services can use it.
class PlatformInfo {
  const PlatformInfo._();

  /// Lets tests on a desktop run the Android code paths.
  static bool? debugIsAndroid;

  /// Lets a test pin the keyboard conventions (⌘ or Ctrl) whatever the
  /// machine it runs on.
  static bool? debugIsMacOS;

  static bool get isAndroid => debugIsAndroid ?? Platform.isAndroid;
  static bool get isMacOS => (debugIsMacOS ?? Platform.isMacOS) && !isAndroid;
  static bool get isWindows => Platform.isWindows && !isAndroid;
  static bool get isLinux => Platform.isLinux && !isAndroid;

  /// Android has no home folder; the app sets its own "Phone files" folder
  /// here at startup. See `bootstrap`.
  static String? mobileFilesDirectory;

  /// ssh-agent is a desktop service. Android apps cannot reach another
  /// app's agent.
  static bool get hasSshAgent => !isAndroid;

  /// The primary shortcut modifier label: ⌘ on macOS, Ctrl elsewhere.
  static String get modLabel => isMacOS ? '⌘' : 'Ctrl';

  static String shortcut(String key, {bool shift = false, bool alt = false}) {
    if (isMacOS) {
      return '${shift ? '⇧' : ''}${alt ? '⌥' : ''}⌘$key';
    }
    return ['Ctrl', if (shift) 'Shift', if (alt) 'Alt', key].join('+');
  }

  static String get homeDirectory {
    if (isAndroid) return mobileFilesDirectory ?? Directory.systemTemp.path;
    final env = Platform.environment;
    // Git Bash sets HOME to a path like /c/Users/me that Windows cannot open.
    final home = isWindows ? env['USERPROFILE'] ?? env['HOME'] : env['HOME'];
    return home ?? Directory.current.path;
  }

  static String get defaultSshDirectory => p.join(homeDirectory, '.ssh');

  /// The signed-in user, or an empty string on Android, where apps run as
  /// an internal user whose name means nothing to a server.
  static String get localUserName {
    if (isAndroid) return '';
    final env = Platform.environment;
    return env['USER'] ?? env['USERNAME'] ?? 'user';
  }

  /// A human description of the OS credential store in use.
  static String get credentialStoreName {
    if (isAndroid) return 'Android Keystore-encrypted storage';
    if (isMacOS) return 'macOS Keychain';
    if (isWindows) return 'Windows DPAPI-protected storage';
    if (isLinux) return 'Secret Service (GNOME Keyring / KWallet via libsecret)';
    return 'platform secure storage';
  }

  static String get operatingSystemLabel => '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';
}
