import 'dart:async';
import 'dart:typed_data';

import '../../../../core/errors/app_exception.dart';
import '../../../../domain/entities/endpoint.dart';
import '../../../ssh/ssh_connector.dart' show ConnectCancellation, ConnectProgress;
import '../line_text.dart';
import '../terminal_backend.dart';
import 'telnet_codec.dart';
import 'telnet_route.dart';

/// A Telnet line (RFC 854) in a terminal: never encrypted, never logs in by
/// itself, and keeps no password.
///
/// The server's options are negotiated by [TelnetCodec]. The window size
/// follows the view through NAWS. Typed text goes out with the Enter key
/// and character set of [options]; what the server sends is decoded the
/// same way. With local echo on, or on "automatic" while the server does
/// not echo, typed text is also shown on the screen.
class TelnetBackend implements TerminalBackend {
  TelnetBackend({required this.route, required this.options})
    : _text = LineText(enterKey: options.enterKey, encoding: options.encoding);

  final TelnetRoute route;
  final TelnetEndpointOptions options;
  final LineText _text;

  late final TelnetCodec codec = TelnetCodec(send: _send);
  TelnetLink? _link;
  StreamSubscription<Uint8List>? _input;
  final _bytes = StreamController<List<int>>();
  final _output = StreamController<String>();
  final _done = Completer<SessionEnd>();
  bool _closed = false;

  @override
  bool get encrypted => false;
  @override
  bool get supportsSplit => true;
  @override
  bool get supportsFiles => false;

  @override
  Stream<String> get output => _output.stream;

  @override
  Future<SessionEnd> get done => _done.future;

  /// Whether typed text is shown by this end.
  bool get echoesLocally => switch (options.localEcho) {
    LocalEcho.on => true,
    LocalEcho.off => false,
    LocalEcho.auto => !codec.serverEchoes,
  };

  @override
  Future<void> open({
    required (int columns, int rows) Function() size,
    ConnectProgress? onProgress,
    ConnectCancellation? cancel,
    void Function(String message)? onNotice,
  }) async {
    if (_closed) return;
    final link = await route.open(onProgress: onProgress, cancel: cancel);
    if (_closed) {
      await link.close();
      return;
    }
    _link = link;
    final (columns, rows) = size();
    codec.setWindowSize(columns, rows);
    final notice = route.notice;
    if (notice != null) onNotice?.call(notice);
    _bytes.stream
        .transform(_text.decoder())
        .listen(
          _output.add,
          onDone: () {
            if (!_output.isClosed) unawaited(_output.close());
          },
        );
    _input = link.input.listen(
      (chunk) {
        final data = codec.receive(chunk);
        if (data.isNotEmpty && !_bytes.isClosed) _bytes.add(data);
      },
      onError: (Object e) => unawaited(_ended(lost: e)),
      onDone: () => unawaited(_ended()),
      cancelOnError: true,
    );
  }

  Future<void> _ended({Object? lost}) async {
    final link = _link;
    if (link == null || _closed) return;
    _link = null;
    final wasLost = lost != null || await link.wasLost();
    await link.close();
    if (!_bytes.isClosed) unawaited(_bytes.close());
    if (_done.isCompleted) return;
    if (wasLost) {
      _done.complete(
        Lost(
          lost is AppException
              ? lost
              : AppException(FailureKind.disconnected, 'The Telnet line to ${route.address} was lost.', cause: lost),
        ),
      );
    } else {
      _done.complete(const Exited(reason: 'closed by the other end'));
    }
  }

  void _send(List<int> bytes) => _link?.add(bytes);

  @override
  void write(String data) {
    if (_link == null || _closed) return;
    _send(codec.encode(_text.encode(data)));
    if (echoesLocally && !_output.isClosed) _output.add(LineText.echo(data));
  }

  @override
  void resize(int columns, int rows, int pixelWidth, int pixelHeight) => codec.setWindowSize(columns, rows);

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    route.abort();
    final link = _link;
    _link = null;
    await _input?.cancel();
    await link?.close();
    if (!_bytes.isClosed) unawaited(_bytes.close());
    if (!_output.isClosed) unawaited(_output.close());
  }
}
