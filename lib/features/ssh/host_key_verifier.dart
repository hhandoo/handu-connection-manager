import 'package:logging/logging.dart';
import 'package:uuid/uuid.dart';

import '../../core/logging/app_logger.dart';
import '../../domain/entities/activity_event.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/known_host.dart';
import '../../domain/interfaces/repositories.dart';
import '../../domain/services/known_hosts.dart';
import '../activity/activity_recorder.dart';
import 'ssh_interaction.dart';

final _log = Logger('hostkeys');

/// Why a host key was not accepted, so the connector can report it.
class HostKeyRejection {
  const HostKeyRejection(this.status, this.message);
  final HostKeyStatus status;
  final String message;
}

/// Decides whether to trust a server's host key.
///
/// Policy (never relaxed silently):
/// * trusted entry → accept, update "last seen".
/// * revoked key → reject, no prompt.
/// * a host name that is not a plain name or address (pattern characters
///   such as `*` or `,`) → reject unless trusted: its key could not be
///   stored as an entry for that host alone.
/// * unknown host → reject under the strict policy, otherwise ask; only
///   "trust" persists the key.
/// * new key type, changed key → reject under the strict policy (the key is
///   replaced on the Known Hosts page), otherwise ask with a prominent
///   warning. "trust" stores the new key; for a changed key it replaces the
///   old key(s) of that type for this host only.
class HostKeyVerifier {
  HostKeyVerifier(this._repository, this._policy, {this.activity});

  final KnownHostRepository _repository;
  final HostKeyPolicy Function() _policy;

  /// Records every decision other than a match with a trusted key.
  final ActivityRecorder? activity;

  Future<void> _record(
    String action,
    ActivityOutcome outcome,
    String summary,
    String name,
    String keyType,
    String fp,
  ) =>
      activity?.record(
        ActivityCategory.security,
        action,
        outcome: outcome,
        summary: summary,
        target: name,
        details: {'keyType': keyType, 'fingerprint': fp},
      ) ??
      Future.value();

  /// Key types trusted for [host]:[port], which the client asks the server
  /// for first, as OpenSSH does. Without this the server would present its
  /// preferred type, which can be one that is not trusted yet.
  Future<Set<String>> trustedKeyTypes(String host, int port) async =>
      KnownHostsMatcher.trustedKeyTypes(await _repository.getAll(), host, port);

