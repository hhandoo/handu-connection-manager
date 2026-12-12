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
import '../core/platform/app_window.dart';
import '../core/platform/platform_info.dart';
import '../data/database/database_opener.dart';
import '../data/repositories/drift_repositories.dart';
import '../data/secure/secure_secret_store.dart';
import '../domain/entities/app_settings.dart';
import '../features/ssh/ui/dialog_ssh_interaction.dart';
import '../features/terminal/workspace_controller.dart';
import 'app.dart';
import 'configuration/app_identity.dart';
import 'providers.dart';
import 'router.dart';
import 'startup_failure.dart';

final _log = Logger('bootstrap');

/// Opens infrastructure (window, database, credential store, settings)
/// and starts the widget tree with those instances injected.
///
/// [dataDirectory] replaces the per-user data folder; the native integration
/// test uses it to stay away from real data.
Future<void> bootstrap({Directory? dataDirectory}) async {
  WidgetsFlutterBinding.ensureInitialized();
  AppLogging.init(level: kDebugMode ? Level.FINE : Level.INFO, echoToConsole: kDebugMode);

  FlutterError.onError = (details) {
    _log.failure('Unhandled Flutter error', error: details.exception);
    if (kDebugMode) FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    _log.failure('Unhandled error', error: error);
    return true;
  };

  await _setupWindow();
  try {
    await _start(dataDirectory);
  } on Object catch (e, st) {
    // Never leave the user with a blank window.
    _log.failure('Startup failed', error: e, stackTrace: st);
    runApp(StartupFailureApp(error: e));
  }
}

Future<void> _start(Directory? dataDirectory) async {
  final dataDir = dataDirectory ?? await getApplicationSupportDirectory();
  if (PlatformInfo.isAndroid) {
    final files = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'Phone files'));
    await files.create(recursive: true);
    PlatformInfo.mobileFilesDirectory = files.path;
  }
  final opened = await DatabaseOpener.open(dataDir);
  final secrets = SecureSecretStore();
  final status = await secrets.probe();
  if (!status.isAvailable) _log.warn('Credential store unavailable', context: {'detail': status.detail});

  final settings = await SettingsController.load(DriftSettingsRepository(opened.database));
  var version = '0.1.0';
  var build = '1';
  try {
    final pkg = await PackageInfo.fromPlatform();
    version = pkg.version;
    build = pkg.buildNumber;
  } on Object {
    // Version is cosmetic; keep defaults.
  }
  _log.event('Started', {'version': version, 'os': Platform.operatingSystem});

  runApp(
    ProviderScope(
      overrides: [
        databaseProvider.overrideWithValue(opened.database),
        secretStoreProvider.overrideWithValue(secrets),
        secretStoreStatusProvider.overrideWithValue(status),
        initialSettingsProvider.overrideWithValue(settings),
        sshInteractionProvider.overrideWithValue(DialogSshInteraction(rootNavigatorKey)),
        startupInfoProvider.overrideWithValue(
          StartupInfo(
            databasePath: opened.file.path,
            recoveredDatabase: opened.recoveredFrom,
            version: version,
            buildNumber: build,
          ),
        ),
      ],
      child: HanduConnectionManagerApp(
        initialLocation: opened.recoveredFrom != null ? '/settings?section=data' : '/dashboard',
        restoreWorkspace: settings.startupBehavior == StartupBehavior.restoreWorkspace,
      ),
    ),
  );
}

Future<void> _setupWindow() => AppWindow.configure(title: AppIdentity.name);
