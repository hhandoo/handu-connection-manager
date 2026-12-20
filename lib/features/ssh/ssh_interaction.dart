import 'package:dartssh2/dartssh2.dart';

import '../../domain/entities/known_host.dart';
import '../../domain/services/known_hosts.dart';

enum HostKeyDecision {
  /// Abort the connection.
  reject,

  /// Continue this once without saving the key.
  acceptOnce,

  /// Save the key as trusted (replacing a changed key) and continue.
  trust,
}

class HostKeyPromptRequest {
  const HostKeyPromptRequest({
    required this.host,
    required this.port,
    required this.keyType,
    required this.fingerprint,
    required this.status,
    this.previous = const [],
  });

  final String host;
  final int port;
  final String keyType;
  final String fingerprint;

  /// unknown, newKeyType or changed.
  final HostKeyStatus status;

  /// Previously trusted keys for this host (for "changed" and "new type").
  final List<KnownHost> previous;
}

class PromptTarget {
  const PromptTarget({required this.host, required this.port, required this.username, this.label, this.savedPassword});
  final String host;
  final int port;
  final String username;
  final String? label;

  /// The name of the saved password that "save" would change, when this
  /// server already has one. Other servers may use it too.
  final String? savedPassword;

  String get display => label ?? '$username@$host${port == 22 ? '' : ':$port'}';
}

class SecretAnswer {
  const SecretAnswer(this.value, {this.remember = false});
  final String value;

  /// Store in the OS credential store for next time.
  final bool remember;
}

/// Everything the SSH layer needs to ask the user. The UI implements this
/// with dialogs; tests implement it with scripted answers. Returning null
/// means the user cancelled.
abstract interface class SshInteraction {
  Future<HostKeyDecision> confirmHostKey(HostKeyPromptRequest request);

  Future<SecretAnswer?> requestPassword(PromptTarget target, {bool retry = false});

  Future<SecretAnswer?> requestPassphrase(String keyLabel, {bool retry = false});

  Future<List<String>?> keyboardInteractive(PromptTarget target, SSHUserInfoRequest request);
}
