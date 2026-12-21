import 'dart:async';
import 'dart:ffi';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:win32/win32.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../domain/entities/endpoint.dart';
import 'serial_port.dart';
import 'serial_settings.dart';

/// Serial (COM) ports on Windows, opened directly through the Win32 API:
/// CreateFileW with overlapped I/O, SetCommState with a DCB, and a reader
/// isolate, so the UI never waits on the port. Ports are listed from
/// `HKLM\HARDWARE\DEVICEMAP\SERIALCOMM`.
class WindowsSerialDriver implements SerialDriver {
  const WindowsSerialDriver();

  @override
  bool isPortName(String name) => isSerialPortName(name, windows: true);

  @override
  Future<List<SerialPortInfo>> list() async {
    final ports = <SerialPortInfo>[];
    using((arena) {
      final key = arena<Pointer>();
      final opened = RegOpenKeyEx(HKEY_LOCAL_MACHINE, arena.pcwstr(r'HARDWARE\DEVICEMAP\SERIALCOMM'), 0, KEY_READ, key);
      if (opened.isError) return;
      final hkey = HKEY(key.value);
      try {
        final name = arena<Uint16>(256);
        final nameLength = arena<Uint32>();
        final data = arena<Uint8>(512);
        final dataLength = arena<Uint32>();
        final type = arena<Uint32>();
        for (var i = 0; i < 256; i++) {
          nameLength.value = 256;
          dataLength.value = 510;
          final r = RegEnumValue(hkey, i, PWSTR(name.cast()), nameLength, type, data, dataLength);
          if (r == ERROR_NO_MORE_ITEMS || r.isError) break;
          if (type.value != REG_SZ) continue;
          final device = PWSTR(name.cast()).toDartString(length: nameLength.value);
          final chars = (dataLength.value ~/ 2);
          var com = data.cast<Uint16>().asTypedList(chars).takeWhile((c) => c != 0).map(String.fromCharCode).join();
          com = com.trim();
          if (!isSerialPortName(com, windows: true)) continue;
          ports.add(SerialPortInfo(path: com, device: com, description: windowsPortDescription(device)));
        }
      } finally {
        RegCloseKey(hkey);
      }
    });
    int number(String com) => int.tryParse(com.substring(3)) ?? 0;
    ports.sort((a, b) => number(a.path).compareTo(number(b.path)));
    return ports;
  }

