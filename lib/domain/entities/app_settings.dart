import 'package:collection/collection.dart';

import 'terminal_profile.dart';

T _enum<T extends Enum>(List<T> values, Object? v, T fallback) =>
    values.firstWhereOrNull((e) => e.name == v) ?? fallback;

enum ThemePreference { system, dark, light }

enum StartupBehavior {
  dashboard('Show dashboard'),
  restoreWorkspace('Restore previous workspace');

  const StartupBehavior(this.label);
  final String label;
}

enum SidebarDensity { comfortable, compact }

enum BellMode {
  none('Off'),
  visual('Visual flash'),
  sound('System sound');

  const BellMode(this.label);
  final String label;
}

enum HostKeyPolicy {
  ask('Ask before trusting new hosts'),
  strict('Reject unknown hosts');

  const HostKeyPolicy(this.label);
  final String label;
}

enum AccentColor {
  blue('Blue', 0xFF3B82F6),
  violet('Violet', 0xFF8B5CF6),
  emerald('Emerald', 0xFF10B981),
  amber('Amber', 0xFFF59E0B),
  rose('Rose', 0xFFF43F5E),
  neutral('Neutral', 0xFFA1A1AA);

  const AccentColor(this.label, this.argb);
  final String label;
  final int argb;
}

/// All persisted user preferences. Stored as one JSON document so adding a
/// field never needs a schema migration; unknown or missing keys fall back
/// to defaults.
class AppSettings {
  const AppSettings({
    this.themePreference = ThemePreference.dark,
    this.accent = AccentColor.blue,
    this.sidebarDensity = SidebarDensity.comfortable,
    this.startupBehavior = StartupBehavior.dashboard,
    this.autoReconnect = true,
    this.autoReconnectAttempts = 3,
    this.terminal = const TerminalProfile(id: TerminalProfile.defaultId, name: 'Default'),
    this.bellMode = BellMode.visual,
    this.copyOnSelect = false,
    this.rightClickPaste = true,
    this.confirmMultilinePaste = true,
    this.defaultPort = 22,
    this.defaultUsername = '',
    this.connectTimeoutSeconds = 15,
    this.keepAliveSeconds = 30,
    this.compression = false,
    this.hostKeyPolicy = HostKeyPolicy.ask,
    this.appLockEnabled = false,
    this.autoLockMinutes = 15,
    this.encryptBackupsByDefault = true,
    this.commandPaletteShortcut = 'K',
  });

  final ThemePreference themePreference;
  final AccentColor accent;
  final SidebarDensity sidebarDensity;
  final StartupBehavior startupBehavior;
  final bool autoReconnect;
  final int autoReconnectAttempts;

  /// The default terminal profile.
  final TerminalProfile terminal;
  final BellMode bellMode;
  final bool copyOnSelect;
  final bool rightClickPaste;
  final bool confirmMultilinePaste;
  final int defaultPort;
  final String defaultUsername;
  final int connectTimeoutSeconds;
  final int keepAliveSeconds;
  final bool compression;
  final HostKeyPolicy hostKeyPolicy;
  final bool appLockEnabled;
  final int autoLockMinutes;
  final bool encryptBackupsByDefault;

  /// Letter used with Ctrl/Cmd to open the command palette.
  final String commandPaletteShortcut;

  AppSettings copyWith({
    ThemePreference? themePreference,
    AccentColor? accent,
    SidebarDensity? sidebarDensity,
    StartupBehavior? startupBehavior,
    bool? autoReconnect,
    int? autoReconnectAttempts,
    TerminalProfile? terminal,
    BellMode? bellMode,
    bool? copyOnSelect,
    bool? rightClickPaste,
    bool? confirmMultilinePaste,
    int? defaultPort,
    String? defaultUsername,
    int? connectTimeoutSeconds,
    int? keepAliveSeconds,
    bool? compression,
    HostKeyPolicy? hostKeyPolicy,
    bool? appLockEnabled,
    int? autoLockMinutes,
    bool? encryptBackupsByDefault,
    String? commandPaletteShortcut,
  }) => AppSettings(
    themePreference: themePreference ?? this.themePreference,
    accent: accent ?? this.accent,
    sidebarDensity: sidebarDensity ?? this.sidebarDensity,
    startupBehavior: startupBehavior ?? this.startupBehavior,
    autoReconnect: autoReconnect ?? this.autoReconnect,
    autoReconnectAttempts: autoReconnectAttempts ?? this.autoReconnectAttempts,
    terminal: terminal ?? this.terminal,
    bellMode: bellMode ?? this.bellMode,
    copyOnSelect: copyOnSelect ?? this.copyOnSelect,
    rightClickPaste: rightClickPaste ?? this.rightClickPaste,
    confirmMultilinePaste: confirmMultilinePaste ?? this.confirmMultilinePaste,
    defaultPort: defaultPort ?? this.defaultPort,
    defaultUsername: defaultUsername ?? this.defaultUsername,
    connectTimeoutSeconds: connectTimeoutSeconds ?? this.connectTimeoutSeconds,
    keepAliveSeconds: keepAliveSeconds ?? this.keepAliveSeconds,
    compression: compression ?? this.compression,
    hostKeyPolicy: hostKeyPolicy ?? this.hostKeyPolicy,
    appLockEnabled: appLockEnabled ?? this.appLockEnabled,
    autoLockMinutes: autoLockMinutes ?? this.autoLockMinutes,
    encryptBackupsByDefault: encryptBackupsByDefault ?? this.encryptBackupsByDefault,
    commandPaletteShortcut: commandPaletteShortcut ?? this.commandPaletteShortcut,
  );

