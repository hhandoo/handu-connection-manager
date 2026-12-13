import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:pointycastle/export.dart' as pc;

import '../../core/errors/app_exception.dart';
import '../../core/utilities/format.dart';
import '../../domain/protocols/check_result.dart';

/// SHA-256 of [bytes] as lowercase hex.
String sha256Hex(List<int> bytes) {
  final digest = pc.SHA256Digest().process(Uint8List.fromList(bytes));
  return digest.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
}

CertificateInfo describeCertificate(X509Certificate cert, CertificateTrust trust) => CertificateInfo(
  subject: cert.subject,
  issuer: cert.issuer,
  notBefore: cert.startValidity,
  notAfter: cert.endValidity,
  sha256: sha256Hex(cert.der),
  trust: trust,
);

/// Text a server sent, made safe to show ([printable]) and bounded.
String serverText(String text, [int max = 200]) {
  final clean = printable(text, replacement: ' ').trim();
  return clean.length > max ? '${clean.substring(0, max)}…' : clean;
}

/// `host:port`, with brackets around IPv6 addresses.
String hostPort(String host, int port) => host.contains(':') ? '[$host]:$port' : '$host:$port';

/// Explains why a connection to [host]:[port] failed, in words for users.
AppException describeConnectFailure(Object e, {required String host, required int port, required Duration timeout}) {
  if (e is AppException) return e;
  final where = hostPort(host, port);
  if (e is TimeoutException || (e is SocketException && e.message.contains('timed out'))) {
    return AppException(
      FailureKind.timeout,
      'No answer from $where within ${timeout.inSeconds} s.',
      cause: e,
      hint: 'Check the address and port, and that this device can reach that network.',
    );
  }
  if (e is SocketException) {
    if (e.message.contains('Failed host lookup')) {
      return AppException(
        FailureKind.network,
        'The name "$host" could not be found.',
        cause: e,
        hint: 'Check the host name, and that this device is connected to a network whose DNS knows it.',
      );
    }
    final os = e.osError?.message ?? e.message;
    return AppException(
      FailureKind.network,
      os.isEmpty ? 'Could not connect to $where.' : 'Could not connect to $where: $os',
      cause: e,
      hint: 'Check the address and port, and that the service is running.',
    );
  }
  return AppException(FailureKind.unknown, 'The check of $where failed.', cause: e);
}
