import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;

import '../../core/errors/app_exception.dart';
import '../../core/logging/app_logger.dart';
import '../../core/platform/external_tool.dart';
import '../../core/platform/local_process.dart';
import '../../core/security/private_files.dart';
import '../../core/utilities/cancellation.dart';
import '../../core/utilities/format.dart';
import '../../domain/entities/entities.dart';
import '../../domain/interfaces/repositories.dart';
import '../../domain/services/ssh_key_codec.dart';
import '../activity/activity_recorder.dart';
import '../credentials/credential_vault.dart';
import '../ssh/ssh_agent_client.dart';
import '../ssh/ssh_target.dart';
import 'ansible_plan.dart';
import 'vault_agent_server.dart';

final _log = Logger('ansible');

/// Asks for the passphrase of an encrypted key; null when the user cancels.
typedef PassphrasePrompt = Future<String?> Function(SshKeyMetadata key, {required bool retry});

/// How a run ended.
class AnsibleRunResult {
  const AnsibleRunResult({
    required this.exitCode,
    required this.duration,
    required this.recap,
    this.stoppedBy,
    this.error,
  });

  final int exitCode;
  final Duration duration;
  final List<AnsibleRecapHost> recap;

  /// Set when the app stopped the run (cancel).
  final FailureKind? stoppedBy;

  /// Set when the run could not start.
  final AppException? error;

  bool get cancelled => stoppedBy == FailureKind.cancelled;
  bool get ok => error == null && stoppedBy == null && exitCode == 0;
}

/// Runs `ansible-playbook` on saved connections, without a terminal.
///
/// - Hosts come from [AnsiblePlanner]: key or agent logins only, no proxies.
/// - Keys from the credential store are served for the run's lifetime by a
///   [VaultAgentServer] on a private socket; nothing secret is written to
///   disk. The user's own agent is passed through only for hosts that sign
///   in with it.
/// - Host keys are checked strictly against the app's trusted keys
///   ([AnsiblePlanner.trustedKeys]); the user's known_hosts and ssh config
///   are not read.
/// - The run folder (inventory, ssh config, public keys, the agent socket)
///   is 0700 and removed when the run ends; folders left by a crash are
///   removed the next time a run starts.
/// - Only a summary is kept in the activity log: the playbook's file name,
///   host count, mode and recap counts. The output itself is not stored.
class AnsibleRunner {
  AnsibleRunner({
    required this.runner,
    required this.locator,
    required this.resolver,
    required this.keys,
    required this.knownHosts,
    required this.vault,
    this.activity,
    SshAgentClient Function()? systemAgent,
    this.tempRoot,
  }) : _systemAgent = systemAgent ?? SshAgentClient.new;

  final LocalProcessRunner runner;
  final ExternalToolLocator locator;
  final SshTargetResolver resolver;
  final SshKeyRepository keys;
  final KnownHostRepository knownHosts;
  final CredentialVault vault;
  final ActivityRecorder? activity;
  final SshAgentClient Function() _systemAgent;

  /// Where run folders are made; the system's temporary folder by default.
  final Directory? tempRoot;

  static const runFolderPrefix = 'handulink-ansible-';
  static const maxKeptLines = 20000;

  Directory get _root => tempRoot ?? Directory.systemTemp;

  ToolLookup locate() => locator.locate(ExternalTool.ansiblePlaybook);

  /// Works out which of [profiles] the run reaches, and why the others are
  /// left out. [profiles] are the connections as stored: each is resolved
  /// here, so what a group gives it (login, jump host, proxy, execution
  /// policy, environment tag) decides whether and how it takes part.
  Future<AnsiblePlan> plan(List<ConnectionProfile> profiles, AppSettings settings, {required bool checkMode}) async {
    final candidates = <AnsibleCandidate>[];
    final effective = await resolver.effectiveProfiles(profiles, settings);
    for (final (i, stored) in profiles.indexed) {
      final profile = effective[i];
      try {
        candidates.add(AnsibleCandidate(profile, target: await resolver.resolve(stored, settings)));
      } on Object catch (e) {
        candidates.add(AnsibleCandidate(profile, error: AppException.from(e).message));
      }
    }
    final saved = {for (final k in await keys.getAll()) k.id: k};
    return AnsiblePlanner.plan(candidates, checkMode: checkMode, keys: saved);
  }

  /// Removes run folders left behind by a crash: older than a day, so a run
  /// of another window of the app is never touched.
  Future<int> sweep({Duration olderThan = const Duration(days: 1)}) async {
    var removed = 0;
    try {
      await for (final e in _root.list(followLinks: false)) {
        if (e is! Directory || !p.basename(e.path).startsWith(runFolderPrefix)) continue;
        final stat = await e.stat();
        if (DateTime.now().difference(stat.modified) < olderThan) continue;
        await e.delete(recursive: true);
        removed++;
      }
    } on Object catch (e) {
      _log.warn('Could not sweep old run folders', error: e);
    }
    return removed;
  }