  @override
  Future<SerialLink> open(String name, SerialEndpointOptions options) async {
    final port = name.trim().toUpperCase().replaceFirst(r'\\.\', '');
    if (!isPortName(name)) {
      throw AppException(
        FailureKind.validation,
        '"${name.trim()}" is not a COM port.',
        hint: 'Choose a port such as COM3.',
      );
    }
    checkSerialOptions(options, windows: true);
    final opened = using(
      (arena) => CreateFile(
        arena.pcwstr(serialOpenPath(port, windows: true)),
        GENERIC_READ | GENERIC_WRITE,
        FILE_SHARE_NONE,
        null,
        OPEN_EXISTING,
        FILE_FLAG_OVERLAPPED,
        null,
      ),
    );
    final handle = opened.value;
    if (handle.address == INVALID_HANDLE_VALUE.address || handle.address == 0) {
      throw _openFailure(opened.error, port);
    }
    try {
      _configure(handle, options, port);
      final link = _WindowsLink(handle, port);
      await link._start();
      return link;
    } on Object {
      CloseHandle(handle);
      rethrow;
    }
  }

  void _configure(HANDLE handle, SerialEndpointOptions options, String port) {
    SetupComm(handle, 4096, 4096);
    using((arena) {
      final dcb = arena<DCB>();
      dcb.ref.DCBlength = sizeOf<DCB>();
      if (!GetCommState(handle, dcb).value) {
        throw AppException(FailureKind.unknown, 'Could not read the settings of $port.');
      }
      applyDcb(dcb, options);
      if (!SetCommState(handle, dcb).value) {
        throw AppException(
          FailureKind.unsupported,
          '$port refused these line settings (${options.summary}).',
          hint: 'Check the baud rate, data bits, parity and stop bits the device needs.',
        );
      }
      final timeouts = arena<COMMTIMEOUTS>();
      // ReadFile returns as soon as a byte is there, or after 100 ms with
      // none; writes have no time limit (flow control may hold them).
      timeouts.ref
        ..ReadIntervalTimeout = 0xFFFFFFFF
        ..ReadTotalTimeoutMultiplier = 0xFFFFFFFF
        ..ReadTotalTimeoutConstant = 100
        ..WriteTotalTimeoutMultiplier = 0
        ..WriteTotalTimeoutConstant = 0;
      if (!SetCommTimeouts(handle, timeouts).value) {
        throw AppException(FailureKind.unknown, 'Could not set the timeouts of $port.');
      }
    });
    PurgeComm(handle, PURGE_COMM_FLAGS(PURGE_RXCLEAR | PURGE_TXCLEAR));
  }
}

/// Writes [options] into [dcb], keeping what the driver filled in that
/// [dcbFor] does not decide.
void applyDcb(Pointer<DCB> dcb, SerialEndpointOptions options) {
  final f = dcbFor(options);
  dcb.ref
    ..DCBlength = sizeOf<DCB>()
    ..BaudRate = f.baudRate
    ..ByteSize = f.byteSize
    ..Parity = DCB_PARITY(f.parity)
    ..StopBits = DCB_STOP_BITS(f.stopBits)
    ..fBinary = f.fBinary
    ..fParity = f.fParity
    ..fOutxCtsFlow = f.fOutxCtsFlow
    ..fOutxDsrFlow = f.fOutxDsrFlow
    ..fDtrControl = f.fDtrControl
    ..fDsrSensitivity = f.fDsrSensitivity
    ..fTXContinueOnXoff = f.fTXContinueOnXoff
    ..fOutX = f.fOutX
    ..fInX = f.fInX
    ..fErrorChar = f.fErrorChar
    ..fNull = f.fNull
    ..fRtsControl = f.fRtsControl
    ..fAbortOnError = f.fAbortOnError
    ..XonChar = CHAR(f.xonChar)
    ..XoffChar = CHAR(f.xoffChar)
    ..XonLim = f.xonLim
    ..XoffLim = f.xoffLim;
}

/// What the registry's device name says about a port:
/// `\Device\VCP0` → `FTDI USB serial`.
String windowsPortDescription(String device) {
  final d = device.toLowerCase();
  if (d.contains('vcp')) return 'FTDI USB serial';
  if (d.contains('silabser')) return 'Silicon Labs CP210x';
  if (d.contains('usbser')) return 'USB CDC (modem class)';
  if (d.contains('ch34') || d.contains('wch')) return 'WCH CH34x';
  if (d.contains('prolific') || d.contains('pl2303')) return 'Prolific PL2303';
  if (d.contains('bth')) return 'Bluetooth';
  if (RegExp(r'\\serial\d+$').hasMatch(d)) return 'Built-in serial port';
  return '';
}

AppException _openFailure(WIN32_ERROR error, String port) => switch (error) {
  ERROR_FILE_NOT_FOUND => AppException(
    FailureKind.notFound,
    'There is no port $port.',
    hint: 'Check that the adapter is plugged in, then choose the port again.',
  ),
  ERROR_ACCESS_DENIED => AppException(
    FailureKind.portInUse,
    '$port is in use by another program.',
    hint: 'Close the other program (a terminal or another session), then try again.',
  ),
  _ => AppException(FailureKind.unknown, 'Could not open $port (error $error).'),
};

/// One overlapped write in flight, with the memory it uses.
class _Write {
  _Write(Uint8List bytes)
    : buffer = calloc<Uint8>(bytes.isEmpty ? 1 : bytes.length),
      overlapped = calloc<OVERLAPPED>(),
      length = bytes.length {
    buffer.asTypedList(length).setAll(0, bytes);
  }

  final Pointer<Uint8> buffer;
  final Pointer<OVERLAPPED> overlapped;
  final int length;
  HANDLE? event;

  void free() {
    final e = event;
    if (e != null) CloseHandle(e);
    calloc
      ..free(buffer)
      ..free(overlapped);
  }
}

class _WindowsLink implements SerialLink {
  _WindowsLink(this._handle, this._port);

  final HANDLE _handle;
  final String _port;
  final _input = StreamController<Uint8List>();
  final _queue = <Uint8List>[];
  _Write? _writing;
  Timer? _poll;
  ReceivePort? _fromReader;
  SendPort? _toReader;
  Isolate? _reader;
  Completer<void>? _readerStopped;
  bool _closed = false;

  @override
  Stream<Uint8List> get input => _input.stream;

  Future<void> _start() async {
    final port = _fromReader = ReceivePort();
    final ready = Completer<SendPort>();
    final stopped = _readerStopped = Completer<void>();
    port.listen((message) {
      switch (message) {
        case final SendPort p:
          ready.complete(p);
        case final TransferableTypedData data:
          if (!_input.isClosed) _input.add(data.materialize().asUint8List());
        case ('lost', final int error):
          _lost(error);
        case 'stopped':
          if (!stopped.isCompleted) stopped.complete();
          port.close();
      }
    });
    _reader = await Isolate.spawn(_readLoop, (port.sendPort, _handle.address), debugName: 'serial reader');
    _toReader = await ready.future;
  }

  void _lost(int error) {
    if (_closed || _input.isClosed) return;
    _input.addError(
      AppException(
        FailureKind.disconnected,
        'The port $_port went away.',
        hint: 'Check the cable and the adapter, then reconnect. (error $error)',
      ),
    );
    unawaited(_input.close());
  }

