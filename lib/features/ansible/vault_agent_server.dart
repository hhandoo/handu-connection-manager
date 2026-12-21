import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';
import 'package:logging/logging.dart';
import 'package:path/path.dart' as p;
import 'package:pointycastle/export.dart' as pc;

import '../../core/errors/app_exception.dart';
import '../../core/logging/app_logger.dart';
import '../../core/security/private_files.dart';
import '../../domain/services/ssh_key_codec.dart';
import '../ssh/ssh_agent_client.dart';

final _log = Logger('vault_agent');

/// One key the server offers: a key pair from the credential store, with
/// its certificate when there is one.
class VaultAgentKey {
  VaultAgentKey(this.pair, {this.comment = '', Uint8List? certificate})
    : publicBlob = pair.toPublicKey().encode(),
      certificateBlob = certificate;

  final SSHKeyPair pair;
  final String comment;
  final Uint8List publicBlob;
  final Uint8List? certificateBlob;

  String get fingerprint => SshKeyCodec.fingerprintOfBlob(publicBlob);
}

/// Keys of the user's own agent that may be passed through, by fingerprint;
/// an empty set passes every key the agent lists.
class AgentPassThrough {
  const AgentPassThrough(this.client, {this.fingerprints = const {}});
  final SshAgentClient client;
  final Set<String> fingerprints;
}

/// A short-lived ssh-agent for one Ansible run.
///
/// - Listens on a Unix socket in a new 0700 directory; nobody else on the
///   computer can open it.
/// - Lists and signs with the selected keys only (and, when a host signs in
///   with the user's agent, passes those requests to it). It never adds,
///   removes, exports or locks keys: every other request gets FAILURE.
/// - RSA signs with SHA-256 or SHA-512, never SHA-1.
/// - Private keys stay in this process's memory; nothing is written to
///   disk. [close] removes the socket and its directory.
///
/// Linux and macOS only (Unix sockets); Ansible does not run on Windows.
class VaultAgentServer {
  VaultAgentServer._(this.directory, this.socketPath, this._server, this._keys, this._passThrough);

  final Directory directory;
  final String socketPath;
  final ServerSocket _server;
  final List<VaultAgentKey> _keys;
  final AgentPassThrough? _passThrough;
  final _clients = <Socket>{};
  final _passedBlobs = <String>{};
  int _signatures = 0;
  bool _closed = false;

  /// Signatures made so far; logged when the run ends.
  int get signatures => _signatures;

  static const _failure = 5;
  static const _requestIdentities = 11;
  static const _identitiesAnswer = 12;
  static const _signRequest = 13;
  static const _signResponse = 14;
  static const _maxMessage = 256 * 1024;

  /// Starts a server in a new private directory under [parent] (the
  /// system's temporary folder by default). The names are short: a Unix
  /// socket's path has a limit of about 100 bytes.
  static Future<VaultAgentServer> start(
    List<VaultAgentKey> keys, {
    AgentPassThrough? passThrough,
    Directory? parent,
  }) async {
    if (Platform.isWindows) {
      throw AppException(FailureKind.unsupported, 'The run agent needs Unix sockets, which Windows does not offer.');
    }
    final dir = await (parent ?? Directory.systemTemp).createTemp('agent-');
    await PrivateFiles.restrict([dir.path]);
    final path = p.join(dir.path, 's');
    final ServerSocket server;
    try {
      server = await ServerSocket.bind(InternetAddress(path, type: InternetAddressType.unix), 0);
    } on Object {
      await dir.delete(recursive: true);
      rethrow;
    }
    await PrivateFiles.restrict([path]);
    final agent = VaultAgentServer._(dir, path, server, List.unmodifiable(keys), passThrough);
    server.listen(agent._accept, onError: (Object e) => _log.warn('Agent socket error', error: e));
    _log.event('Run agent started', {'keys': keys.length, 'passThrough': passThrough != null});
    return agent;
  }

  void _accept(Socket socket) {
    if (_closed) {
      socket.destroy();
      return;
    }
    _clients.add(socket);
    final buffer = BytesBuilder();
    var busy = Future<void>.value();
    socket.listen(
      (data) {
        buffer.add(data);
        // Requests on one connection are answered in order.
        busy = busy.then((_) => _drain(socket, buffer));
      },
      onError: (Object _) => _drop(socket),
      onDone: () => _drop(socket),
      cancelOnError: true,
    );
  }

  void _drop(Socket s) {
    _clients.remove(s);
    s.destroy();
  }

  Future<void> _drain(Socket socket, BytesBuilder buffer) async {
    while (true) {
      final bytes = buffer.toBytes();
      if (bytes.length < 4) return;
      final len = ByteData.sublistView(bytes).getUint32(0);
      if (len == 0 || len > _maxMessage) {
        _drop(socket);
        return;
      }
      if (bytes.length < 4 + len) return;
      final message = Uint8List.sublistView(bytes, 4, 4 + len);
      final rest = Uint8List.sublistView(bytes, 4 + len);
      buffer.clear();
      buffer.add(rest);
      Uint8List reply;
      try {
        reply = await _answer(Uint8List.fromList(message));
      } on Object catch (e) {
        _log.warn('Agent request failed', error: e);
        reply = Uint8List.fromList([_failure]);
      }
      if (_closed || !_clients.contains(socket)) return;
      socket.add([..._u32(reply.length), ...reply]);
    }
  }

