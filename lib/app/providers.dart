import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/legacy.dart';

import '../core/logging/log_file.dart';
import '../core/platform/capabilities.dart';
import '../core/platform/external_tool.dart';
import '../core/platform/local_process.dart';
import '../features/activity/activity_recorder.dart';
import '../features/activity/retention.dart';
import '../data/database/app_database.dart';
import '../data/repositories/drift_repositories.dart';
import '../data/secure/secure_secret_store.dart';
import '../domain/entities/entities.dart';
import '../domain/interfaces/repositories.dart';
import '../domain/interfaces/secret_store.dart';
import '../domain/services/connection_settings_resolver.dart';
import '../features/connections/group_service.dart';
import '../features/connections/ssh_config_importer.dart';
import '../features/credentials/credential_vault.dart';
import '../features/port_forwarding/forwarding_service.dart';
import '../features/settings/backup_service.dart';
import '../features/sftp/transfer_queue.dart';
import '../features/ssh/connection_manager.dart';
import '../features/ssh/host_key_verifier.dart';
import '../features/ssh/ssh_connection.dart';
import '../features/ssh/ssh_agent_client.dart';
import '../features/ssh/ssh_connector.dart';
import '../features/ssh/proxy_connector.dart';
import '../features/ssh/ssh_target.dart';

/// Composition root. Infrastructure providers are overridden in
/// `bootstrap.dart` (real database, OS credential store) and in tests
/// (in-memory database, [MemorySecretStore]).

// ------------------------------------------------------------ infrastructure

final databaseProvider = Provider<AppDatabase>((ref) => throw UnimplementedError('overridden in bootstrap'));

final secretStoreProvider = Provider<SecretStore>((ref) => throw UnimplementedError('overridden in bootstrap'));

/// Secrets that must not outlive the process (passwords typed with
/// "don't remember"). Emptied whenever the app locks.
final sessionSecretStoreProvider = Provider<MemorySecretStore>((ref) => MemorySecretStore());

final secretStoreStatusProvider = Provider<SecretStoreStatus>(
  (ref) => const SecretStoreStatus(SecretStoreState.available),
);

class StartupInfo {
  const StartupInfo({
    this.databasePath = '',
    this.recoveredDatabase,
    this.upgradeCopy,
    this.version = '',
    this.buildNumber = '',
  });
  final String databasePath;
  final String? recoveredDatabase;

  /// The copy of the database kept before this start upgraded its schema.
  final String? upgradeCopy;
  final String version;
  final String buildNumber;
}

final startupInfoProvider = Provider<StartupInfo>((ref) => const StartupInfo());

/// The rotating log file in the data folder, whether or not it is being
/// written to (see `AppSettings.keepLogFile`). Null where there is none, as
/// in widget tests.
final logFileProvider = Provider<LogFile?>((ref) => null);

/// What this operating system and computer support. Tests override it to
/// render other platforms.
final capabilityRegistryProvider = Provider<CapabilityRegistry>(
  (ref) => CapabilityRegistry(toolPaths: ref.watch(settingsProvider.select((s) => s.toolPaths))),
);

/// Finds aws, doctl, az and ansible-playbook, honouring the paths saved in
/// Settings → Integrations.
final externalToolLocatorProvider = Provider<ExternalToolLocator>(
  (ref) => ExternalToolLocator(overrides: ref.watch(settingsProvider.select((s) => s.toolPaths))),
);

final localProcessRunnerProvider = Provider<LocalProcessRunner>((ref) => LocalProcessRunner());

// --------------------------------------------------------------- repositories