  Future<List<VaultAgentKey>> _loadKeys(Set<String> ids, PassphrasePrompt ask, Directory dir) async {
    final out = <VaultAgentKey>[];
    await Directory(p.join(dir.path, 'keys')).create();
    for (final id in ids) {
      final meta = await keys.getById(id);
      if (meta == null) throw AppException(FailureKind.notFound, 'A selected SSH key no longer exists.');
      final pem = await vault.readPrivateKey(id);
      if (pem == null) {
        throw AppException(
          FailureKind.notFound,
          'The private key "${meta.label}" is missing from the credential store.',
        );
      }
      List<SSHKeyPair> pairs;
      if (!meta.encrypted) {
        pairs = SshKeyCodec.decode(pem);
      } else {
        var passphrase = await vault.readSavedPassphrase(meta);
        var retry = false;
        while (true) {
          passphrase ??= await ask(meta, retry: retry);
          if (passphrase == null) throw AppException(FailureKind.cancelled, 'Passphrase entry was canceled.');
          try {
            pairs = await SshKeyCodec.decodeInBackground(pem, passphrase: passphrase);
            break;
          } on AppException catch (e) {
            if (e.kind != FailureKind.keyPassphrase) rethrow;
            passphrase = null;
            retry = true;
          }
        }
      }
      final pair = pairs.first;
      Uint8List? certificate;
      final certLine = meta.certificate?.trim();
      if (certLine != null && certLine.isNotEmpty) {
        final parts = certLine.split(RegExp(r'\s+'));
        if (parts.length >= 2) {
          try {
            certificate = base64.decode(parts[1]);
          } on FormatException {
            certificate = null;
          }
        }
      }
      final key = VaultAgentKey(pair, comment: meta.label, certificate: certificate);
      final pub = File(_publicKeyPath(dir, id));
      await pub.writeAsString('${SshKeyCodec.publicKeyLine(key.publicBlob)}\n');
      if (certificate != null) {
        final type = SSHHostKey.getType(certificate);
        await File(
          // OpenSSH looks for <IdentityFile>-cert.pub next to the key.
          '${_publicKeyPath(dir, id)}-cert.pub',
        ).writeAsString('$type ${base64.encode(certificate)}\n');
      }
      out.add(key);
    }
    return out;
  }

  static String _safeId(String id) => id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_');
  static String _publicKeyPath(Directory dir, String keyId) => p.join(dir.path, 'keys', '${_safeId(keyId)}.pub');

