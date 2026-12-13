import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../app/providers.dart';
import '../terminal/workspace_controller.dart';
import 'local_process_runner.dart';
import 'remote_access.dart';

/// Command runners for administration features (monitoring, services,
/// logs, containers). Kept apart from `app/providers.dart` because it needs
/// the UI's prompt provider, which lives with the terminal workspace.
final remoteAccessProvider = Provider<RemoteAccess>(
  (ref) => RemoteAccess(
    manager: ref.watch(connectionManagerProvider),
    resolveTarget: (profile) => ref.read(targetResolverProvider).resolve(profile, ref.read(settingsProvider)),
    interaction: ref.watch(sshInteractionProvider),
    sessionSecrets: ref.watch(sessionSecretStoreProvider),
  ),
);

/// Runs programs on this computer (ping, traceroute, git). Only ever on a
/// user's action; see docs/NETWORK_OPERATIONS.md.
final localProcessRunnerProvider = Provider<LocalProcessRunner>((ref) => const LocalProcessRunner());