final connectionRepositoryProvider = Provider<ConnectionRepository>(
  (ref) => DriftConnectionRepository(ref.watch(databaseProvider)),
);
final groupRepositoryProvider = Provider<GroupRepository>((ref) => DriftGroupRepository(ref.watch(databaseProvider)));
final credentialRepositoryProvider = Provider<CredentialRepository>(
  (ref) => DriftCredentialRepository(ref.watch(databaseProvider)),
);
final sshKeyRepositoryProvider = Provider<SshKeyRepository>(
  (ref) => DriftSshKeyRepository(ref.watch(databaseProvider)),
);
final knownHostRepositoryProvider = Provider<KnownHostRepository>(
  (ref) => DriftKnownHostRepository(ref.watch(databaseProvider)),
);
final historyRepositoryProvider = Provider<SessionHistoryRepository>(
  (ref) => DriftSessionHistoryRepository(ref.watch(databaseProvider)),
);
final forwardRepositoryProvider = Provider<PortForwardRepository>(
  (ref) => DriftPortForwardRepository(ref.watch(databaseProvider)),
);
final snippetRepositoryProvider = Provider<SnippetRepository>(
  (ref) => DriftSnippetRepository(ref.watch(databaseProvider)),
);
final terminalProfileRepositoryProvider = Provider<TerminalProfileRepository>(
  (ref) => DriftTerminalProfileRepository(ref.watch(databaseProvider)),
);
final settingsRepositoryProvider = Provider<SettingsRepository>(
  (ref) => DriftSettingsRepository(ref.watch(databaseProvider)),
);
final activityRepositoryProvider = Provider<ActivityRepository>(
  (ref) => DriftActivityRepository(ref.watch(databaseProvider)),
);
final jobRepositoryProvider = Provider<JobRepository>((ref) => DriftJobRepository(ref.watch(databaseProvider)));
final sftpProfileRepositoryProvider = Provider<SftpProfileRepository>(
  (ref) => DriftSftpProfileRepository(ref.watch(databaseProvider)),
);

final endpointRepositoryProvider = Provider<EndpointRepository>(
  (ref) => DriftEndpointRepository(ref.watch(databaseProvider)),
);
final metricRepositoryProvider = Provider<MetricRepository>(
  (ref) => DriftMetricRepository(ref.watch(databaseProvider)),
);
final networkProxyRepositoryProvider = Provider<NetworkProxyRepository>(
  (ref) => DriftNetworkProxyRepository(ref.watch(databaseProvider)),
);
final groupSettingsRepositoryProvider = Provider<GroupSettingsRepository>(
  (ref) => DriftGroupSettingsRepository(ref.watch(databaseProvider)),
);
final commandHistoryStoreProvider = Provider<CommandHistoryStore>(
  (ref) => DriftCommandHistoryStore(ref.watch(databaseProvider)),
);

// ---------------------------------------------------------------- live lists

final connectionsProvider = StreamProvider<List<ConnectionProfile>>(
  (ref) => ref.watch(connectionRepositoryProvider).watchAll(),
);
final groupsProvider = StreamProvider<List<ConnectionGroup>>((ref) => ref.watch(groupRepositoryProvider).watchAll());
final credentialsProvider = StreamProvider<List<CredentialMetadata>>(
  (ref) => ref.watch(credentialRepositoryProvider).watchAll(),
);
final sshKeysProvider = StreamProvider<List<SshKeyMetadata>>((ref) => ref.watch(sshKeyRepositoryProvider).watchAll());
final knownHostsProvider = StreamProvider<List<KnownHost>>((ref) => ref.watch(knownHostRepositoryProvider).watchAll());
final recentHistoryProvider = StreamProvider<List<SessionHistoryEntry>>(
  (ref) => ref.watch(historyRepositoryProvider).watchRecent(limit: 100),
);
final forwardRulesProvider = StreamProvider<List<PortForwardRule>>(
  (ref) => ref.watch(forwardRepositoryProvider).watchAll(),
);
final endpointsProvider = StreamProvider<List<Endpoint>>((ref) => ref.watch(endpointRepositoryProvider).watchAll());
final sftpProfilesProvider = StreamProvider<List<SftpProfile>>(
  (ref) => ref.watch(sftpProfileRepositoryProvider).watchAll(),
);
final networkProxiesProvider = StreamProvider<List<NetworkProxy>>(
  (ref) => ref.watch(networkProxyRepositoryProvider).watchAll(),
);
final groupSettingsProvider = StreamProvider<List<GroupDefaults>>(
  (ref) => ref.watch(groupSettingsRepositoryProvider).watchAll(),
);
final snippetsProvider = StreamProvider<List<CommandSnippet>>((ref) => ref.watch(snippetRepositoryProvider).watchAll());
final terminalProfilesProvider = StreamProvider<List<TerminalProfile>>(
  (ref) => ref.watch(terminalProfileRepositoryProvider).watchAll(),
);

