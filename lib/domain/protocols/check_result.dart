import '../../core/errors/app_exception.dart';

/// How a check of a server or endpoint ended.
enum CheckOutcome {
  /// The service answered as expected.
  ok('Answered'),

  /// The service answered, but something needs attention: an error status,
  /// a port that does not speak the expected protocol, a certificate close
  /// to expiry.
  warning('Needs attention'),

  /// The service could not be reached, or was not trusted.
  failed('Failed');

  const CheckOutcome(this.label);
  final String label;
}

/// Why a TLS certificate was accepted or refused.
enum CertificateTrust {
  /// Verified against the authorities this device trusts.
  system('Trusted by this device'),

  /// Not verifiable, but it is the certificate the user chose to trust.
  pinned('Trusted by you'),

  /// Neither verified nor chosen by the user.
  untrusted('Not trusted'),

  /// The user trusted another certificate for this endpoint.
  changed('Changed since you trusted it');

  const CertificateTrust(this.label);
  final String label;

  bool get accepted => this == system || this == pinned;
}

/// What a server's TLS certificate says about itself.
class CertificateInfo {
  const CertificateInfo({
    required this.subject,
    required this.issuer,
    required this.notBefore,
    required this.notAfter,
    required this.sha256,
    required this.trust,
  });

  final String subject;
  final String issuer;
  final DateTime notBefore;
  final DateTime notAfter;

  /// SHA-256 of the DER encoding, lowercase hex.
  final String sha256;
  final CertificateTrust trust;

  /// Certificates close to expiry are reported as a warning.
  static const expiryWarning = Duration(days: 14);

  bool get selfSigned => subject == issuer;
  bool isExpired(DateTime now) => now.isAfter(notAfter);
  bool isNotYetValid(DateTime now) => now.isBefore(notBefore);
  bool expiresSoon(DateTime now) => !isExpired(now) && notAfter.difference(now) < expiryWarning;

  /// The SHA-256 fingerprint as browsers show it: `AB:CD:…`.
  String get fingerprint => formatFingerprint(sha256);

  static String formatFingerprint(String hex) {
    final clean = hex.replaceAll(':', '').toUpperCase();
    final pairs = <String>[for (var i = 0; i + 1 < clean.length; i += 2) clean.substring(i, i + 2)];
    return pairs.join(':');
  }

  /// Turns a fingerprint as copied from a browser or `openssl x509
  /// -fingerprint -sha256` into lowercase hex; null if it is not a SHA-256
  /// fingerprint.
  static String? normalizeFingerprint(String input) {
    final hex = input.trim().replaceFirst(RegExp(r'^sha256\s*fingerprint\s*=\s*', caseSensitive: false), '');
    final clean = hex.replaceAll(RegExp(r'[\s:]'), '').toLowerCase();
    return RegExp(r'^[0-9a-f]{64}$').hasMatch(clean) ? clean : null;
  }

  /// What is wrong with the certificate as far as it shows, for a refused
  /// certificate. The system does not say why it refused one, so the last
  /// entry covers the causes the certificate cannot show.
  List<String> problems(DateTime now, String host) => [
    if (isExpired(now)) 'It expired on ${_date(notAfter)}.',
    if (isNotYetValid(now)) 'It is not valid before ${_date(notBefore)}.',
    if (selfSigned) 'It is self-signed: no authority vouches for it.',
    if (!isExpired(now) && !isNotYetValid(now) && !selfSigned)
      'It was not issued for "$host", or not by an authority this device trusts.',
  ];

  static String _date(DateTime d) {
    final u = d.toUtc();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${u.year}-${two(u.month)}-${two(u.day)} UTC';
  }
}

/// The result of one check of a server or endpoint.
class CheckResult {
  const CheckResult({
    required this.at,
    required this.target,
    required this.outcome,
    required this.summary,
    this.latency,
    this.statusCode,
    this.location,
    this.server,
    this.banner,
    this.certificate,
    this.failure,
    this.notes = const [],
  });

  final DateTime at;

  /// What was checked: an address or `host:port`.
  final String target;
  final CheckOutcome outcome;

  /// One line for lists: `200 OK`, `Connection refused`, the SSH version.
  final String summary;

  /// Time to connect (SSH) or to the response headers (HTTP).
  final Duration? latency;
  final int? statusCode;

  /// Where a redirect points. Redirects are reported, not followed.
  final String? location;

  /// The `Server` header.
  final String? server;

  /// The SSH identification line, such as `SSH-2.0-OpenSSH_9.6`.
  final String? banner;
  final CertificateInfo? certificate;
  final AppException? failure;

  /// Extra facts worth showing, such as which hop of a jump chain was
  /// checked.
  final List<String> notes;
}