  /// Runs [options] on [plan]'s hosts. [onLine] gets every line of output
  /// as it comes. Cancelling [cancel] stops ansible-playbook and every
  /// program it started.
  Future<AnsibleRunResult> run(
    AnsiblePlan plan,
    AnsibleOptions options, {
    required PassphrasePrompt askPassphrase,
    required void Function(ProcessLine line) onLine,
    CancellationToken? cancel,
  }) async {
    final watch = Stopwatch()..start();
    if (options.validate() case final problem?) throw AppException(FailureKind.validation, problem);
    if (plan.hosts.isEmpty) throw AppException(FailureKind.validation, 'None of the selected servers can be used.');
    final ansible = locate();
    final ansiblePath = ansible.path;
    if (ansiblePath == null) {
      throw AppException(
        FailureKind.notFound,
        ansible.problem ?? 'ansible-playbook was not found on this computer.',
        hint: 'Install Ansible (ansible-core) or set its path in Settings, under Integrations.',
      );
    }
    final keygen = locator.findExecutable('ssh-keygen');
    if (keygen == null) {
      throw AppException(FailureKind.notFound, 'ssh-keygen was not found; it comes with OpenSSH, which Ansible needs.');
    }
    if (!File(options.playbook).existsSync()) {
      throw AppException(FailureKind.notFound, 'The playbook ${p.basename(options.playbook)} was not found.');
    }
    await sweep();
    final dir = await _root.createTemp(runFolderPrefix);
    VaultAgentServer? agent;
    final kept = <String>[];
    StreamingResult? result;
    AppException? failure;
    try {
      await PrivateFiles.restrict([dir.path]);
      final served = await _loadKeys(plan.keyIds, askPassphrase, dir);
      cancel?.throwIfCancelled();
      agent = await VaultAgentServer.start(
        served,
        passThrough: plan.usesAgent ? AgentPassThrough(_systemAgent(), fingerprints: plan.agentFingerprints) : null,
        parent: dir,
      );
      final inventory = File(p.join(dir.path, 'inventory.json'));
      final trusted = File(p.join(dir.path, 'trusted_host_keys'));
      final script = File(p.join(dir.path, 'known-hosts.sh'));
      final config = File(p.join(dir.path, 'ssh_config'));
      await inventory.writeAsString(AnsiblePlanner.inventory(plan));
      await trusted.writeAsString(AnsiblePlanner.trustedKeys(plan, await knownHosts.getAll()));
      await script.writeAsString(AnsiblePlanner.knownHostsScript(sshKeygen: keygen, trustedFile: trusted.path));
      await runner.run('/bin/chmod', ['700', script.path], timeout: const Duration(seconds: 10));
      await config.writeAsString(
        AnsiblePlanner.sshConfig(
          plan,
          agentSocket: agent.socketPath,
          knownHostsCommand: script.path,
          noKeyFile: p.join(dir.path, 'no-default-keys'),
          publicKeyPath: (id) => _publicKeyPath(dir, id),
        ),
      );
      await PrivateFiles.restrict([dir.path], recursive: true);
      final env = locator.environmentFor(ExternalTool.ansiblePlaybook)
        ..remove('SSH_AUTH_SOCK')
        ..remove('ANSIBLE_CONFIG')
        ..addAll({
          'SSH_AUTH_SOCK': agent.socketPath,
          // Replaces Ansible's own ssh arguments (no ControlPersist master
          // left running), and comes before anything a playbook adds.
          'ANSIBLE_SSH_ARGS':
              '-F ${config.path} -o BatchMode=yes -o StrictHostKeyChecking=yes -o ControlMaster=no '
              '-o ControlPath=none',
          'ANSIBLE_HOST_KEY_CHECKING': 'True',
          'ANSIBLE_SSH_CONTROL_PATH_DIR': dir.path,
          'ANSIBLE_RETRY_FILES_ENABLED': '0',
          'ANSIBLE_NOCOLOR': '1',
          'ANSIBLE_FORCE_COLOR': '0',
          'ANSIBLE_STDOUT_CALLBACK': 'default',
          'ANSIBLE_INVENTORY_ENABLED': 'yaml',
          'PYTHONUNBUFFERED': '1',
        });
      if (config.path.contains(' ')) {
        throw AppException(FailureKind.validation, 'The temporary folder\'s path has a space, which Ansible splits.');
      }
      final process = await runner.start(
        ansiblePath,
        AnsiblePlanner.arguments(options, inventoryPath: inventory.path),
        workingDirectory: p.dirname(options.playbook),
        environment: env,
        cancel: cancel,
      );
      await for (final line in process.lines) {
        kept.add(line.text);
        if (kept.length > maxKeptLines) kept.removeRange(0, kept.length - maxKeptLines);
        onLine(line);
      }
      result = await process.result;
    } on AppException catch (e) {
      failure = e;
    } on Object catch (e) {
      failure = AppException.from(e);
    } finally {
      await agent?.close();
      try {
        await dir.delete(recursive: true);
      } on Object catch (e) {
        _log.warn('Could not remove the run folder', error: e);
      }
    }
    watch.stop();
    final recap = AnsibleRecap.parse(kept);
    final out = AnsibleRunResult(
      exitCode: result?.exitCode ?? -1,
      duration: watch.elapsed,
      recap: recap,
      stoppedBy: failure?.kind == FailureKind.cancelled ? FailureKind.cancelled : result?.stoppedBy,
      error: failure?.kind == FailureKind.cancelled ? null : failure,
    );
    await _record(plan, options, out);
    return out;
  }

  Future<void> _record(AnsiblePlan plan, AnsibleOptions options, AnsibleRunResult r) async {
    final name = p.basename(options.playbook);
    final mode = options.checkMode ? 'check mode' : 'for real';
    final hosts = plural(plan.hosts.length, 'server');
    final String summary;
    final ActivityOutcome outcome;
    if (r.error != null) {
      outcome = ActivityOutcome.failure;
      summary = 'Ansible $name ($mode) on $hosts did not run';
    } else if (r.cancelled) {
      outcome = ActivityOutcome.cancelled;
      summary = 'Ansible $name ($mode) on $hosts was stopped';
    } else {
      outcome = r.ok ? ActivityOutcome.success : ActivityOutcome.failure;
      summary = 'Ansible $name ($mode) on $hosts: ${AnsibleRecap.summary(r.recap)}';
    }
    int sum(String k) => r.recap.fold(0, (s, h) => s + h.count(k));
    await activity?.record(
      ActivityCategory.automation,
      'ansible_run',
      outcome: outcome,
      summary: summary,
      duration: r.duration,
      details: {
        'playbook': name,
        'hosts': plan.hosts.length,
        'excluded': plan.excluded.length,
        'checkMode': options.checkMode,
        'exitCode': r.exitCode,
        'ok': sum('ok'),
        'changed': sum('changed'),
        'failed': sum('failed'),
        'unreachable': sum('unreachable'),
      },
    );
  }
}
