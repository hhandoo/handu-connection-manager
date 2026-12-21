import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';

import '../../core/errors/app_exception.dart';
import '../../domain/services/ssh_certificate.dart';
import '../../domain/services/ssh_key_codec.dart';

/// Sends one framed agent request (length prefix included) and returns the
/// reply without its length prefix. Replaced in tests.
typedef AgentTransport = Future<Uint8List> Function(Uint8List framedRequest);

/// Which hash the agent signs RSA keys with. SHA-1 (`ssh-rsa`) is never
/// asked for: OpenSSH 8.8 and later refuse it by default.
enum AgentRsaHash {
  sha256('rsa-sha2-256', 2),
  sha512('rsa-sha2-512', 4);

  const AgentRsaHash(this.algorithm, this.flag);

  /// The signature algorithm name.
  final String algorithm;

  /// SSH_AGENT_RSA_SHA2_256 or SSH_AGENT_RSA_SHA2_512.
  final int flag;
}

/// One key the agent holds, as it listed it.
class SshAgentKey {
  SshAgentKey(this.blob, this.comment) : type = SSHHostKey.getType(blob), certificate = _certificate(blob);

  static SshCertificate? _certificate(Uint8List blob) {
    if (!SshCertificate.isCertificateType(SSHHostKey.getType(blob))) return null;
    try {
      return SshCertificate.parseBlob(blob, allowHost: true);
    } on FormatException {
      return null;
    }
  }

  /// The public key, or certificate, blob.
  final Uint8List blob;
  final String comment;

  /// The blob's type, e.g. `ssh-ed25519` or `ssh-rsa-cert-v01@openssh.com`.
  final String type;

  /// Set when this entry is a certificate the agent holds next to its key.
  final SshCertificate? certificate;

  bool get isCertificate => certificate != null;

  /// The plain key type, the certified key's for a certificate.
  String get keyType => certificate?.keyType ?? type;

  bool get isRsa => keyType == 'ssh-rsa';

  /// FIDO2 security-key types (`sk-*`): signing waits for a touch.
  bool get isSecurityKey => keyType.startsWith('sk-');

  /// `SHA256:` fingerprint of the key. A certificate gives its certified
  /// key's, so filtering by a key's fingerprint keeps its certificate too.
  String get fingerprint => certificate?.publicKeyFingerprint ?? SshKeyCodec.fingerprintOfBlob(blob);

  /// The algorithm to authenticate with: RSA keys and RSA certificates use
  /// [hash], never SHA-1.
  String algorithm(AgentRsaHash hash) {
    if (!isRsa) return type;
    return isCertificate ? '${hash.algorithm}-cert-v01@openssh.com' : hash.algorithm;
  }
}

/// Wraps an agent signature, e.g. to show "Touch your security key" while
/// the agent waits for one, or to pause a connect timeout.
typedef AgentSignWrapper = Future<SSHSignature> Function(SshAgentKey key, Future<SSHSignature> Function() sign);

/// Minimal client for the OpenSSH agent protocol
/// (draft-miller-ssh-agent): list identities and sign challenges, and pass
/// a forwarded agent's requests through ([forwardRaw]).
///
/// Transports:
/// * Linux/macOS: the Unix domain socket named by `SSH_AUTH_SOCK`.
/// * Windows: the OpenSSH for Windows named pipe
///   `\\.\pipe\openssh-ssh-agent`, opened as a file. Pageant is not
///   supported. Requests to the pipe go one at a time: each blocks an I/O
///   thread while it reads.
///
/// The private keys never leave the agent; only signatures are returned.
class SshAgentClient {
  SshAgentClient({
    String? socketPath,
    AgentTransport? transport,
    bool? serialise,
    this.requestTimeout = const Duration(seconds: 60),
  }) : _socketPath = transport != null ? (socketPath ?? 'test') : (socketPath ?? defaultSocketPath()),
       _transport = transport,
       _serialise = serialise ?? Platform.isWindows;

  final String? _socketPath;
  final AgentTransport? _transport;
  final bool _serialise;

  /// The longest one request may take, a security-key touch included.
  final Duration requestTimeout;

  /// The end of the queue of pipe requests, when they are serialised.
  Future<void> _queue = Future.value();