  Map<String, Object?> toJson() => {
    'themePreference': themePreference.name,
    'accent': accent.name,
    'sidebarDensity': sidebarDensity.name,
    'startupBehavior': startupBehavior.name,
    'autoReconnect': autoReconnect,
    'autoReconnectAttempts': autoReconnectAttempts,
    'terminal': terminal.toJson(),
    'bellMode': bellMode.name,
    'copyOnSelect': copyOnSelect,
    'rightClickPaste': rightClickPaste,
    'confirmMultilinePaste': confirmMultilinePaste,
    'defaultPort': defaultPort,
    'defaultUsername': defaultUsername,
    'connectTimeoutSeconds': connectTimeoutSeconds,
    'keepAliveSeconds': keepAliveSeconds,
    'compression': compression,
    'hostKeyPolicy': hostKeyPolicy.name,
    'appLockEnabled': appLockEnabled,
    'autoLockMinutes': autoLockMinutes,
    'encryptBackupsByDefault': encryptBackupsByDefault,
    'commandPaletteShortcut': commandPaletteShortcut,
  };

  static AppSettings fromJson(Map<String, Object?> j) {
    const d = AppSettings();
    int i(String k, int f) => (j[k] as num?)?.toInt() ?? f;
    bool b(String k, bool f) => (j[k] as bool?) ?? f;
    final terminalJson = j['terminal'];
    return AppSettings(
      themePreference: _enum(ThemePreference.values, j['themePreference'], d.themePreference),
      accent: _enum(AccentColor.values, j['accent'], d.accent),
      sidebarDensity: _enum(SidebarDensity.values, j['sidebarDensity'], d.sidebarDensity),
      startupBehavior: _enum(StartupBehavior.values, j['startupBehavior'], d.startupBehavior),
      autoReconnect: b('autoReconnect', d.autoReconnect),
      autoReconnectAttempts: i('autoReconnectAttempts', d.autoReconnectAttempts).clamp(0, 20),
      terminal: terminalJson is Map<String, Object?>
          ? TerminalProfile.fromJson({...terminalJson, 'id': TerminalProfile.defaultId})
          : d.terminal,
      bellMode: _enum(BellMode.values, j['bellMode'], d.bellMode),
      copyOnSelect: b('copyOnSelect', d.copyOnSelect),
      rightClickPaste: b('rightClickPaste', d.rightClickPaste),
      confirmMultilinePaste: b('confirmMultilinePaste', d.confirmMultilinePaste),
      defaultPort: i('defaultPort', d.defaultPort).clamp(1, 65535),
      defaultUsername: (j['defaultUsername'] as String?) ?? d.defaultUsername,
      connectTimeoutSeconds: i('connectTimeoutSeconds', d.connectTimeoutSeconds).clamp(1, 600),
      keepAliveSeconds: i('keepAliveSeconds', d.keepAliveSeconds).clamp(0, 3600),
      compression: b('compression', d.compression),
      hostKeyPolicy: _enum(HostKeyPolicy.values, j['hostKeyPolicy'], d.hostKeyPolicy),
      appLockEnabled: b('appLockEnabled', d.appLockEnabled),
      autoLockMinutes: i('autoLockMinutes', d.autoLockMinutes).clamp(1, 1440),
      encryptBackupsByDefault: b('encryptBackupsByDefault', d.encryptBackupsByDefault),
      commandPaletteShortcut: _letter(j['commandPaletteShortcut'] as String?) ?? d.commandPaletteShortcut,
    );
  }

  static String? _letter(String? v) {
    if (v == null || v.length != 1) return null;
    final upper = v.toUpperCase();
    return RegExp(r'^[A-Z]$').hasMatch(upper) ? upper : null;
  }
}
