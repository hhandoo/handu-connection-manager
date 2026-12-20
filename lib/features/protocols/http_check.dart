import 'dart:async';
import 'dart:io';

import '../../core/errors/app_exception.dart';
import '../../core/utilities/cancellation.dart';
import '../../domain/protocols/check_result.dart';
import 'check_support.dart';

/// Checks an HTTP or HTTPS address with one GET request. Redirects are
/// reported, not followed, and the response body is never read.
///
/// Certificates are verified against the authorities this device trusts.
/// When the endpoint has a `pinned` certificate, the SHA-256 of the
/// server's own (leaf) certificate must equal it: that accepts a
/// certificate the system refuses, and refuses a different one even when
/// the system trusts it, as a changed certificate. The comparison happens
/// after the TLS handshake and before any byte of the request is sent, so
/// an untrusted server never receives the request. Verification is never
/// turned off.
///
/// The connection is direct: proxy settings from the environment are not
/// used, and nothing but the request line, `Host`, `Accept` and the
/// [userAgent] is sent. No cookies, no credentials.
class HttpCheck {
  HttpCheck({this.timeout = const Duration(seconds: 10), this._context, DateTime Function()? now})
    : _now = now ?? DateTime.now;

  static const userAgent = 'handuLINK-Check';

  final Duration timeout;

  /// Null for the system's trusted authorities. Tests pass their own.
  final SecurityContext? _context;
  final DateTime Function() _now;

  Future<CheckResult> run(Uri uri, {String? pinned, CancellationToken? cancel}) async {
    final at = _now();
    final target = uri.toString();
    if (uri.scheme != 'http' && uri.scheme != 'https') {
      throw AppException(FailureKind.validation, 'Only http:// and https:// addresses can be checked.');
    }
    final client = HttpClient()
      ..connectionTimeout = timeout
      ..idleTimeout = const Duration(seconds: 1)
      ..userAgent = userAgent
      ..autoUncompress = false
      ..findProxy = ((_) => 'DIRECT');

    // The server's own certificate, read while the connection is open.
    X509Certificate? leaf;
    CertificateInfo? refused;
    var pinnedUsed = false;
    client.connectionFactory = (url, proxyHost, proxyPort) async {
      if (url.scheme != 'https') return Socket.startConnect(url.host, url.port);
      var systemRefused = false;
      final task = await SecureSocket.startConnect(
        url.host,
        url.port,
        context: _context,
        // Let the handshake finish so the server's own certificate can be
        // compared below; nothing is sent before that decision.
        onBadCertificate: (_) {
          systemRefused = true;
          return true;
        },
      );
      final checked = task.socket.then((socket) {
        final cert = leaf = socket.peerCertificate;
        if (!systemRefused && pinned == null) return socket;
        final fingerprint = cert == null ? null : sha256Hex(cert.der);
        if (pinned != null && fingerprint == pinned) {
          pinnedUsed = true;
          return socket;
        }
        socket.destroy();
        if (cert != null) {
          refused = describeCertificate(cert, pinned == null ? CertificateTrust.untrusted : CertificateTrust.changed);
        }
        throw const _CertificateRefused();
      });
      return ConnectionTask.fromSocket(checked, task.cancel);
    };

    final cancelled = cancel?.whenCancelled.then((_) => client.close(force: true));
    final stopwatch = Stopwatch()..start();
    try {
      cancel?.throwIfCancelled();
      final request = await client.openUrl('GET', uri).timeout(timeout);
      request
        ..followRedirects = false
        ..persistentConnection = false;
      request.headers.set(HttpHeaders.acceptHeader, '*/*');
      final response = await request.close().timeout(timeout);
      final latency = stopwatch.elapsed;
      // Never download the body.
      unawaited(response.listen(null, onError: (Object _) {}).cancel());

      final status = response.statusCode;
      final reason = serverText(response.reasonPhrase, 80);
      // `value()` throws on repeated headers; the first one is enough here.
      final location = response.headers[HttpHeaders.locationHeader]?.first;
      final server = response.headers[HttpHeaders.serverHeader]?.first;
      final cert = leaf;
      final certificate = cert == null
          ? null
          : describeCertificate(cert, pinnedUsed ? CertificateTrust.pinned : CertificateTrust.system);
      final now = _now();
      final notes = <String>[];
      var outcome = switch (status) {
        >= 200 && < 400 || 401 || 403 => CheckOutcome.ok,
        >= 500 => CheckOutcome.failed,
        _ => CheckOutcome.warning,
      };
      String? redirect;
      if (location != null && status >= 300 && status < 400) {
        final parsed = Uri.tryParse(serverText(location, 500));
        final resolved = parsed == null ? null : uri.resolveUri(parsed);
        redirect = resolved == null ? serverText(location, 120) : _withoutQuery(resolved);
        if (uri.scheme == 'https' && resolved?.scheme == 'http') {
          notes.add('It redirects to an unencrypted http:// address.');
          if (outcome == CheckOutcome.ok) outcome = CheckOutcome.warning;
        }
      }
      if (status == 401 || status == 403) notes.add('The service is up and asks for a sign-in.');
      if (certificate != null) {
        if (certificate.isExpired(now)) {
          notes.add('The certificate you trusted expired on ${_day(certificate.notAfter)}.');
          if (outcome == CheckOutcome.ok) outcome = CheckOutcome.warning;
        } else if (certificate.expiresSoon(now)) {
          notes.add('The certificate expires on ${_day(certificate.notAfter)}.');
          if (outcome == CheckOutcome.ok) outcome = CheckOutcome.warning;
        }
      }
      return CheckResult(
        at: at,
        target: target,
        outcome: outcome,
        summary: ['$status${reason.isEmpty ? '' : ' $reason'}', if (redirect != null) '→ $redirect'].join(' '),
        latency: latency,
        statusCode: status,
        location: redirect,
        server: server == null ? null : serverText(server, 120),
        certificate: certificate,
        notes: notes,
      );
    } on Object catch (e) {
      if (cancel?.isCancelled ?? false) {
        return _failed(at, target, AppException(FailureKind.cancelled, 'Check cancelled.'));
      }
      final certificate = refused;
      if (e is _CertificateRefused && certificate != null) {
        final changed = certificate.trust == CertificateTrust.changed;
        return CheckResult(
          at: at,
          target: target,
          outcome: CheckOutcome.failed,
          summary: changed ? 'Certificate changed' : 'Certificate not trusted',
          certificate: certificate,
          failure: AppException(
            FailureKind.certificate,
            changed
                ? 'The server presented a different certificate from the one you trusted.'
                : 'The server\'s certificate is not trusted.',
            hint: changed
                ? 'The certificate may have been renewed, or someone may be intercepting the connection. '
                      'Check the fingerprint on the server before trusting the new certificate.'
                : 'Check the fingerprint on the server itself before you trust this certificate.',
          ),
        );
      }
      return _failed(at, target, _describe(e, uri));
    } finally {
      cancelled?.ignore();
      client.close(force: true);
    }
  }

