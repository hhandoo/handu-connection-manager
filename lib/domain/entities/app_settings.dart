import 'package:collection/collection.dart';

import 'sftp_profile.dart';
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
    this.systemTitleBar = false,
    this.collapsedNavSections = const {},
    this.startupBehavior = StartupBehavior.dashboard,
    this.autoReconnect = true,
    this.autoReconnectAttempts = 3,
    this.terminal = const TerminalProfile(id: TerminalProfile.defaultId, name: 'Default'),
    this.bellMode = BellMode.visual,
    this.copyOnSelect = false,
    this.rightClickPaste = false,
    this.confirmMultilinePaste = true,
    this.ctrlVPastes = true,
    this.trimPasteTrailingNewline = true,
    this.programsCanSetClipboard = false,
    this.sftpConflictPolicy = TransferConflictPolicy.ask,
    this.sftpPreserveTimestamps = true,
    this.sftpShowHiddenFiles = false,
    this.transferConcurrency = 2,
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
    this.recordActivity = true,
    this.keepLogFile = true,
    this.activityRetentionDays = 90,
    this.jobRetentionDays = 30,
    this.metricRetentionDays = 7,
    this.monitoredServers = const [],
    this.monitorIntervalSeconds = 5,
    this.checkForUpdates = true,
    this.lastUpdateCheckMs = 0,
    this.skippedUpdateVersion = '',
  });

  /// The most servers the monitor watches at once: each costs a poll every
  /// [monitorIntervalSeconds] while the monitor is open.
  static const maxMonitoredServers = 8;

  /// Refresh intervals the monitor offers, in seconds.
  static const monitorIntervals = [2, 5, 10, 30, 60];

  final ThemePreference themePreference;
  final AccentColor accent;
  final SidebarDensity sidebarDensity;

  /// Desktop: the operating system's own title bar and window buttons
  /// instead of the app's.
  final bool systemTitleBar;

  /// Names of the sidebar sections the user folded away. Names this version
  /// does not know are ignored.
  final Set<String> collapsedNavSections;
  final StartupBehavior startupBehavior;
  final bool autoReconnect;
  final int autoReconnectAttempts;

  /// The default terminal profile.
  final TerminalProfile terminal;
  final BellMode bellMode;
  final bool copyOnSelect;

  /// Right-click pastes (or copies a selection) at once, as in PuTTY,
  /// instead of opening the terminal's context menu.
  final bool rightClickPaste;
  final bool confirmMultilinePaste;

  /// Plain Ctrl+V pastes on Windows and Linux, as in a text editor. When off
  /// it reaches the shell (quoted insert) and Ctrl+Shift+V pastes.
  final bool ctrlVPastes;

  /// A paste that ends in a line break would run the line at once; drop the
  /// break so the command waits for Enter.
  final bool trimPasteTrailingNewline;

  /// Programs in a terminal may set the local clipboard (OSC 52). Off by
  /// default: any output can ask, a file shown with cat included, and a
  /// replaced clipboard can run a command when pasted into a local shell.
  final bool programsCanSetClipboard;

  /// What to do when a transfer would replace a file, for new SFTP
  /// connections and for browsing over an SSH connection.
  final TransferConflictPolicy sftpConflictPolicy;

  /// Give copied files the modification time of their source, by default.
  final bool sftpPreserveTimestamps;

  /// Show dot files in the file browser by default.
  final bool sftpShowHiddenFiles;

  /// How many transfers run at once; the rest wait in the queue.
  final int transferConcurrency;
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

  /// Whether operations are written to the local activity history.
  final bool recordActivity;

  /// Whether the redacted application log is also written to rotating files
  /// in the data folder, so problems from earlier sessions can be looked at.
  final bool keepLogFile;

  /// How long local history is kept before it is pruned.
  final int activityRetentionDays;
  final int jobRetentionDays;
  final int metricRetentionDays;

  /// Saved connections the server monitor watches, in the order shown; at
  /// most [maxMonitoredServers].
  final List<String> monitoredServers;

  /// How often the server monitor reads each server it shows.
  final int monitorIntervalSeconds;

  /// Ask GitHub for the latest release about once a day, and say when there
  /// is a newer version. Nothing is downloaded without the user.
  final bool checkForUpdates;

  /// When the latest release was last asked for, in milliseconds since the
  /// epoch; 0 for never.
  final int lastUpdateCheckMs;

  /// A version the user chose to skip: it is not announced again.
  final String skippedUpdateVersion;

  AppSettings copyWith({
    ThemePreference? themePreference,
    AccentColor? accent,
    SidebarDensity? sidebarDensity,
    bool? systemTitleBar,
    Set<String>? collapsedNavSections,
    StartupBehavior? startupBehavior,
    bool? autoReconnect,
    int? autoReconnectAttempts,
    TerminalProfile? terminal,
    BellMode? bellMode,
    bool? copyOnSelect,
    bool? rightClickPaste,
    bool? confirmMultilinePaste,
    bool? ctrlVPastes,
    bool? trimPasteTrailingNewline,
    bool? programsCanSetClipboard,
    TransferConflictPolicy? sftpConflictPolicy,
    bool? sftpPreserveTimestamps,
    bool? sftpShowHiddenFiles,
    int? transferConcurrency,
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
    bool? recordActivity,
    bool? keepLogFile,
    int? activityRetentionDays,
    int? jobRetentionDays,
    int? metricRetentionDays,
    List<String>? monitoredServers,
    int? monitorIntervalSeconds,
    bool? checkForUpdates,
    int? lastUpdateCheckMs,
    String? skippedUpdateVersion,
  }) => AppSettings(
    themePreference: themePreference ?? this.themePreference,
    accent: accent ?? this.accent,
    sidebarDensity: sidebarDensity ?? this.sidebarDensity,
    systemTitleBar: systemTitleBar ?? this.systemTitleBar,
    collapsedNavSections: collapsedNavSections ?? this.collapsedNavSections,
    startupBehavior: startupBehavior ?? this.startupBehavior,
    autoReconnect: autoReconnect ?? this.autoReconnect,
    autoReconnectAttempts: autoReconnectAttempts ?? this.autoReconnectAttempts,
    terminal: terminal ?? this.terminal,
    bellMode: bellMode ?? this.bellMode,
    copyOnSelect: copyOnSelect ?? this.copyOnSelect,
    rightClickPaste: rightClickPaste ?? this.rightClickPaste,
    confirmMultilinePaste: confirmMultilinePaste ?? this.confirmMultilinePaste,
    ctrlVPastes: ctrlVPastes ?? this.ctrlVPastes,
    trimPasteTrailingNewline: trimPasteTrailingNewline ?? this.trimPasteTrailingNewline,
    programsCanSetClipboard: programsCanSetClipboard ?? this.programsCanSetClipboard,
    sftpConflictPolicy: sftpConflictPolicy ?? this.sftpConflictPolicy,
    sftpPreserveTimestamps: sftpPreserveTimestamps ?? this.sftpPreserveTimestamps,
    sftpShowHiddenFiles: sftpShowHiddenFiles ?? this.sftpShowHiddenFiles,
    transferConcurrency: transferConcurrency ?? this.transferConcurrency,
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
    recordActivity: recordActivity ?? this.recordActivity,
    keepLogFile: keepLogFile ?? this.keepLogFile,
    activityRetentionDays: activityRetentionDays ?? this.activityRetentionDays,
    jobRetentionDays: jobRetentionDays ?? this.jobRetentionDays,
    metricRetentionDays: metricRetentionDays ?? this.metricRetentionDays,
    monitoredServers: monitoredServers ?? this.monitoredServers,
    monitorIntervalSeconds: monitorIntervalSeconds ?? this.monitorIntervalSeconds,
    checkForUpdates: checkForUpdates ?? this.checkForUpdates,
    lastUpdateCheckMs: lastUpdateCheckMs ?? this.lastUpdateCheckMs,
    skippedUpdateVersion: skippedUpdateVersion ?? this.skippedUpdateVersion,
  );

  Map<String, Object?> toJson() => {
    'themePreference': themePreference.name,
    'accent': accent.name,
    'sidebarDensity': sidebarDensity.name,
    'systemTitleBar': systemTitleBar,
    'collapsedNavSections': collapsedNavSections.toList()..sort(),
    'startupBehavior': startupBehavior.name,
    'autoReconnect': autoReconnect,
    'autoReconnectAttempts': autoReconnectAttempts,
    'terminal': terminal.toJson(),
    'bellMode': bellMode.name,
    'copyOnSelect': copyOnSelect,
    // A new key: up to 0.2 right-click pasted by default and the old key
    // was always written, so it cannot tell a choice from the default.
    'rightClickPasteDirect': rightClickPaste,
    'confirmMultilinePaste': confirmMultilinePaste,
    'ctrlVPastes': ctrlVPastes,
    'trimPasteTrailingNewline': trimPasteTrailingNewline,
    'programsCanSetClipboard': programsCanSetClipboard,
    'sftpConflictPolicy': sftpConflictPolicy.name,
    'sftpPreserveTimestamps': sftpPreserveTimestamps,
    'sftpShowHiddenFiles': sftpShowHiddenFiles,
    'transferConcurrency': transferConcurrency,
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
    'recordActivity': recordActivity,
    'keepLogFile': keepLogFile,
    'activityRetentionDays': activityRetentionDays,
    'jobRetentionDays': jobRetentionDays,
    'metricRetentionDays': metricRetentionDays,
    'monitoredServers': monitoredServers,
    'monitorIntervalSeconds': monitorIntervalSeconds,
    'checkForUpdates': checkForUpdates,
    'lastUpdateCheckMs': lastUpdateCheckMs,
    'skippedUpdateVersion': skippedUpdateVersion,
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
      systemTitleBar: b('systemTitleBar', d.systemTitleBar),
      collapsedNavSections: switch (j['collapsedNavSections']) {
        final List<Object?> names => names.whereType<String>().toSet(),
        _ => d.collapsedNavSections,
      },
      startupBehavior: _enum(StartupBehavior.values, j['startupBehavior'], d.startupBehavior),
      autoReconnect: b('autoReconnect', d.autoReconnect),
      autoReconnectAttempts: i('autoReconnectAttempts', d.autoReconnectAttempts).clamp(0, 20),
      terminal: terminalJson is Map<String, Object?>
          ? TerminalProfile.fromJson({...terminalJson, 'id': TerminalProfile.defaultId})
          : d.terminal,
      bellMode: _enum(BellMode.values, j['bellMode'], d.bellMode),
      copyOnSelect: b('copyOnSelect', d.copyOnSelect),
      rightClickPaste: b('rightClickPasteDirect', d.rightClickPaste),
      confirmMultilinePaste: b('confirmMultilinePaste', d.confirmMultilinePaste),
      ctrlVPastes: b('ctrlVPastes', d.ctrlVPastes),
      trimPasteTrailingNewline: b('trimPasteTrailingNewline', d.trimPasteTrailingNewline),
      programsCanSetClipboard: b('programsCanSetClipboard', d.programsCanSetClipboard),
      sftpConflictPolicy: _enum(TransferConflictPolicy.values, j['sftpConflictPolicy'], d.sftpConflictPolicy),
      sftpPreserveTimestamps: b('sftpPreserveTimestamps', d.sftpPreserveTimestamps),
      sftpShowHiddenFiles: b('sftpShowHiddenFiles', d.sftpShowHiddenFiles),
      transferConcurrency: i('transferConcurrency', d.transferConcurrency).clamp(1, 8),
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
      recordActivity: b('recordActivity', d.recordActivity),
      keepLogFile: b('keepLogFile', d.keepLogFile),
      activityRetentionDays: i('activityRetentionDays', d.activityRetentionDays).clamp(1, 3650),
      jobRetentionDays: i('jobRetentionDays', d.jobRetentionDays).clamp(1, 3650),
      metricRetentionDays: i('metricRetentionDays', d.metricRetentionDays).clamp(1, 365),
      monitoredServers: switch (j['monitoredServers']) {
        final List<Object?> ids => ids.whereType<String>().toSet().take(maxMonitoredServers).toList(),
        _ => d.monitoredServers,
      },
      monitorIntervalSeconds: i('monitorIntervalSeconds', d.monitorIntervalSeconds).clamp(2, 300),
      checkForUpdates: b('checkForUpdates', d.checkForUpdates),
      lastUpdateCheckMs: i('lastUpdateCheckMs', d.lastUpdateCheckMs),
      skippedUpdateVersion: (j['skippedUpdateVersion'] as String?) ?? d.skippedUpdateVersion,
    );
  }

  static String? _letter(String? v) {
    if (v == null || v.length != 1) return null;
    final upper = v.toUpperCase();
    return RegExp(r'^[A-Z]$').hasMatch(upper) ? upper : null;
  }
}
