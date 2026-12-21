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

/// The answer to "may the server use this key?" for a forwarded agent.
enum AgentUseDecision {
  /// Refuse this request.
  deny,

  /// Allow this one signature.
  allowOnce,

  /// Allow this key for the rest of this connection.
  allowForConnection,
}

/// A server asks to use a key in this computer's agent through agent
/// forwarding.
class AgentUseRequest {
  const AgentUseRequest({required this.server, required this.keyComment, required this.fingerprint});

  /// The connection's name (or address) as the user knows it.
  final String server;

  /// The key's comment in the agent; may be empty.
  final String keyComment;

  /// `SHA256:` fingerprint of the key.
  final String fingerprint;

  /// The key as shown in a prompt: its comment, or its fingerprint.
  String get keyDisplay => keyComment.isEmpty ? fingerprint : keyComment;
}

/// A signature with a FIDO2 security key is waiting for a touch.
class SecurityKeyRequest {
  const SecurityKeyRequest({required this.server, required this.keyComment, required this.fingerprint});

  /// The server the signature is for.
  final String server;
  final String keyComment;
  final String fingerprint;
}

/// Everything the SSH layer needs to ask the user. The UI implements this
/// with dialogs; tests implement it with scripted answers. Returning null
/// means the user cancelled.
abstract interface class SshInteraction {
  Future<HostKeyDecision> confirmHostKey(HostKeyPromptRequest request);

  Future<SecretAnswer?> requestPassword(PromptTarget target, {bool retry = false});

  Future<SecretAnswer?> requestPassphrase(String keyLabel, {bool retry = false});

  Future<List<String>?> keyboardInteractive(PromptTarget target, SSHUserInfoRequest request);

  /// Asks whether a server with agent forwarding in "Ask" mode may use a
  /// key. Anything but an answer (a closed window) must mean [AgentUseDecision.deny].
  Future<AgentUseDecision> confirmAgentUse(AgentUseRequest request);

  /// Shows "Touch your security key" while the agent waits for one. Returns
  /// the function that takes the notice away again; it is called exactly
  /// once, whether the signature arrived or failed.
  void Function() securityKeyPresence(SecurityKeyRequest request);
}