// ------------------------------------------------------------------ settings

const settingsKey = 'app.settings';

final initialSettingsProvider = Provider<AppSettings>((ref) => const AppSettings());

class SettingsController extends Notifier<AppSettings> {
  @override
  AppSettings build() => ref.watch(initialSettingsProvider);

  Future<void> update(AppSettings Function(AppSettings) change) async {
    state = change(state);
    await ref.read(settingsRepositoryProvider).write(settingsKey, jsonEncode(state.toJson()));
  }

  static Future<AppSettings> load(SettingsRepository repo) async {
    final raw = await repo.read(settingsKey);
    if (raw == null) return const AppSettings();
    try {
      return AppSettings.fromJson(jsonDecode(raw) as Map<String, Object?>);
    } on Object {
      return const AppSettings();
    }
  }
}

final settingsProvider = NotifierProvider<SettingsController, AppSettings>(SettingsController.new);

// -------------------------------------------------------------- application

/// Writes the local activity history; records nothing while the user has
/// turned it off in Settings → Backup & data.
final activityRecorderProvider = Provider<ActivityRecorder>(
  (ref) =>
      ActivityRecorder(ref.watch(activityRepositoryProvider), enabled: () => ref.read(settingsProvider).recordActivity),
);

/// Prunes local history; started by the app shell.
final retentionServiceProvider = Provider<RetentionService>((ref) {
  final service = RetentionService(
    activity: ref.watch(activityRepositoryProvider),
    history: ref.watch(historyRepositoryProvider),
    jobs: ref.watch(jobRepositoryProvider),
    metrics: ref.watch(metricRepositoryProvider),
    settings: () => ref.read(settingsProvider),
  );
  ref.onDispose(service.stop);
  return service;
});

final credentialVaultProvider = Provider<CredentialVault>(
  (ref) => CredentialVault(
    secrets: ref.watch(secretStoreProvider),
    credentials: ref.watch(credentialRepositoryProvider),
    keys: ref.watch(sshKeyRepositoryProvider),
    sessionStore: ref.watch(sessionSecretStoreProvider),
    activity: ref.watch(activityRecorderProvider),
    connections: ref.watch(connectionRepositoryProvider),
    groups: ref.watch(groupRepositoryProvider),
  ),
);

final hostKeyVerifierProvider = Provider<HostKeyVerifier>(
  (ref) => HostKeyVerifier(
    ref.watch(knownHostRepositoryProvider),
    () => ref.read(settingsProvider).hostKeyPolicy,
    activity: ref.watch(activityRecorderProvider),
  ),
);

/// Opens SSH and SFTP routes through a saved SOCKS5 or HTTP CONNECT proxy.
final proxyConnectorProvider = Provider<ProxyConnector>((ref) => SocketProxyConnector());

/// This computer's SSH agent (SSH_AUTH_SOCK, or the OpenSSH pipe on
/// Windows). Tests put a fake in its place.
final sshAgentClientProvider = Provider<SshAgentClient>((ref) => SshAgentClient());

/// The keys the agent holds now, for choosing one to pin; empty without an
/// agent or when it cannot be reached. Read again each time it is watched
/// anew (the agent's keys change outside the app).
final agentKeysProvider = FutureProvider.autoDispose<List<SshAgentKey>>((ref) async {
  final agent = ref.watch(sshAgentClientProvider);
  if (!agent.isConfigured) return const [];
  try {
    return await agent.keys().timeout(const Duration(seconds: 5));
  } on Object {
    return const [];
  }
});

