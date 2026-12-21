import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import 'cloud_import_service.dart';

/// Lists and imports servers through the installed cloud tools.
final cloudImportServiceProvider = Provider<CloudImportService>(
  (ref) => CloudImportService(
    runner: ref.watch(localProcessRunnerProvider),
    locator: ref.watch(externalToolLocatorProvider),
    connections: ref.watch(connectionRepositoryProvider),
    groups: ref.watch(groupRepositoryProvider),
    activity: ref.watch(activityRecorderProvider),
    defaultUsername: ref.watch(settingsProvider.select((s) => s.defaultUsername)),
  ),
);
