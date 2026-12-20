import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dartssh2/dartssh2.dart';

import '../../core/errors/app_exception.dart';

/// Minimal client for the OpenSSH agent protocol
/// (draft-miller-ssh-agent): list identities and sign challenges.
///
/// Transports:
/// * Linux/macOS: the Unix domain socket named by `SSH_AUTH_SOCK`.
/// * Windows: the OpenSSH for Windows named pipe
///   `\\.\pipe\openssh-ssh-agent`, opened as a file. Pageant is not
///   supported.
///
/// The private keys never leave the agent; only signatures are returned.
class SshAgentClient {
  SshAgentClient({String? socketPath}) : _socketPath = socketPath ?? defaultSocketPath();

  final String? _socketPath;

  static const _requestIdentities = 11;
  static const _identitiesAnswer = 12;
  static const _signRequest = 13;
  static const _signResponse = 14;
  static const _failure = 5;
  static const _flagRsaSha256 = 2;

  static const windowsPipe = r'\\.\pipe\openssh-ssh-agent';

  static String? defaultSocketPath() {
    if (Platform.isWindows) return windowsPipe;
    final sock = Platform.environment['SSH_AUTH_SOCK'];
    return (sock == null || sock.isEmpty) ? null : sock;
  }

  bool get isConfigured => _socketPath != null;

  Future<List<SSHIdentity>> identities() async {
    final reply = await _transact(Uint8List.fromList([_requestIdentities]));
    if (reply.isEmpty || reply[0] != _identitiesAnswer) {
      throw AppException(FailureKind.authentication, 'The SSH agent refused to list identities.');
    }
    final r = _Reader(reply, 1);
    final count = r.uint32();
    final result = <SSHIdentity>[];
    for (var i = 0; i < count; i++) {
      final blob = r.string();
      final comment = utf8.decode(r.string(), allowMalformed: true);
      final keyType = SSHHostKey.getType(blob);
      final isRsa = keyType == 'ssh-rsa';
      result.add(
        SSHIdentity.custom(
          type: isRsa ? 'rsa-sha2-256' : keyType,
          publicKey: SSHRawHostKey(blob),
          comment: comment,
          shouldProbe: true,
          signer: (data) => _sign(blob, data, isRsa ? _flagRsaSha256 : 0),
        ),
      );
    }
    return result;
  }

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
        'The SSH agent declined to sign (key locked or confirmation denied).',
      );
    }
    if (reply[0] != _signResponse) {
      throw AppException(FailureKind.authentication, 'Unexpected SSH agent response.');
    }
    return SSHRawSignature(_Reader(reply, 1).string());
  }

  Future<Uint8List> _transact(Uint8List message) async {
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
      if (Platform.isWindows) return await _transactPipe(path, framed.toBytes());
      return await _transactSocket(path, framed.toBytes());
    } on AppException {
      rethrow;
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
      await for (final chunk in socket.timeout(const Duration(seconds: 60))) {
        buffer.add(chunk);
        if (expected == null && buffer.length >= 4) {
          expected = ByteData.sublistView(buffer.toBytes()).getUint32(0) + 4;
        }
        if (expected != null && buffer.length >= expected) break;
      }
      final bytes = buffer.toBytes();
      if (bytes.length < 4) throw StateError('agent closed the connection');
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