final sshConnectorProvider = Provider<SshConnector>(
  (ref) => SshConnector(
    vault: ref.watch(credentialVaultProvider),
    verifier: ref.watch(hostKeyVerifierProvider),
    history: ref.watch(historyRepositoryProvider),
    keys: ref.watch(sshKeyRepositoryProvider),
    activity: ref.watch(activityRecorderProvider),
    agent: ref.watch(sshAgentClientProvider),
    proxyConnector: ref.watch(proxyConnectorProvider),
  ),
);

final connectionManagerProvider = Provider<ConnectionManager>((ref) {
  final manager = ConnectionManager(
    connector: ref.watch(sshConnectorProvider),
    history: ref.watch(historyRepositoryProvider),
    connections: ref.watch(connectionRepositoryProvider),
    activity: ref.watch(activityRecorderProvider),
  );
  ref.onDispose(manager.dispose);
  return manager;
});

final activeConnectionsProvider = StreamProvider<List<SshConnection>>((ref) async* {
  final manager = ref.watch(connectionManagerProvider);
  yield manager.active;
  yield* manager.changes;
});

final targetResolverProvider = Provider<SshTargetResolver>(
  (ref) => SshTargetResolver(
    ref.watch(connectionRepositoryProvider),
    groups: ref.watch(groupRepositoryProvider),
    groupSettings: ref.watch(groupSettingsRepositoryProvider),
    proxies: ref.watch(networkProxyRepositoryProvider),
  ),
);

/// Every saved connection as it is used: its group settings, and the app
/// defaults, applied ([ConnectionSettingsResolver]). Read this, not
/// [connectionsProvider], wherever a setting a group can give is shown or
/// acted on. Loading until the connections, the groups and their settings
/// have all loaded, so a stored value is never shown in place of the
/// group's, even for a moment.
final effectiveConnectionsProvider = Provider<AsyncValue<List<ConnectionProfile>>>((ref) {
  final connections = ref.watch(connectionsProvider);
  final groups = ref.watch(groupsProvider);
  final defaults = ref.watch(groupSettingsProvider);
  final settings = ref.watch(settingsProvider);
  if (connections.hasError) return AsyncError(connections.error!, connections.stackTrace ?? StackTrace.current);
  final list = connections.value;
  if (list == null) return const AsyncLoading();
  // Nothing inherits: nothing to wait for.
  if (list.every((c) => c.inheritedFields.isEmpty)) return AsyncData(list);
  if (groups.value == null || defaults.value == null) return const AsyncLoading();
  return AsyncData(resolveConnections(list, groups: groups.value!, defaults: defaults.value!, settings: settings));
});

final groupServiceProvider = Provider<GroupService>(
  (ref) => GroupService(
    groups: ref.watch(groupRepositoryProvider),
    settings: ref.watch(groupSettingsRepositoryProvider),
    connections: ref.watch(connectionRepositoryProvider),
    vault: ref.watch(credentialVaultProvider),
    activity: ref.watch(activityRecorderProvider),
  ),
);

/// Whether the saved settings of the connection a running session came
/// from now differ from those it was opened with: the session keeps the
/// old ones until it is opened again. False for quick connections, a
/// deleted connection, and while loading.
final savedTargetChangedProvider = FutureProvider.autoDispose.family<bool, SshTarget>((ref, running) async {
  final id = running.profileId;
  if (id == null) return false;
  final profile = ref.watch(effectiveConnectionProvider(id));
  ref.watch(networkProxiesProvider);
  final settings = ref.watch(settingsProvider);
  if (profile == null) return false;
  try {
    final saved = await ref.watch(targetResolverProvider).resolve(profile, settings);
    return running.differsForSession(saved);
  } on Object {
    // A broken route (a deleted jump host) is reported when it is opened.
    return false;
  }
});

/// One connection as it is used, by id; null while loading or once deleted.
final effectiveConnectionProvider = Provider.family<ConnectionProfile?, String>(
  (ref, id) => ref.watch(effectiveConnectionsProvider).value?.where((c) => c.id == id).firstOrNull,
);

