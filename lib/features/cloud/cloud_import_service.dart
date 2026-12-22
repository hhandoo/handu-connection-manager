import 'dart:isolate';

import 'package:logging/logging.dart';
import 'package:uuid/uuid.dart';

import '../../core/errors/app_exception.dart';
import '../../core/logging/app_logger.dart';
import '../../core/platform/external_tool.dart';
import '../../core/platform/local_process.dart';
import '../../core/utilities/cancellation.dart';
import '../../core/utilities/format.dart';
import '../../domain/entities/entities.dart';
import '../../domain/interfaces/repositories.dart';
import '../activity/activity_recorder.dart';
import 'cloud_import_plan.dart';
import 'cloud_models.dart';
import 'cloud_parsers.dart';

final _log = Logger('cloud');

/// How imported servers are signed in to. No password or key is created:
/// a password is asked for at the first connection, unless one is saved
/// then.
enum CloudLogin {
  password('Ask for a password'),
  key('A saved SSH key'),
  agent('SSH agent');

  const CloudLogin(this.label);
  final String label;
}

/// What the user chose in the preview.
class CloudImportOptions {
  const CloudImportOptions({
    required this.groupName,
    this.username = '',
    this.login = CloudLogin.password,
    this.keyId,
    this.addressChoice = AddressChoice.publicIp,
  });

  /// The group the new connections go in; made when missing. Empty for no
  /// group.
  final String groupName;

  /// Empty: the user the cloud reports, else the default user name in
  /// Settings, else the provider's usual one.
  final String username;
  final CloudLogin login;
  final String? keyId;
  final AddressChoice addressChoice;
}

class CloudImportResult {
  const CloudImportResult({required this.created, required this.updated, this.groupId});
  final int created;
  final int updated;
  final String? groupId;
}

/// Lists servers through the installed aws, doctl and az tools and saves
/// them as connections.
///
/// - The tools run with the user's own sign-in; the app stores no cloud
///   keys and never reads the tools' configuration folders.
/// - Only read-only commands run (who am I, list servers): nothing is
///   created or changed in the cloud, and no login command is ever run.
/// - Their output is untrusted ([CloudParsers]); it is read on another
///   isolate, at most 16 MiB of it.
/// - Account ids, ARNs and e-mail addresses are shown, never stored or
///   logged; the runner logs only the program name, exit code and sizes.
/// - Telemetry and prompts of the tools are turned off
///   ([ExternalTool.quietEnvironment]).
class CloudImportService {
  CloudImportService({
    required this.runner,
    required this.locator,
    required this.connections,
    required this.groups,
    this.activity,
    this.defaultUsername = '',
  });

  final LocalProcessRunner runner;
  final ExternalToolLocator locator;
  final ConnectionRepository connections;
  final GroupRepository groups;
  final ActivityRecorder? activity;
  final String defaultUsername;

  static const identityTimeout = Duration(seconds: 90);
  static const listTimeout = Duration(minutes: 3);
  static const maxOutput = 16 << 20;
  static const _uuid = Uuid();

  ToolLookup locate(CloudProvider provider) => locator.locate(provider.tool);

  String _path(CloudProvider provider) {
    final found = locate(provider);
    if (found.path case final path?) return path;
    throw AppException(
      FailureKind.notFound,
      found.problem ?? '${provider.tool.program} was not found on this computer.',
      hint: 'Install the ${provider.tool.label} or set its path in Settings, under Integrations.',
    );
  }

  void _check(CloudProvider provider, String scope, String region) {
    if (provider.validateScope(scope) case final problem?) throw AppException(FailureKind.validation, problem);
    if (provider.validateRegion(region) case final problem?) throw AppException(FailureKind.validation, problem);
  }

  Future<LocalProcessResult> _run(
    CloudProvider provider,
    List<String> args, {
    required Duration timeout,
    required String scope,
    CancellationToken? cancel,
  }) async {
    final result = await runner.run(
      _path(provider),
      args,
      environment: locator.environmentFor(provider.tool),
      timeout: timeout,
      cancel: cancel,
      maxOutputBytes: maxOutput,
    );
    if (!result.ok) {
      final why = CloudParsers.errorSummary(result.stderr);
      throw AppException(
        FailureKind.authentication,
        why.isEmpty
            ? '${provider.tool.program} failed (exit code ${result.exitCode}).'
            : '${provider.tool.program} failed: $why',
        hint: 'If you are not signed in, run this yourself in a terminal: ${provider.loginCommand(scope)}',
      );
    }
    if (result.stdoutTruncated) {
      throw AppException(
        FailureKind.validation,
        '${provider.tool.program} printed more than 16 MiB; nothing was read.',
      );
    }
    return result;
  }

  /// Who [provider]'s tool is signed in as.
  Future<CloudAccount> account(
    CloudProvider provider, {
    String scope = '',
    String region = '',
    CancellationToken? cancel,
  }) async {
    _check(provider, scope, region);
    final r = await _run(
      provider,
      provider.identityArguments(scope: scope, region: region),
      timeout: identityTimeout,
      scope: scope,
      cancel: cancel,
    );
    final out = r.stdout;
    return Isolate.run(() => CloudParsers.account(provider, out));
  }

