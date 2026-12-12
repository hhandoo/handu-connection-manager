import 'dart:io';

import 'package:path/path.dart' as p;

/// Platform facts used for shortcut labels, default paths and keyring
/// messaging. Kept free of Flutter imports so services can use it.
class PlatformInfo {
  const PlatformInfo._();

  static bool get isMacOS => Platform.isMacOS;
  static bool get isWindows => Platform.isWindows;
  static bool get isLinux => Platform.isLinux;

  /// The primary shortcut modifier label: ⌘ on macOS, Ctrl elsewhere.
  static String get modLabel => isMacOS ? '⌘' : 'Ctrl';

  static String shortcut(String key, {bool shift = false, bool alt = false}) {
    if (isMacOS) {
      return '${shift ? '⇧' : ''}${alt ? '⌥' : ''}⌘$key';
    }
    return ['Ctrl', if (shift) 'Shift', if (alt) 'Alt', key].join('+');
  }

  static String get homeDirectory {
    final env = Platform.environment;
    // Git Bash sets HOME to a path like /c/Users/me that Windows cannot open.
    final home = isWindows ? env['USERPROFILE'] ?? env['HOME'] : env['HOME'];
    return home ?? Directory.current.path;
  }

  static String get defaultSshDirectory => p.join(homeDirectory, '.ssh');

  static String get localUserName {
    final env = Platform.environment;
    return env['USER'] ?? env['USERNAME'] ?? 'user';
  }

  /// A human description of the OS credential store in use.
  static String get credentialStoreName {
    if (isMacOS) return 'macOS Keychain';
    if (isWindows) return 'Windows DPAPI-protected storage';
    if (isLinux) return 'Secret Service (GNOME Keyring / KWallet via libsecret)';
    return 'platform secure storage';
  }

  static String get operatingSystemLabel => '${Platform.operatingSystem} ${Platform.operatingSystemVersion}';
}
