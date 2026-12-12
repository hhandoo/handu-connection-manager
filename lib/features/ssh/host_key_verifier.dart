import 'package:logging/logging.dart';
import 'package:uuid/uuid.dart';

import '../../core/logging/app_logger.dart';
import '../../domain/entities/app_settings.dart';
import '../../domain/entities/known_host.dart';
import '../../domain/interfaces/repositories.dart';
import '../../domain/services/known_hosts.dart';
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
/// * unknown host / new key type → reject under the strict policy,
///   otherwise ask; only "trust" persists the key.
/// * changed key → always ask with a prominent warning; "trust" replaces
///   the old key(s) of that type.
class HostKeyVerifier {
  HostKeyVerifier(this._repository, this._policy);

  final KnownHostRepository _repository;
  final HostKeyPolicy Function() _policy;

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

    switch (check.status) {
      case HostKeyStatus.trusted:
        for (final e in check.matching) {
          await _repository.touch(e.id, DateTime.now());
        }
        return (true, null);
      case HostKeyStatus.revoked:
        _log.warn('Rejected revoked host key', context: ctx);
        return (
          false,
          const HostKeyRejection(HostKeyStatus.revoked, 'The server presented a host key that is marked as revoked.'),
        );
      case HostKeyStatus.unknown:
      case HostKeyStatus.newKeyType:
        if (_policy() == HostKeyPolicy.strict) {
          _log.warn('Rejected unknown host key (strict policy)', context: ctx);
          return (
            false,
            HostKeyRejection(
              check.status,
              'The host key for ${KnownHostsMatcher.canonicalName(host, port)} is not in Known Hosts and the strict host key policy is enabled.',
            ),
          );
        }
      case HostKeyStatus.changed:
        _log.warn('Host key CHANGED', context: ctx);
    }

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
        return (true, null);
      case HostKeyDecision.trust:
        if (check.status == HostKeyStatus.changed) {
          for (final old in check.conflicting) {
            await _repository.delete(old.id);
          }
        }
        await _repository.add(
          KnownHost(
            id: const Uuid().v4(),
            hostPattern: KnownHostsMatcher.canonicalName(host, port),
            keyType: keyType,
            fingerprint: fingerprint,
            createdAt: DateTime.now(),
            lastSeenAt: DateTime.now(),
          ),
        );
        _log.event(check.status == HostKeyStatus.changed ? 'Changed host key replaced' : 'Host key trusted', ctx);
        return (true, null);
    }
  }
}