  static const _requestIdentities = 11;
  static const _identitiesAnswer = 12;
  static const _signRequest = 13;
  static const _signResponse = 14;
  static const _failure = 5;

  static const windowsPipe = r'\\.\pipe\openssh-ssh-agent';

  static String? defaultSocketPath() {
    if (Platform.isWindows) return windowsPipe;
    final sock = Platform.environment['SSH_AUTH_SOCK'];
    return (sock == null || sock.isEmpty) ? null : sock;
  }

  bool get isConfigured => _socketPath != null;

  /// The keys and certificates the agent holds, in its order.
  Future<List<SshAgentKey>> keys() async {
    final reply = await _transact(Uint8List.fromList([_requestIdentities]));
    if (reply.isEmpty || reply[0] != _identitiesAnswer) {
      throw AppException(FailureKind.authentication, 'The SSH agent refused to list identities.');
    }
    final r = _Reader(reply, 1);
    final count = r.uint32();
    final result = <SshAgentKey>[];
    for (var i = 0; i < count; i++) {
      final blob = r.string();
      final comment = utf8.decode(r.string(), allowMalformed: true);
      result.add(SshAgentKey(blob, comment));
    }
    return result;
  }

  /// The agent's keys as identities to log in with.
  ///
  /// * [fingerprint]: offer only the key with this `SHA256:` fingerprint and
  ///   its certificates. None found is an error, not a quiet fall back to
  ///   every key.
  /// * Certificates come first, so a server that trusts the CA logs in on
  ///   the first try and fewer attempts count against its MaxAuthTries.
  /// * [aroundSign] runs around each signature.
  Future<List<SSHIdentity>> identities({
    String? fingerprint,
    AgentSignWrapper? aroundSign,
    AgentRsaHash rsaHash = AgentRsaHash.sha256,
  }) async {
    var listed = await keys();
    if (fingerprint != null && fingerprint.isNotEmpty) {
      listed = listed.where((k) => k.fingerprint == fingerprint).toList();
      if (listed.isEmpty) {
        throw AppException(
          FailureKind.authentication,
          'The SSH agent does not hold the key $fingerprint.',
          hint: 'Add the key to the agent with ssh-add (for a security key, plug it in first).',
        );
      }
    }
    final ordered = [...listed.where((k) => k.isCertificate), ...listed.where((k) => !k.isCertificate)];
    return [for (final key in ordered) identityFor(key, aroundSign: aroundSign, rsaHash: rsaHash)];
  }

  /// One agent key as an identity.
  SSHIdentity identityFor(SshAgentKey key, {AgentSignWrapper? aroundSign, AgentRsaHash rsaHash = AgentRsaHash.sha256}) {
    Future<SSHSignature> sign(Uint8List data) => _sign(key.blob, data, key.isRsa ? rsaHash.flag : 0);
    return SSHIdentity.custom(
      type: key.algorithm(rsaHash),
      publicKey: SSHRawHostKey(key.blob),
      comment: key.comment,
      shouldProbe: true,
      signer: (data) => aroundSign == null ? sign(data) : aroundSign(key, () => sign(data)),
    );
  }

  /// Sends a request from a forwarded agent channel unchanged and returns
  /// the agent's reply, both without the length prefix. Which requests may
  /// pass is the caller's decision.
  Future<Uint8List> forwardRaw(Uint8List request) => _transact(request);

  Future<SSHSignature> _sign(Uint8List blob, Uint8List data, int flags) async {
    final w = BytesBuilder()
      ..addByte(_signRequest)
      ..add(_str(blob))
      ..add(_str(data))
      ..add(_u32(flags));
    final reply = await _transact(w.toBytes());
    if (reply.isEmpty || reply[0] == _failure) {
      throw AppException(
        FailureKind.authentication,
        'The SSH agent declined to sign (key locked, confirmation denied or security key not touched).',
      );
    }
    if (reply[0] != _signResponse) {
      throw AppException(FailureKind.authentication, 'Unexpected SSH agent response.');
    }
    return SSHRawSignature(_Reader(reply, 1).string());
  }

  Future<Uint8List> _transact(Uint8List message) {
    if (!_serialise) return _transactNow(message);
    final result = Completer<Uint8List>();
    _queue = _queue.then((_) async {
      try {
        result.complete(await _transactNow(message));
      } on Object catch (e, st) {
        result.completeError(e, st);
      }
    });
    return result.future;
  }

