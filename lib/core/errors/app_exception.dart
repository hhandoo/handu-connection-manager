import 'dart:async';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';

import '../security/redaction.dart';

/// Categories that drive user-facing messaging and retry behaviour.
enum FailureKind {
  network,
  timeout,
  authentication,
  hostKeyRejected,
  hostKeyChanged,

  /// A TLS certificate was not trusted (not verifiable and not pinned, or
  /// different from the pinned one).
  certificate,
  keyDecode,
  keyPassphrase,
  secureStorageUnavailable,
  notFound,
  validation,
  portInUse,
  sftp,
  cancelled,
  disconnected,
  unsupported,
  storage,

  /// Refused by a rule the user set, such as a server's execution policy.
  notAllowed,
  unknown,
}

/// The single exception type surfaced by the application layer. Messages
/// are always redacted and written for end users; [cause] keeps the
/// original error for logs (which are redacted again on the way in).
class AppException implements Exception {
  AppException(this.kind, String message, {this.cause, this.hint}) : message = redact(message);

  final FailureKind kind;
  final String message;
  final String? hint;
  final Object? cause;

  bool get isRetryable =>
      kind == FailureKind.network || kind == FailureKind.timeout || kind == FailureKind.disconnected;

  @override
  String toString() => hint == null ? message : '$message\n$hint';

  /// Maps lower-level errors (sockets, dartssh2, SFTP) to [AppException].
  static AppException from(Object error, {String? action}) {
    if (error is AppException) return error;
    final prefix = action == null ? '' : '$action: ';
    if (error is TimeoutException) {
      return AppException(
        FailureKind.timeout,
        '${prefix}timed out',
        cause: error,
        hint: 'Check the host address, port and your network, or raise the connection timeout.',
      );
    }
    if (error is SocketException) {
      final os = error.osError?.message ?? error.message;
      if (os.toLowerCase().contains('address already in use')) {
        return AppException(FailureKind.portInUse, '${prefix}port is already in use', cause: error);
      }
      return AppException(
        FailureKind.network,
        '$prefix$os',
        cause: error,
        hint: 'Verify that the host is reachable and that an SSH server listens on that port.',
      );
    }
    if (error is SSHAuthFailError || error is SSHAuthAbortError) {
      return AppException(
        FailureKind.authentication,
        '${prefix}authentication failed',
        cause: error,
        hint: 'The server rejected all offered authentication methods. Check the username and credential.',
      );
    }
    if (error is SSHKeyDecryptError) {
      return AppException(FailureKind.keyPassphrase, '${prefix}the private key passphrase is incorrect', cause: error);
    }
    if (error is SSHKeyDecodeError) {
      return AppException(
        FailureKind.keyDecode,
        '${prefix}the private key could not be read (${error.message})',
        cause: error,
      );
    }
    if (error is SSHHostkeyError) {
      return AppException(FailureKind.hostKeyRejected, '${prefix}host key was not accepted', cause: error);
    }
    if (error is SSHSocketError) {
      return from(error.error, action: action);
    }
    if (error is SSHDisconnectError) {
      return AppException(
        FailureKind.disconnected,
        '${prefix}server closed the connection (${error.message})',
        cause: error,
      );
    }
    if (error is SSHHandshakeError) {
      return AppException(FailureKind.network, '${prefix}SSH handshake failed: ${error.message}', cause: error);
    }
    if (error is SSHStateError) {
      return AppException(FailureKind.disconnected, '$prefix${error.message}', cause: error);
    }
    if (error is SSHChannelOpenError) {
      return AppException(
        FailureKind.unknown,
        '${prefix}server refused to open a channel (${error.description})',
        cause: error,
      );
    }
    if (error is SftpStatusError) {
      return AppException(FailureKind.sftp, '$prefix${error.message}', cause: error);
    }
    if (error is SftpError) {
      return AppException(FailureKind.sftp, '$prefix$error', cause: error);
    }
    if (error is FileSystemException) {
      return AppException(FailureKind.storage, '$prefix${error.message} ${error.path ?? ''}'.trim(), cause: error);
    }
    if (error is FormatException) {
      return AppException(FailureKind.validation, '$prefix${error.message}', cause: error);
    }
    return AppException(FailureKind.unknown, '$prefix$error', cause: error);
  }
}