  @override
  void write(List<int> bytes) {
    if (_closed || bytes.isEmpty) return;
    _queue.add(Uint8List.fromList(bytes));
    _next();
  }

  /// Starts the next queued write when none is in flight.
  void _next() {
    if (_writing != null || _queue.isEmpty || _closed) return;
    final w = _Write(_queue.removeAt(0));
    final event = CreateEvent(null, true, false, null).value;
    w.event = event;
    w.overlapped.ref.hEvent = event;
    final r = WriteFile(_handle, w.buffer, w.length, null, w.overlapped);
    if (!r.value && r.error != ERROR_IO_PENDING) {
      w.free();
      _queue.clear();
      _lost(r.error);
      return;
    }
    _writing = w;
    _poll = Timer.periodic(const Duration(milliseconds: 5), (_) => _check());
    _check();
  }

  void _check() {
    final w = _writing;
    if (w == null) return;
    final done = using((arena) {
      final n = arena<Uint32>();
      final r = GetOverlappedResult(_handle, w.overlapped, n, false);
      if (r.value) return true;
      if (r.error == ERROR_IO_INCOMPLETE) return false;
      _lost(r.error);
      return true;
    });
    if (!done) return;
    _poll?.cancel();
    _poll = null;
    _writing = null;
    w.free();
    _next();
  }

  void _escape(ESCAPE_COMM_FUNCTION f, String what) {
    if (_closed) return;
    if (!EscapeCommFunction(_handle, f).value) {
      throw AppException(FailureKind.unsupported, '$_port does not let the app $what.');
    }
  }

  @override
  void setDtr(bool on) => _escape(on ? SETDTR : CLRDTR, 'set DTR');

  @override
  void setRts(bool on) => _escape(on ? SETRTS : CLRRTS, 'set RTS');

  @override
  Future<void> sendBreak() async {
    if (_closed) return;
    if (!SetCommBreak(_handle).value) throw AppException(FailureKind.unsupported, '$_port cannot send a break.');
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (!_closed) ClearCommBreak(_handle);
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _queue.clear();
    _toReader?.send('stop');
    // Ends the reader's pending read at once.
    CancelIoEx(_handle, null);
    final stopped = _readerStopped;
    if (stopped != null) {
      await stopped.future.timeout(
        const Duration(seconds: 2),
        onTimeout: () {
          _reader?.kill(priority: Isolate.immediate);
        },
      );
    }
    _fromReader?.close();
    final w = _writing;
    _writing = null;
    _poll?.cancel();
    if (w != null) {
      // Wait for the cancelled write to finish before its memory goes.
      using((arena) => GetOverlappedResult(_handle, w.overlapped, arena<Uint32>(), true));
      w.free();
    }
    CloseHandle(_handle);
    if (!_input.isClosed) unawaited(_input.close());
  }
}

/// The reader isolate: overlapped ReadFile, which the port's timeouts end
/// after 100 ms without data, until told to stop or the port fails.
Future<void> _readLoop((SendPort, int) args) async {
  final (out, address) = args;
  final handle = HANDLE(Pointer.fromAddress(address));
  final control = ReceivePort();
  var stop = false;
  control.listen((_) => stop = true);
  out.send(control.sendPort);
  final buffer = calloc<Uint8>(4096);
  final overlapped = calloc<OVERLAPPED>();
  final count = calloc<Uint32>();
  final event = CreateEvent(null, true, false, null).value;
  overlapped.ref.hEvent = event;
  try {
    while (!stop) {
      final r = ReadFile(handle, buffer, 4096, null, overlapped);
      if (!r.value && r.error != ERROR_IO_PENDING) {
        if (!stop) out.send(('lost', r.error as int));
        break;
      }
      var finished = false;
      while (!finished) {
        final waited = WaitForSingleObject(event, 50).value;
        if (waited == WAIT_OBJECT_0) {
          finished = true;
        } else {
          await Future<void>.delayed(Duration.zero);
          if (stop) {
            CancelIoEx(handle, overlapped);
            GetOverlappedResult(handle, overlapped, count, true);
            break;
          }
        }
      }
      if (!finished) break;
      final got = GetOverlappedResult(handle, overlapped, count, false);
      if (!got.value) {
        if (!stop && got.error != ERROR_OPERATION_ABORTED) out.send(('lost', got.error as int));
        break;
      }
      final n = count.value;
      if (n > 0) out.send(TransferableTypedData.fromList([Uint8List.fromList(buffer.asTypedList(n))]));
      await Future<void>.delayed(Duration.zero);
    }
    while (!stop) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  } finally {
    CloseHandle(event);
    calloc
      ..free(buffer)
      ..free(overlapped)
      ..free(count);
    control.close();
    out.send('stopped');
  }
}
