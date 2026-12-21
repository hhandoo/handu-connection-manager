import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:logging/logging.dart';

import '../../core/logging/app_logger.dart';
import '../../domain/entities/connection_settings.dart';
import '../../domain/services/ssh_key_codec.dart';
import 'ssh_agent_client.dart';
import 'ssh_interaction.dart';

final _log = Logger('ssh.agent.forward');

/// Serves a server's forwarded-agent channel from this computer's agent.
///
/// Only listing keys, signing and the `query` extension pass. Everything
/// else (adding, removing or locking keys, other extensions) gets
/// SSH_AGENT_FAILURE, so the server can use the keys but never change the
/// agent. In [AgentForwarding.ask] mode each key is confirmed through
/// [SshInteraction.confirmAgentUse] before its first signature.
///
/// One handler per connection: "Allow for this connection" lasts as long
/// as it does.
class ForwardedAgentHandler implements SSHAgentHandler {
  ForwardedAgentHandler({
    required this._agent,
    required this.mode,
    required this._interaction,
    required this.server,
    this.onSignature,
  });

  final SshAgentClient _agent;
  final SshInteraction _interaction;
  final AgentForwarding mode;

  /// The connection's name, for prompts.
  final String server;

  /// Called for each signature the server asked for: the key's fingerprint
  /// and whether it was allowed. For the activity log; never given the data
  /// that was signed.
  final void Function(String fingerprint, {required bool allowed})? onSignature;

  /// Fingerprints allowed for the rest of the connection.
  final _allowed = <String>{};

  static const _failureCode = 5;
  static const _requestIdentities = 11;
  static const _signRequest = 13;
  static const _extension = 27;

  static Uint8List get _failure => Uint8List.fromList([_failureCode]);

  @override
  Future<Uint8List> handleRequest(Uint8List request) async {
    if (mode == AgentForwarding.off || request.isEmpty) return _failure;
    try {
      switch (request[0]) {
        case _requestIdentities:
          return await _agent.forwardRaw(request);
        case _signRequest:
          return await _sign(request);
        case _extension:
          final name = _readString(request, 1);
          if (name == null || String.fromCharCodes(name) != 'query') return _failure;
          return await _agent.forwardRaw(request);
        default:
          _log.event('Refused a forwarded agent request', {'type': request[0]});
          return _failure;
      }
    } on Object catch (e) {
      _log.warn('Forwarded agent request failed', error: e);
      return _failure;
    }
  }

  Future<Uint8List> _sign(Uint8List request) async {
    final blob = _readString(request, 1);
    if (blob == null) return _failure;
    final key = SshAgentKey(blob, '');
    final fingerprint = key.fingerprint;
    if (mode == AgentForwarding.ask && !_allowed.contains(fingerprint)) {
      final decision = await _interaction.confirmAgentUse(
        AgentUseRequest(server: server, keyComment: await _comment(blob), fingerprint: fingerprint),
      );
      switch (decision) {
        case AgentUseDecision.deny:
          _log.event('Forwarded signature denied', {'key': fingerprint});
          onSignature?.call(fingerprint, allowed: false);
          return _failure;
        case AgentUseDecision.allowOnce:
          break;
        case AgentUseDecision.allowForConnection:
          _allowed.add(fingerprint);
      }
    }
    _log.event('Forwarded signature', {'key': fingerprint});
    onSignature?.call(fingerprint, allowed: true);
    if (!key.isSecurityKey) return _agent.forwardRaw(request);
    final dismiss = _interaction.securityKeyPresence(
      SecurityKeyRequest(server: server, keyComment: await _comment(blob), fingerprint: fingerprint),
    );
    try {
      return await _agent.forwardRaw(request);
    } finally {
      dismiss();
    }
  }

  /// The agent's comment for [blob], for prompts; empty if unknown.
  Future<String> _comment(Uint8List blob) async {
    try {
      final keys = await _agent.keys();
      final fp = SshKeyCodec.fingerprintOfBlob(blob);
      return keys.where((k) => SshKeyCodec.fingerprintOfBlob(k.blob) == fp).firstOrNull?.comment ?? '';
    } on Object {
      return '';
    }
  }

  /// The SSH string at [offset], or null if the message is too short.
  static Uint8List? _readString(Uint8List data, int offset) {
    if (data.length < offset + 4) return null;
    final len = ByteData.sublistView(data, offset, offset + 4).getUint32(0);
    if (data.length < offset + 4 + len) return null;
    return Uint8List.sublistView(data, offset + 4, offset + 4 + len);
  }
}