  Future<Uint8List> _transactNow(Uint8List message) async {
    final path = _socketPath;
    if (path == null) {
      throw AppException(
        FailureKind.authentication,
        'No SSH agent is running (SSH_AUTH_SOCK is not set).',
        hint: 'Start ssh-agent and add your key with ssh-add, or choose a different authentication method.',
      );
    }
    final framed = BytesBuilder()
      ..add(_u32(message.length))
      ..add(message);
    try {
      final transport = _transport;
      final Future<Uint8List> reply;
      if (transport != null) {
        reply = transport(framed.toBytes());
      } else if (Platform.isWindows) {
        reply = _transactPipe(path, framed.toBytes());
      } else {
        reply = _transactSocket(path, framed.toBytes());
      }
      // A pipe read cannot be cancelled, but the queue moves on.
      return await reply.timeout(requestTimeout);
    } on AppException {
      rethrow;
    } on TimeoutException catch (e) {
      throw AppException(
        FailureKind.timeout,
        'The SSH agent did not answer in time.',
        cause: e,
        hint: 'If it asked for a security key touch or a confirmation, answer it sooner.',
      );
    } on Object catch (e) {
      throw AppException(
        FailureKind.authentication,
        'Could not talk to the SSH agent: ${_describe(e)}',
        cause: e,
        hint: Platform.isWindows
            ? 'Start the "OpenSSH Authentication Agent" service in Windows Services and add your key with ssh-add.'
            : 'Check that ssh-agent is running and that SSH_AUTH_SOCK points to it, then add your key with ssh-add.',
      );
    }
  }

  /// The reason in plain words, without Dart's exception names.
  static String _describe(Object e) => switch (e) {
    StateError(:final message) => message,
    FileSystemException(:final osError, :final message) => osError?.message ?? message,
    _ => AppException.from(e).message,
  };

  Future<Uint8List> _transactSocket(String path, Uint8List request) async {
    final socket = await Socket.connect(
      InternetAddress(path, type: InternetAddressType.unix),
      0,
    ).timeout(const Duration(seconds: 5));
    try {
      socket.add(request);
      await socket.flush();
      final buffer = BytesBuilder(copy: false);
      int? expected;
      await for (final chunk in socket.timeout(requestTimeout)) {
        buffer.add(chunk);
        if (expected == null && buffer.length >= 4) {
          expected = ByteData.sublistView(buffer.toBytes()).getUint32(0) + 4;
        }
        if (expected != null && buffer.length >= expected) break;
      }
      final bytes = buffer.toBytes();
      if (bytes.length < 4 || expected == null || bytes.length < expected) {
        throw StateError('agent closed the connection');
      }
      return Uint8List.sublistView(bytes, 4, expected);
    } finally {
      socket.destroy();
    }
  }

  Future<Uint8List> _transactPipe(String path, Uint8List request) async {
    final file = await File(path).open(mode: FileMode.append);
    try {
      await file.writeFrom(request);
      final header = await file.read(4);
      if (header.length < 4) throw StateError('agent closed the pipe');
      final len = ByteData.sublistView(header).getUint32(0);
      final body = BytesBuilder(copy: false);
      while (body.length < len) {
        final chunk = await file.read(len - body.length);
        if (chunk.isEmpty) break;
        body.add(chunk);
      }
      return body.toBytes();
    } finally {
      await file.close();
    }
  }

  static Uint8List _u32(int v) => (ByteData(4)..setUint32(0, v)).buffer.asUint8List();
  static Uint8List _str(Uint8List v) =>
      (BytesBuilder()
            ..add(_u32(v.length))
            ..add(v))
          .toBytes();
}

class _Reader {
  _Reader(this._data, this._offset);
  final Uint8List _data;
  int _offset;

  int uint32() {
    final v = ByteData.sublistView(_data, _offset, _offset + 4).getUint32(0);
    _offset += 4;
    return v;
  }

  Uint8List string() {
    final len = uint32();
    final v = Uint8List.sublistView(_data, _offset, _offset + len);
    _offset += len;
    return Uint8List.fromList(v);
  }
}