  Future<Uint8List> _answer(Uint8List message) async {
    switch (message[0]) {
      case _requestIdentities:
        return _identities();
      case _signRequest:
        return _sign(message);
      default:
        // Add, remove, lock, extensions: never.
        return Uint8List.fromList([_failure]);
    }
  }

  Future<Uint8List> _identities() async {
    final entries = <(Uint8List, String)>[
      for (final k in _keys) ...[(k.publicBlob, k.comment), if (k.certificateBlob case final cert?) (cert, k.comment)],
    ];
    final pass = _passThrough;
    if (pass != null) {
      try {
        for (final k in await pass.client.keys()) {
          if (pass.fingerprints.isNotEmpty && !pass.fingerprints.contains(k.fingerprint)) continue;
          if (entries.any((e) => _same(e.$1, k.blob))) continue;
          _passedBlobs.add(_hex(k.blob));
          entries.add((k.blob, k.comment));
        }
      } on Object catch (e) {
        _log.warn('Could not list the system agent\'s keys', error: e);
      }
    }
    final out = BytesBuilder()
      ..addByte(_identitiesAnswer)
      ..add(_u32(entries.length));
    for (final (blob, comment) in entries) {
      out
        ..add(_str(blob))
        ..add(_str(Uint8List.fromList(comment.codeUnits.where((c) => c < 128).toList())));
    }
    return out.toBytes();
  }

  Future<Uint8List> _sign(Uint8List message) async {
    final r = _Reader(message, 1);
    final blob = r.string();
    final data = r.string();
    final flags = r.remaining >= 4 ? r.uint32() : 0;
    for (final k in _keys) {
      if (_same(k.publicBlob, blob) || (k.certificateBlob != null && _same(k.certificateBlob!, blob))) {
        final signature = _signWith(k.pair, data, flags);
        if (signature == null) return Uint8List.fromList([_failure]);
        _signatures++;
        return (BytesBuilder()
              ..addByte(_signResponse)
              ..add(_str(signature)))
            .toBytes();
      }
    }
    final pass = _passThrough;
    if (pass != null && _passedBlobs.contains(_hex(blob))) {
      // The user's own agent would sign with SHA-1 for an RSA key when
      // neither SHA-2 flag is set: refused here as for the app's keys.
      if (_isRsa(blob) && flags & 6 == 0) return Uint8List.fromList([_failure]);
      final reply = await pass.client.forwardRaw(message);
      if (reply.isNotEmpty && reply[0] == _signResponse) _signatures++;
      return reply;
    }
    return Uint8List.fromList([_failure]);
  }

  /// Whether [blob] is an RSA key or RSA certificate.
  static bool _isRsa(Uint8List blob) {
    try {
      final type = String.fromCharCodes(_Reader(blob, 0).string());
      return type == 'ssh-rsa' || type == 'ssh-rsa-cert-v01@openssh.com';
    } on FormatException {
      return false;
    }
  }

  /// The encoded signature, or null when [flags] ask for SHA-1 RSA.
  static Uint8List? _signWith(SSHKeyPair pair, Uint8List data, int flags) {
    if (pair is OpenSSHRsaKeyPair) {
      if (flags & 4 != 0) {
        final signer = pc.RSASigner(pc.SHA512Digest(), '0609608648016503040203')
          ..init(true, pc.PrivateKeyParameter<pc.RSAPrivateKey>(pc.RSAPrivateKey(pair.n, pair.d, pair.p, pair.q)));
        // string "rsa-sha2-512", string signature (RFC 8332).
        return Uint8List.fromList([
          ..._str(Uint8List.fromList('rsa-sha2-512'.codeUnits)),
          ..._str(signer.generateSignature(data).bytes),
        ]);
      }
      if (flags & 2 != 0) return pair.sign(data).encode();
      return null;
    }
    return pair.sign(data).encode();
  }

  /// Stops listening, drops every connection and removes the socket's
  /// directory.
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    await _server.close();
    for (final c in _clients.toList()) {
      c.destroy();
    }
    _clients.clear();
    try {
      await directory.delete(recursive: true);
    } on Object catch (e) {
      _log.warn('Could not remove the run agent\'s folder', error: e);
    }
    _log.event('Run agent closed', {'signatures': _signatures});
  }

  static bool _same(Uint8List a, Uint8List b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  static String _hex(Uint8List b) => b.map((x) => x.toRadixString(16).padLeft(2, '0')).join();
  static Uint8List _u32(int v) => (ByteData(4)..setUint32(0, v)).buffer.asUint8List();
  static Uint8List _str(Uint8List v) => Uint8List.fromList([..._u32(v.length), ...v]);
}

class _Reader {
  _Reader(this._b, this._o);
  final Uint8List _b;
  int _o;

  int get remaining => _b.length - _o;

  int uint32() {
    if (remaining < 4) throw const FormatException('Truncated agent message');
    final v = ByteData.sublistView(_b, _o, _o + 4).getUint32(0);
    _o += 4;
    return v;
  }

  Uint8List string() {
    final n = uint32();
    if (n > remaining) throw const FormatException('Truncated agent message');
    final v = Uint8List.sublistView(_b, _o, _o + n);
    _o += n;
    return v;
  }
}
