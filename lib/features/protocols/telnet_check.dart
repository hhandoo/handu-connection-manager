import 'dart:async';
import 'dart:convert';

import '../../core/errors/app_exception.dart';
import '../../core/utilities/cancellation.dart';
import '../../domain/protocols/check_result.dart';
import '../terminal/backends/telnet/telnet_codec.dart';
import '../terminal/backends/telnet/telnet_route.dart';
import 'check_support.dart';

/// Checks that a Telnet server answers, without logging in.
///
/// Opens the line the way a Telnet terminal does ([DirectTelnetRoute]),
/// waits up to [listen] for the server's first bytes (its option requests
/// and, often, a login prompt), answers nothing and closes. No user name,
/// no password, no option is agreed.
class TelnetCheck {
  TelnetCheck({
    this.timeout = const Duration(seconds: 10),
    this.listen = const Duration(seconds: 2),
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final Duration timeout;
  final Duration listen;
  final DateTime Function() _now;

  Future<CheckResult> run(String host, int port, {CancellationToken? cancel}) async {
    final at = _now();
    final target = hostPort(host, port);
    final route = DirectTelnetRoute(host, port, timeout: timeout);
    final cancelled = cancel?.whenCancelled.then((_) => route.abort());
    final stopwatch = Stopwatch()..start();
    TelnetLink? link;
    try {
      cancel?.throwIfCancelled();
      final l = link = await route.open();
      final latency = stopwatch.elapsed;
      final first = await _firstBytes(l);
      cancel?.throwIfCancelled();
      // The codec only sorts commands from text here: its replies are
      // dropped, so nothing is agreed with the server.
      final text = TelnetCodec(send: (_) {}).receive(first);
      final greeting = serverText(latin1.decode(text, allowInvalid: true), 120);
      final negotiates = first.contains(TelnetCode.iac);
      return CheckResult(
        at: at,
        target: target,
        outcome: CheckOutcome.ok,
        latency: latency,
        summary: greeting.isNotEmpty ? greeting : 'The port is open',
        notes: [
          if (first.isEmpty) 'Nothing came back within ${listen.inSeconds} s; some devices wait for a key first.',
          if (negotiates) 'It asked to negotiate Telnet options.',
          'Telnet is not encrypted.',
        ],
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
      );
    } finally {
      cancelled?.ignore();
      await link?.close();
    }
  }

  /// What the server sends within [listen] (until it pauses for 300 ms),
  /// up to 4 KiB, or until it closes the line.
  Future<List<int>> _firstBytes(TelnetLink link) {
    final done = Completer<List<int>>();
    final got = <int>[];
    late final StreamSubscription<List<int>> sub;
    void finish() {
      if (done.isCompleted) return;
      done.complete(got);
      unawaited(sub.cancel());
    }

    final timer = Timer(listen, finish);
    Timer? quiet;
    sub = link.input.listen(
      (data) {
        got.addAll(data);
        if (got.length >= 4096) return finish();
        // The first burst (option requests, a banner, a prompt) is over
        // once the server pauses.
        quiet?.cancel();
        quiet = Timer(const Duration(milliseconds: 300), finish);
      },
      onError: (Object _) => finish(),
      onDone: finish,
      cancelOnError: true,
    );
    return done.future.whenComplete(() {
      timer.cancel();
      quiet?.cancel();
    });
  }
}