  /// The servers [provider]'s tool lists.
  Future<CloudListing> list(
    CloudProvider provider, {
    String scope = '',
    String region = '',
    CancellationToken? cancel,
  }) async {
    _check(provider, scope, region);
    final r = await _run(
      provider,
      provider.listArguments(scope: scope, region: region),
      timeout: listTimeout,
      scope: scope,
      cancel: cancel,
    );
    final out = r.stdout;
    final listing = await Isolate.run(() => CloudParsers.servers(provider, out));
    _log.event('Cloud servers listed', {
      'provider': provider.id,
      'servers': listing.servers.length,
      'skipped': listing.skipped,
    });
    return listing;
  }

  String _userFor(CloudServer s, CloudImportOptions o) {
    final typed = o.username.trim();
    if (typed.isNotEmpty) return typed;
    if (s.defaultUser case final u?) return u;
    if (defaultUsername.trim().isNotEmpty) return defaultUsername.trim();
    return switch (s.provider) {
      CloudProvider.aws => 'ec2-user',
      CloudProvider.digitalOcean => 'root',
      CloudProvider.azure => 'azureuser',
    };
  }

  static final _user = RegExp(r'^[A-Za-z0-9._][A-Za-z0-9._@-]{0,63}$');

  /// What is wrong with [options], or null.
  static String? validate(CloudImportOptions options) {
    final u = options.username.trim();
    if (u.isNotEmpty && !_user.hasMatch(u)) return 'The user name can have letters, digits, ".", "_", "-" and "@".';
    if (options.login == CloudLogin.key && options.keyId == null) return 'Choose the SSH key to sign in with.';
    if (options.groupName.trim().length > 100) return 'The group name is too long.';
    return null;
  }

  /// Saves the ticked rows: new servers become connections in the group,
  /// changed addresses are updated. Nothing is deleted, and nothing is
  /// written to the cloud.
  Future<CloudImportResult> apply(
    CloudProvider provider,
    List<CloudPlanRow> rows,
    CloudImportOptions options, {
    required String scope,
    required String region,
  }) async {
    if (validate(options) case final problem?) throw AppException(FailureKind.validation, problem);
    final now = DateTime.now();
    final toCreate = rows.where((r) => r.status == CloudRowStatus.newServer && r.server != null).toList();
    final toUpdate = rows.where((r) => r.status == CloudRowStatus.addressChanged && r.existing != null).toList();
    String? groupId;
    if (toCreate.isNotEmpty && options.groupName.trim().isNotEmpty) {
      final name = options.groupName.trim();
      final all = await groups.getAll();
      final existing = all.where((g) => g.parentId == null && g.name == name).firstOrNull;
      groupId = existing?.id;
      if (groupId == null) {
        groupId = _uuid.v4();
        await groups.upsert(ConnectionGroup(id: groupId, name: name, sortOrder: all.length));
      }
    }
    var created = 0;
    for (final row in toCreate) {
      final s = row.server!;
      final address = row.address ?? s.addressFor(options.addressChoice);
      if (address == null) continue;
      await connections.upsert(
        ConnectionProfile(
          id: _uuid.v4(),
          name: s.name,
          host: address,
          username: _userFor(s, options),
          groupId: groupId,
          tags: [provider.id],
          authMethod: switch (options.login) {
            CloudLogin.password => AuthMethod.password,
            CloudLogin.key => AuthMethod.publicKey,
            CloudLogin.agent => AuthMethod.agent,
          },
          keyId: options.login == CloudLogin.key ? options.keyId : null,
          description: '${provider.label} ${provider.serversLabel.toLowerCase()} ${s.displayId}',
          metadata: {
            CloudMetadata.provider: provider.id,
            CloudMetadata.id: s.id,
            if (s.region.isNotEmpty) CloudMetadata.region: s.region,
            CloudMetadata.source: CloudMetadata.sourceOf(provider, scope, region),
          },
          createdAt: now,
          updatedAt: now,
        ),
      );
      created++;
    }
    var updated = 0;
    for (final row in toUpdate) {
      final address = row.address;
      if (address == null) continue;
      final current = await connections.getById(row.existing!.id);
      if (current == null) continue;
      await connections.upsert(current.copyWith(host: address, updatedAt: now));
      updated++;
    }
    await activity?.record(
      ActivityCategory.configuration,
      'cloud_import',
      outcome: ActivityOutcome.success,
      summary:
          'Imported ${plural(created, 'server')} from ${provider.label}'
          '${updated > 0 ? ' and updated ${plural(updated, 'address', 'addresses')}' : ''}',
      details: {'provider': provider.id, 'created': created, 'updated': updated},
    );
    return CloudImportResult(created: created, updated: updated, groupId: groupId);
  }
}