  CheckResult _failed(DateTime at, String target, AppException failure) =>
      CheckResult(at: at, target: target, outcome: CheckOutcome.failed, summary: failure.message, failure: failure);

  AppException _describe(Object e, Uri uri) {
    final where = hostPort(uri.host, uri.port);
    if (e is HandshakeException || e is TlsException) {
      return AppException(
        FailureKind.network,
        'The secure connection to $where failed.',
        cause: e,
        hint: 'The port may not serve HTTPS. Try http:// if the service has no TLS.',
      );
    }
    if (e is HttpException) {
      final hint = uri.scheme == 'http' ? 'The port may serve HTTPS: try an https:// address.' : null;
      // dart:io reports a connection that ended before any answer as an
      // HttpException too; that is not a malformed answer.
      if (e.message.startsWith('Connection closed before')) {
        return AppException(
          FailureKind.network,
          '$where closed the connection without answering.',
          cause: e,
          hint: hint,
        );
      }
      return AppException(FailureKind.network, 'The answer from $where was not HTTP.', cause: e, hint: hint);
    }
    return describeConnectFailure(e, host: uri.host, port: uri.port, timeout: timeout);
  }

  /// A redirect target without its query, which can carry a session code
  /// or token: the result is shown and kept in the activity history.
  static String _withoutQuery(Uri uri) {
    final base = uri.replace(query: '', fragment: '').toString().replaceAll(RegExp(r'[?#]+$'), '');
    return uri.hasQuery ? '$base?…' : base;
  }

  static String _day(DateTime d) {
    final u = d.toUtc();
    String two(int v) => v.toString().padLeft(2, '0');
    return '${u.year}-${two(u.month)}-${two(u.day)}';
  }
}

class _CertificateRefused implements Exception {
  const _CertificateRefused();
}
