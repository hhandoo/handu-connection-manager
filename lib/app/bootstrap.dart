import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:logging/logging.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../core/logging/app_logger.dart';
import '../core/logging/log_file.dart';
import '../core/platform/app_window.dart';
import '../core/platform/platform_info.dart';
import '../data/database/database_opener.dart';
import '../data/migrations/data_folder_migration.dart';
import '../data/repositories/drift_repositories.dart';
import '../data/secure/secure_secret_store.dart';
import '../domain/entities/app_settings.dart';
import '../domain/interfaces/secret_store.dart';
import '../features/launch/launch_links.dart';
import '../features/ssh/ui/dialog_ssh_interaction.dart';
import '../features/terminal/workspace_controller.dart';
import 'app.dart';
import 'configuration/app_identity.dart';
import 'providers.dart';
import 'router.dart';
import 'splash.dart';
import 'startup_failure.dart';

final _log = Logger('bootstrap');

/// Opens infrastructure (window, database, credential store, settings)
/// and starts the widget tree with those instances injected.
///
/// [dataDirectory] replaces the per-user data folder; the native integration
/// test uses it to stay away from real data. [arguments] are the program's
/// command-line arguments; `--open` and `handulink://` among them open a
/// saved connection after a confirmation (LaunchLinkListener).
Future<void> bootstrap({Directory? dataDirectory, List<String> arguments = const []}) async {
  WidgetsFlutterBinding.ensureInitialized();
  AppLogging.init(level: kDebugMode ? Level.FINE : Level.INFO, echoToConsole: kDebugMode);

  FlutterError.onError = (details) {
    _log.failure('Unhandled Flutter error', error: details.exception, stackTrace: details.stack);
    if (kDebugMode) FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    _log.failure('Unhandled error', error: error, stackTrace: stack);
    return true;
  };

  // The window is set up (size, place, title bar) before anything is drawn,
  // and its first frame is the splash, logo included.
  await Future.wait([_setupWindow(), Splash.prepare()]);
  final splash = Splash.show();
  try {
    await _start(dataDirectory, splash, arguments);
  } on Object catch (e, st) {
    // Never leave the user with a blank window.
    _log.failure('Startup failed', error: e, stackTrace: st);
    // Point to the log file only once the failure is in it.
    final logFile = AppLogging.file;
    if (logFile != null) await logFile.flush();
    final written = logFile != null && logFile.isActive;
    await splash.finish(StartupFailureApp(error: e, logPath: written ? logFile.path : null));
  }
}

Future<void> _start(Directory? dataDirectory, Splash splash, List<String> arguments) async {
  final dataDir = dataDirectory ?? await getApplicationSupportDirectory();
  if (dataDirectory == null && PlatformInfo.isWindows) {
    try {
      if (await moveEarlierDataFolder(earlier: earlierWindowsDataFolder(dataDir), current: dataDir)) {
        _log.info('Moved the data of an earlier release into ${dataDir.path}');
      }
    } on Object catch (e) {
      // Nothing is deleted on failure; the earlier folder stays where it was.
      _log.warn('Could not move the data of an earlier release', error: e);
    }
  }
  final logFile = LogFile(Directory(p.join(dataDir.path, LogFile.folderName)));
  // Neither needs the database: both get going while it opens.
  final credentialStore = openCredentialStore()..ignore();
  final appVersion = readAppVersion();
  final AppSettings settings;
  final DatabaseOpenResult opened;
  try {
    if (PlatformInfo.isAndroid) {
      final files = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'Phone files'));
      await files.create(recursive: true);
      PlatformInfo.mobileFilesDirectory = files.path;
    }
    opened = await DatabaseOpener.open(dataDir);
    settings = await SettingsController.load(DriftSettingsRepository(opened.database));
  } on Object {
    // The settings could not be read, so whether the user keeps a log file
    // is unknown: keep it (the default) so the failure can be looked at
    // after a restart.
    await AppLogging.attachFile(logFile, includeEarlier: true);
    rethrow;
  }
  if (settings.keepLogFile) await AppLogging.attachFile(logFile, includeEarlier: true);
  // The window opened with the app's title bar; some people prefer the system's.
  if (settings.systemTitleBar) await AppWindow.setCustomFrame(false);

  final (secrets, status) = await credentialStore;
  final (version, build) = await appVersion;
  _log.event('Started', {'version': version, 'os': Platform.operatingSystem});

  await splash.finish(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(opened.database),
        secretStoreProvider.overrideWithValue(secrets),
        secretStoreStatusProvider.overrideWithValue(status),
        logFileProvider.overrideWithValue(logFile),
        initialSettingsProvider.overrideWithValue(settings),
        launchArgumentsProvider.overrideWithValue(List.unmodifiable(arguments)),
        sshInteractionProvider.overrideWithValue(DialogSshInteraction(rootNavigatorKey)),
        startupInfoProvider.overrideWithValue(
          StartupInfo(
            databasePath: opened.file.path,
            recoveredDatabase: opened.recoveredFrom,
            upgradeCopy: opened.upgradeCopy,
            version: version,
            buildNumber: build,
          ),
        ),
      ],
      child: HanduLinkApp(
        initialLocation: opened.recoveredFrom != null ? '/settings?section=data' : '/dashboard',
        restoreWorkspace: settings.startupBehavior == StartupBehavior.restoreWorkspace,
      ),
    ),
  );
}

Future<void> _setupWindow() => AppWindow.configure(title: AppIdentity.name);

/// The OS credential store and whether it works. [linux],
/// [secretServiceAvailable] and [open] replace the real checks in tests.
@visibleForTesting
Future<(SecretStore, SecretStoreStatus)> openCredentialStore({
  bool? linux,
  Future<bool?> Function()? secretServiceAvailable,
  SecretStore Function()? open,
}) async {
  // Without a keyring the Linux store aborts the process at its first use, so
  // it is never touched. The app opens with saving turned off, as it does on
  // other systems when their store fails, and the UI says how to fix it.
  if ((linux ?? PlatformInfo.isLinux) && await (secretServiceAvailable ?? linuxSecretServiceAvailable)() == false) {
    const secrets = UnavailableSecretStore(UnavailableSecretStore.linuxDetail);
    _log.warn('No Secret Service; saving secrets is turned off');
    return (secrets, await secrets.probe());
  }
  final secrets = (open ?? SecureSecretStore.new)();
  final status = await secrets.probe();
  if (!status.isAvailable) _log.warn('Credential store unavailable', context: {'detail': status.detail});
  return (secrets, status);
}

/// The version and build number; "unknown" and nothing when they cannot be
/// read. A made-up version would be shown in About and diagnostics, and the
/// update check would take every release for a newer one.
@visibleForTesting
Future<(String, String)> readAppVersion({Future<PackageInfo> Function()? load}) async {
  try {
    final pkg = await (load ?? PackageInfo.fromPlatform)();
    return (pkg.version, pkg.buildNumber);
  } on Object catch (e) {
    _log.warn('Could not read the app version', error: e);
    return ('unknown', '');
  }
}
