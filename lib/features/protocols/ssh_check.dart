import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../../core/errors/app_exception.dart';
import '../../core/utilities/cancellation.dart';
import '../../domain/protocols/check_result.dart';
import 'check_support.dart';

/// Checks that an SSH server answers, without logging in.
///
/// Connects to the port, reads the server's identification line
/// (`SSH-2.0-OpenSSH_9.6`, RFC 4253 section 4.2), answers with
/// [identification] so the server logs an ordinary closed connection, and
/// closes. No key exchange, no user name, no credential.
class SshCheck {
  SshCheck({this.timeout = const Duration(seconds: 10), DateTime Function()? now}) : _now = now ?? DateTime.now;

  static const identification = 'SSH-2.0-HanduConnectionManager_Check';

  /// How much a server may send before its identification line.
  static const _maxPreamble = 8192;

  final Duration timeout;
  final DateTime Function() _now;

  Future<CheckResult> run(String host, int port, {CancellationToken? cancel, List<String> notes = const []}) async {
    final at = _now();
    final target = hostPort(host, port);
    Socket? socket;
    final cancelled = cancel?.whenCancelled.then((_) => socket?.destroy());
    final stopwatch = Stopwatch()..start();
    try {
      cancel?.throwIfCancelled();
      final s = socket = await Socket.connect(host, port, timeout: timeout);
      final latency = stopwatch.elapsed;
      final answer = await _readIdentification(s, timeout);
      cancel?.throwIfCancelled();
      final line = answer.line;
      if (line == null) {
        final other = answer.other;
        return CheckResult(
          at: at,
          target: target,
          outcome: CheckOutcome.warning,
          latency: latency,
          summary: other == null
              ? 'The port is open, but no SSH server answered'
              : 'The port is open, but it is not an SSH server',
          notes: [
            ...notes,
            if (other == null)
              'Nothing came back within ${timeout.inSeconds} s, or the server closed the connection.'
            else
              'It answered: ${serverText(other, 120)}',
          ],
        );
      }
      final banner = serverText(line, 255);
      s.add(utf8.encode('$identification\r\n'));
      await s.flush().timeout(const Duration(seconds: 2), onTimeout: () {});
      // SSH-1.99 means a server that speaks versions 1 and 2.
      final v1Only = banner.startsWith('SSH-1.') && !banner.startsWith('SSH-1.99-');
      return CheckResult(
        at: at,
        target: target,
        outcome: v1Only ? CheckOutcome.warning : CheckOutcome.ok,
        latency: latency,
        summary: banner,
        banner: banner,
        notes: [...notes, if (v1Only) 'The server only speaks SSH version 1, which is insecure and not supported.'],
      );
    } on Object catch (e) {
      final failure = (cancel?.isCancelled ?? false)
          ? AppException(FailureKind.cancelled, 'Check cancelled.')
          : describeConnectFailure(e, host: host, port: port, timeout: timeout);
      return CheckResult(
        at: at,
        target: target,
        outcome: CheckOutcome.failed,
        summary: failure.message,
        failure: failure,
        notes: notes,
      );
    } finally {
      cancelled?.ignore();
      socket?.destroy();
    }
  }

  /// The identification line, or what else the server sent before it
  /// stopped, closed the connection or [timeout] passed.
  static Future<({String? line, String? other})> _readIdentification(Socket socket, Duration timeout) {
    final completer = Completer<({String? line, String? other})>();
    var pending = '';
    var received = 0;
    String? first;
    late final StreamSubscription<List<int>> subscription;
    late final Timer timer;
    void finish(String? line) {
      if (completer.isCompleted) return;
      timer.cancel();
      final rest = pending.trim();
      completer.complete((line: line, other: first ?? (rest.isEmpty ? null : rest)));
      unawaited(subscription.cancel());
    }

    timer = Timer(timeout, () => finish(null));

    subscription = socket.listen(
      (data) {
        received += data.length;
        pending += latin1.decode(data);
        while (true) {
          final end = pending.indexOf('\n');
          if (end < 0) break;
          final line = pending.substring(0, end).replaceAll('\r', '');
          pending = pending.substring(end + 1);
          if (line.startsWith('SSH-')) return finish(line);
          first ??= line;
        }
        if (received > _maxPreamble) finish(null);
      },
      onError: (Object _) => finish(null),
      onDone: () => finish(null),
      cancelOnError: true,
    );
    return completer.future;
  }
}