/// The environment of a saved connection as it is used (a group can give
/// it); none for a quick connection (null id), while loading, or once
/// deleted. Drives the environment rail on terminal tabs and panes.
final connectionEnvironmentProvider = Provider.family<EnvironmentTag, String?>(
  (ref, id) =>
      id == null ? EnvironmentTag.none : ref.watch(effectiveConnectionProvider(id))?.environment ?? EnvironmentTag.none,
);

/// [list] with group settings applied; see [effectiveConnectionsProvider].
List<ConnectionProfile> resolveConnections(
  List<ConnectionProfile> list, {
  required List<ConnectionGroup> groups,
  required List<GroupDefaults> defaults,
  required AppSettings settings,
}) {
  const resolver = ConnectionSettingsResolver();
  final byId = {for (final g in groups) g.id: g};
  final settingsById = {for (final d in defaults) d.groupId: d};
  return [for (final c in list) resolver.resolve(c, groups: byId, defaults: settingsById, appDefaults: settings)];
}

/// Loads one connection as it is used now (group settings applied), or null
/// when it is no longer saved. For code that acts at a moment of its own
/// (each poll of a monitor, a command about to run) rather than on screen.
final effectiveProfileLoaderProvider = Provider<Future<ConnectionProfile?> Function(String id)>((ref) {
  final connections = ref.watch(connectionRepositoryProvider);
  final resolver = ref.watch(targetResolverProvider);
  return (id) async {
    final stored = await connections.getById(id);
    if (stored == null) return null;
    return resolver.effectiveProfile(stored, ref.read(settingsProvider));
  };
});

final transferQueueProvider = ChangeNotifierProvider<TransferQueue>((ref) {
  final queue = TransferQueue(
    activity: ref.watch(activityRecorderProvider),
    maxConcurrent: ref.read(settingsProvider).transferConcurrency,
  );
  // Follows the setting without dropping the queue.
  ref.listen(settingsProvider.select((s) => s.transferConcurrency), (_, n) => queue.maxConcurrent = n);
  return queue;
});

final forwardingServiceProvider = ChangeNotifierProvider<ForwardingService>(
  (ref) => ForwardingService(activity: ref.watch(activityRecorderProvider)),
);

final backupServiceProvider = Provider<BackupService>(
  (ref) => BackupService(
    connections: ref.watch(connectionRepositoryProvider),
    groups: ref.watch(groupRepositoryProvider),
    snippets: ref.watch(snippetRepositoryProvider),
    forwards: ref.watch(forwardRepositoryProvider),
    knownHosts: ref.watch(knownHostRepositoryProvider),
    credentials: ref.watch(credentialRepositoryProvider),
    keys: ref.watch(sshKeyRepositoryProvider),
    terminalProfiles: ref.watch(terminalProfileRepositoryProvider),
    secrets: ref.watch(secretStoreProvider),
    transaction: ref.watch(databaseProvider).transaction,
    endpoints: ref.watch(endpointRepositoryProvider),
    sftpProfiles: ref.watch(sftpProfileRepositoryProvider),
    proxies: ref.watch(networkProxyRepositoryProvider),
    groupSettings: ref.watch(groupSettingsRepositoryProvider),
    activity: ref.watch(activityRecorderProvider),
    appSettings: () => ref.read(settingsProvider),
  ),
);

final sshConfigImporterProvider = Provider<SshConfigImporter>(
  (ref) => SshConfigImporter(
    connections: ref.watch(connectionRepositoryProvider),
    forwards: ref.watch(forwardRepositoryProvider),
    vault: ref.watch(credentialVaultProvider),
    keys: ref.watch(sshKeyRepositoryProvider),
  ),
);

/// Resolves the terminal profile for a connection (its own or default).
final terminalProfileForProvider = Provider.family<TerminalProfile, String?>((ref, profileId) {
  final settings = ref.watch(settingsProvider);
  if (profileId == null) return settings.terminal;
  final profiles = ref.watch(terminalProfilesProvider).value ?? const [];
  return profiles.where((p) => p.id == profileId).firstOrNull ?? settings.terminal;
});
