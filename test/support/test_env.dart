import 'package:dartssh2/dartssh2.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:handu_link/data/database/app_database.dart';
import 'package:handu_link/data/repositories/drift_repositories.dart';
import 'package:handu_link/data/secure/secure_secret_store.dart';
import 'package:handu_link/domain/entities/app_settings.dart';
import 'package:handu_link/features/activity/activity_recorder.dart';
import 'package:handu_link/features/credentials/credential_vault.dart';
import 'package:handu_link/features/ssh/connection_manager.dart';
import 'package:handu_link/features/ssh/host_key_verifier.dart';
import 'package:handu_link/features/ssh/ssh_connector.dart';
import 'package:handu_link/features/ssh/ssh_interaction.dart';

/// Real repositories over an in-memory SQLite database plus an in-memory
/// secret store: everything except the OS keychain is the production code.
class TestEnv {
  TestEnv({AppDatabase? db, this.policy = HostKeyPolicy.ask}) : db = db ?? AppDatabase(NativeDatabase.memory()) {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  }

  final AppDatabase db;
  HostKeyPolicy policy;
  final secrets = MemorySecretStore();
  final session = MemorySecretStore();

  late final connections = DriftConnectionRepository(db);
  late final groups = DriftGroupRepository(db);
  late final credentials = DriftCredentialRepository(db);
  late final keys = DriftSshKeyRepository(db);
  late final knownHosts = DriftKnownHostRepository(db);
  late final history = DriftSessionHistoryRepository(db);
  late final forwards = DriftPortForwardRepository(db);
  late final snippets = DriftSnippetRepository(db);
  late final terminalProfiles = DriftTerminalProfileRepository(db);
  late final settings = DriftSettingsRepository(db);
  late final activity = DriftActivityRepository(db);
  late final metrics = DriftMetricRepository(db);
  late final endpoints = DriftEndpointRepository(db);
  late final sftpProfiles = DriftSftpProfileRepository(db);
  late final proxies = DriftNetworkProxyRepository(db);
  late final groupSettings = DriftGroupSettingsRepository(db);
  late final commandHistory = DriftCommandHistoryStore(db);

  /// Records into [activity], as the app does.
  late final recorder = ActivityRecorder(activity);

  late final vault = CredentialVault(
    secrets: secrets,
    credentials: credentials,
    keys: keys,
    sessionStore: session,
    activity: recorder,
    connections: connections,
    groups: groups,
  );
  late final verifier = HostKeyVerifier(knownHosts, () => policy, activity: recorder);
  late final connector = SshConnector(
    vault: vault,
    verifier: verifier,
    history: history,
    keys: keys,
    activity: recorder,
  );
  late final manager = ConnectionManager(
    connector: connector,
    history: history,
    connections: connections,
    activity: recorder,
  );

  Future<void> dispose() async {
    await manager.dispose();
    await db.close();
  }
}

/// Answers prompts from a script and records what was asked.
class ScriptedInteraction implements SshInteraction {
  ScriptedInteraction({
    this.hostKey = HostKeyDecision.trust,
    List<String?> passwords = const [],
    List<String?> passphrases = const [],
    this.rememberSecrets = false,
  }) : _passwords = List.of(passwords),
       _passphrases = List.of(passphrases);

  HostKeyDecision hostKey;
  final List<String?> _passwords;
  final List<String?> _passphrases;
  final bool rememberSecrets;

  final hostKeyRequests = <HostKeyPromptRequest>[];
  int passwordRequests = 0;
  int passphraseRequests = 0;

  @override
  Future<HostKeyDecision> confirmHostKey(HostKeyPromptRequest request) async {
    hostKeyRequests.add(request);
    return hostKey;
  }

  @override
  Future<SecretAnswer?> requestPassword(PromptTarget target, {bool retry = false}) async {
    passwordRequests++;
    if (_passwords.isEmpty) return null;
    final v = _passwords.removeAt(0);
    return v == null ? null : SecretAnswer(v, remember: rememberSecrets);
  }

  @override
  Future<SecretAnswer?> requestPassphrase(String keyLabel, {bool retry = false}) async {
    passphraseRequests++;
    if (_passphrases.isEmpty) return null;
    final v = _passphrases.removeAt(0);
    return v == null ? null : SecretAnswer(v, remember: rememberSecrets);
  }

  @override
  Future<List<String>?> keyboardInteractive(PromptTarget target, SSHUserInfoRequest request) async => null;

  /// The answer to agent-use prompts; deny unless a test says otherwise.
  AgentUseDecision agentUse = AgentUseDecision.deny;
  final agentUseRequests = <AgentUseRequest>[];

  @override
  Future<AgentUseDecision> confirmAgentUse(AgentUseRequest request) async {
    agentUseRequests.add(request);
    return agentUse;
  }

  final securityKeyRequests = <SecurityKeyRequest>[];
  int securityKeyDismissals = 0;

  @override
  void Function() securityKeyPresence(SecurityKeyRequest request) {
    securityKeyRequests.add(request);
    return () => securityKeyDismissals++;
  }
}