  Future<(bool, HostKeyRejection?)> verify({
    required String host,
    required int port,
    required String algorithm,
    required String fingerprint,
    required SshInteraction interaction,
  }) async {
    final store = await _repository.getAll();
    final keyType = KnownHostsMatcher.normalizeKeyType(algorithm);
    final check = KnownHostsMatcher.check(store, host, port, algorithm, fingerprint);
    final ctx = {'host': host, 'port': port, 'keyType': keyType, 'fingerprint': fingerprint};
    final name = KnownHostsMatcher.canonicalName(host, port);

    switch (check.status) {
      case HostKeyStatus.trusted:
        for (final e in check.matching) {
          await _repository.touch(e.id, DateTime.now());
        }
        return (true, null);
      case HostKeyStatus.revoked:
        _log.warn('Rejected revoked host key', context: ctx);
        await _record(
          'host_key_revoked',
          ActivityOutcome.failure,
          'Refused $name: it presented a revoked host key',
          name,
          keyType,
          fingerprint,
        );
        return (
          false,
          const HostKeyRejection(HostKeyStatus.revoked, 'The server presented a host key that is marked as revoked.'),
        );
      case HostKeyStatus.unknown:
      case HostKeyStatus.newKeyType:
      case HostKeyStatus.changed:
        break;
    }

    if (!KnownHostsMatcher.isLiteralHost(host)) {
      _log.warn('Rejected host key for a host name with pattern characters', context: ctx);
      await _record(
        'host_key_rejected',
        ActivityOutcome.failure,
        'Refused $name: the host name has characters a host name cannot have',
        name,
        keyType,
        fingerprint,
      );
      return (
        false,
        HostKeyRejection(
          check.status,
          'The host name "$host" has characters a host name cannot have, so its key cannot be checked.',
        ),
      );
    }

    if (_policy() == HostKeyPolicy.strict) {
      final changed = check.status == HostKeyStatus.changed;
      _log.warn(
        changed ? 'Rejected changed host key (strict policy)' : 'Rejected unknown host key (strict policy)',
        context: ctx,
      );
      await _record(
        changed ? 'host_key_changed' : 'host_key_unknown',
        ActivityOutcome.failure,
        changed
            ? 'Refused $name: its host key has changed (strict policy)'
            : 'Refused $name: its host key is not in Known Hosts (strict policy)',
        name,
        keyType,
        fingerprint,
      );
      return (
        false,
        HostKeyRejection(
          check.status,
          changed
              ? 'The host key for $name has changed and the strict host key policy is enabled. '
                    'If you expected this, replace the key on the Known Hosts page.'
              : 'The host key for $name is not in Known Hosts and the strict host key policy is enabled.',
        ),
      );
    }
    if (check.status == HostKeyStatus.changed) _log.warn('Host key CHANGED', context: ctx);
    if (check.status == HostKeyStatus.newKeyType) _log.warn('Host key of a type not trusted before', context: ctx);

    final decision = await interaction.confirmHostKey(
      HostKeyPromptRequest(
        host: host,
        port: port,
        keyType: keyType,
        fingerprint: fingerprint,
        status: check.status,
        previous: check.status == HostKeyStatus.changed ? check.conflicting : check.matching,
      ),
    );

    switch (decision) {
      case HostKeyDecision.reject:
        await _record(
          'host_key_rejected',
          ActivityOutcome.cancelled,
          check.status == HostKeyStatus.changed
              ? 'Refused the changed host key of $name'
              : 'Did not trust the host key of $name',
          name,
          keyType,
          fingerprint,
        );
        return (
          false,
          HostKeyRejection(
            check.status,
            check.status == HostKeyStatus.changed
                ? 'Connection aborted: the host key has changed since it was trusted.'
                : 'Connection aborted: the host key was not trusted.',
          ),
        );
      case HostKeyDecision.acceptOnce:
        _log.event('Host key accepted once', ctx);
        await _record(
          'host_key_accepted_once',
          ActivityOutcome.info,
          check.status == HostKeyStatus.changed
              ? 'Accepted the changed host key of $name once'
              : 'Accepted the host key of $name once',
          name,
          keyType,
          fingerprint,
        );
        return (true, null);
      case HostKeyDecision.trust:
        if (check.status == HostKeyStatus.changed) await _retire(check.conflicting, name);
        await _repository.add(
          KnownHost(
            id: const Uuid().v4(),
            hostPattern: name,
            keyType: keyType,
            fingerprint: fingerprint,
            createdAt: DateTime.now(),
            lastSeenAt: DateTime.now(),
          ),
        );
        _log.event(check.status == HostKeyStatus.changed ? 'Changed host key replaced' : 'Host key trusted', ctx);
        await _record(
          check.status == HostKeyStatus.changed ? 'host_key_replaced' : 'host_key_trusted',
          ActivityOutcome.success,
          check.status == HostKeyStatus.changed
              ? 'Replaced the trusted host key of $name with the new key'
              : 'Trusted the host key of $name',
          name,
          keyType,
          fingerprint,
        );
        return (true, null);
    }
  }

  /// Stops [old] entries from vouching for the host [name] once its new key
  /// is trusted. An entry for this host alone is deleted. One that also
  /// covers other hosts (a list, a wildcard, an imported line) is kept for
  /// them, with `!name` added so it no longer matches this host.
  Future<void> _retire(List<KnownHost> old, String name) async {
    for (final e in old) {
      if (KnownHostsMatcher.isExactPattern(e.hostPattern, name)) {
        await _repository.delete(e.id);
      } else {
        await _repository.add(
          KnownHost(
            id: e.id,
            hostPattern: '${e.hostPattern},!$name',
            keyType: e.keyType,
            fingerprint: e.fingerprint,
            publicKeyBase64: e.publicKeyBase64,
            comment: e.comment,
            source: e.source,
            revoked: e.revoked,
            createdAt: e.createdAt,
            lastSeenAt: e.lastSeenAt,
          ),
        );
      }
    }
  }
}
