import 'dart:async';
import 'dart:typed_data';

import '../../../../core/errors/app_exception.dart';
import '../../../../domain/entities/endpoint.dart';
import '../../../ssh/ssh_connector.dart' show ConnectCancellation, ConnectProgress;
import '../line_text.dart';
import '../terminal_backend.dart';
import 'serial_port.dart';

/// A serial port on this computer in a terminal: never encrypted, one
/// session at a time, no files.
///
/// Typed text goes out with the Enter key of [options], as UTF-8. With
/// local echo on, typed text is also shown on the screen ("automatic" is
/// off on a serial line: there is no one to negotiate it with). DTR, RTS
/// and a break are sent through [SerialControls].
class SerialBackend implements TerminalBackend, SerialControls {
  SerialBackend({required this.driver, required this.port, required this.options})
    : _text = LineText(enterKey: options.enterKey),
      _dtr = options.dtr,
      _rts = options.rts;

  final SerialDriver driver;

  /// The port name: `COM3`, `/dev/serial/by-id/…`.
  final String port;
  final SerialEndpointOptions options;
  final LineText _text;

  SerialLink? _link;
  StreamSubscription<Uint8List>? _input;
  final _bytes = StreamController<List<int>>();
  final _output = StreamController<String>();
  final _done = Completer<SessionEnd>();
  bool _closed = false;
  bool _dtr;
  bool _rts;

  @override
  bool get encrypted => false;
  @override
  bool get supportsSplit => false;
  @override
  bool get supportsFiles => false;

  @override
  Stream<String> get output => _output.stream;

  @override
  Future<SessionEnd> get done => _done.future;

  /// Whether typed text is shown by this end.
  bool get echoesLocally => options.localEcho == LocalEcho.on;

  /// Whether the port is open.
  bool get isOpen => _link != null;

  @override
  bool get dtr => _dtr;
  @override
  bool get rts => _rts;
  @override
  bool get rtsControllable => options.flowControl != SerialFlowControl.rtsCts;

  @override
  Future<void> open({
    required (int columns, int rows) Function() size,
    ConnectProgress? onProgress,
    ConnectCancellation? cancel,
    void Function(String message)? onNotice,
  }) async {
    if (_closed) return;
    onProgress?.call('Opening $port (${options.summary})…');
    final link = await driver.open(port, options);
    if (_closed || (cancel?.isCancelled ?? false)) {
      await link.close();
      if (!_closed) throw AppException(FailureKind.cancelled, 'Cancelled.');
      return;
    }
    _link = link;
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
        if (!_bytes.isClosed) _bytes.add(chunk);
      },
      onError: (Object e) => unawaited(_ended(e)),
      onDone: () => unawaited(_ended(null)),
      cancelOnError: true,
    );
  }

  Future<void> _ended(Object? error) async {
    final link = _link;
    if (link == null || _closed) return;
    _link = null;
    await link.close();
    if (!_bytes.isClosed) unawaited(_bytes.close());
    if (_done.isCompleted) return;
    _done.complete(
      Lost(
        error is AppException
            ? error
            : AppException(
                FailureKind.disconnected,
                'The serial port $port went away.',
                cause: error,
                hint: 'Check the cable and the adapter, then reconnect.',
              ),
      ),
    );
  }

  @override
  void write(String data) {
    final link = _link;
    if (link == null || _closed) return;
    link.write(_text.encode(data));
    if (echoesLocally && !_output.isClosed) _output.add(LineText.echo(data));
  }

  /// A serial line has no window size to tell.
  @override
  void resize(int columns, int rows, int pixelWidth, int pixelHeight) {}

  SerialLink _open() {
    final link = _link;
    if (link == null) throw AppException(FailureKind.disconnected, 'The port $port is not open.');
    return link;
  }

  @override
  void setDtr(bool on) {
    _open().setDtr(on);
    _dtr = on;
  }

  @override
  void setRts(bool on) {
    if (!rtsControllable) {
      throw AppException(FailureKind.unsupported, 'RTS is driven by hardware flow control on this line.');
    }
    _open().setRts(on);
    _rts = on;
  }

  @override
  Future<void> sendBreak() => _open().sendBreak();

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    final link = _link;
    _link = null;
    await _input?.cancel();
    await link?.close();
    if (!_bytes.isClosed) unawaited(_bytes.close());
    if (!_output.isClosed) unawaited(_output.close());
  }
}
