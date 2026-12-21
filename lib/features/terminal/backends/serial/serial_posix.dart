import 'dart:async';
import 'dart:ffi';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

import '../../../../core/errors/app_exception.dart';
import '../../../../domain/entities/endpoint.dart';
import 'serial_port.dart';
import 'serial_scanner.dart';
import 'serial_settings.dart';

/// Serial ports on Linux and macOS, opened directly through libc (no
/// `stty`, no helper program): termios for the line settings, TIOCEXCL so
/// no other program opens the port meanwhile, and a reader isolate that
/// polls the port so the UI never waits on it.
class PosixSerialDriver implements SerialDriver {
  PosixSerialDriver(this.flavor, {SerialFileSystem? fs}) : _fs = fs ?? const RealSerialFileSystem();

  final PosixFlavor flavor;
  final SerialFileSystem _fs;

  @override
  bool isPortName(String name) => isSerialPortName(name, windows: false);

  @override
  Future<List<SerialPortInfo>> list() async =>
      flavor == PosixFlavor.linux ? scanLinuxSerialPorts(_fs) : scanMacosSerialPorts(_fs);

  @override
  Future<SerialLink> open(String name, SerialEndpointOptions options) async {
    final path = name.trim();
    if (!isPortName(path)) {
      throw AppException(FailureKind.validation, '"$path" is not a serial port.', hint: 'Choose a device under /dev.');
    }
    checkSerialOptions(options, windows: false, flavor: flavor);
    final libc = _Libc.instance(flavor);
    final fd = using((arena) => libc.open(path.toNativeUtf8(allocator: arena), libc.openFlags));
    if (fd < 0) throw _openFailure(libc.errno(), path, flavor);
    try {
      if (libc.isatty(fd) != 1) {
        throw AppException(FailureKind.validation, '$path is not a serial port.', hint: 'Choose a device under /dev.');
      }
      // Ours alone until closed (TIOCEXCL); refused by some drivers.
      libc.ioctlNoArg(fd, libc.tiocexcl);
      _configure(libc, fd, options, path);
      libc.tcflush(fd, libc.tcioflush);
      final link = _PosixLink(libc, fd, path);
      // Raised by the driver at open on most systems; set as asked. A pty
      // or a three-wire adapter has no modem lines: that is no error here.
      if (options.flowControl != SerialFlowControl.rtsCts) link._modem(libc.tiocmRts, options.rts, quiet: true);
      link._modem(libc.tiocmDtr, options.dtr, quiet: true);
      await link._start();
      return link;
    } on Object {
      libc.close(fd);
      rethrow;
    }
  }

  void _configure(_Libc libc, int fd, SerialEndpointOptions options, String path) {
    final layout = TermiosLayout.of(flavor);
    final t = calloc<Uint8>(layout.size + 64);
    try {
      final view = t.asTypedList(layout.size);
      final data = ByteData.sublistView(view);
      int readFlag(int offset) =>
          layout.flagBytes == 8 ? data.getUint64(offset, Endian.host) : data.getUint32(offset, Endian.host);
      void writeFlag(int offset, int value) => layout.flagBytes == 8
          ? data.setUint64(offset, value, Endian.host)
          : data.setUint32(offset, value & 0xffffffff, Endian.host);
      void writeSpeed(int offset, int value) => layout.speedBytes == 8
          ? data.setUint64(offset, value, Endian.host)
          : data.setUint32(offset, value, Endian.host);

      final got = flavor == PosixFlavor.linux ? libc.ioctlPtr(fd, libc.tcgets2, t.cast()) : libc.tcgetattr(fd, t);
      if (got != 0) throw _ioFailure(libc.errno(), 'read the settings of', path);
      final words = termiosFor(
        (
          iflag: readFlag(layout.iflag),
          oflag: readFlag(layout.oflag),
          cflag: readFlag(layout.cflag),
          lflag: readFlag(layout.lflag),
        ),
        options,
        flavor,
      );
      writeFlag(layout.iflag, words.iflag);
      writeFlag(layout.oflag, words.oflag);
      writeFlag(layout.cflag, words.cflag);
      writeFlag(layout.lflag, words.lflag);
      // Reads return at once with what there is; the reader polls.
      view[layout.cc + layout.vmin] = 0;
      view[layout.cc + layout.vtime] = 0;

      final baud = options.baudRate;
      final int set;
      if (flavor == PosixFlavor.linux) {
        // BOTHER: the speed is the number in c_ispeed and c_ospeed.
        writeSpeed(layout.ispeed, baud);
        writeSpeed(layout.ospeed, baud);
        set = libc.ioctlPtr(fd, libc.tcsets2, t.cast());
      } else {
        final standard = macosStandardBaudRates.contains(baud);
        libc.cfsetspeed(t, standard ? baud : 9600);
        set = libc.tcsetattr(fd, 0, t);
        if (set == 0 && !standard) {
          final speed = calloc<Uint64>()..value = baud;
          try {
            if (libc.ioctlPtr(fd, libc.iossiospeed, speed.cast()) != 0) {
              throw AppException(FailureKind.unsupported, 'The port $path does not take $baud baud.');
            }
          } finally {
            calloc.free(speed);
          }
        }
      }
      if (set != 0) {
        final errno = libc.errno();
        throw AppException(
          FailureKind.unsupported,
          'The port $path refused these line settings (${options.summary}).',
          hint: 'Check the baud rate, data bits, parity and stop bits the device needs. (error $errno)',
        );
      }
    } finally {
      calloc.free(t);
    }
  }
}

AppException _openFailure(int errno, String path, PosixFlavor flavor) {
  final linux = flavor == PosixFlavor.linux;
  return switch (errno) {
    2 => AppException(
      FailureKind.notFound,
      'There is no serial port $path.',
      hint: 'Check that the adapter is plugged in, then choose the port again.',
    ),
    13 || 1 => AppException(
      FailureKind.notAllowed,
      'Permission denied opening $path.',
      hint: linux
          ? 'Add your user to the group that owns the port (usually "dialout", "uucp" on Arch): '
                'sudo usermod -aG dialout \$USER, then log out and in again.'
          : 'Check that your user may open the device.',
    ),
    16 => AppException(
      FailureKind.portInUse,
      '$path is in use by another program.',
      hint: 'Close the other program (a terminal, modem manager or another session), then try again.',
    ),
    6 || 19 => AppException(FailureKind.notFound, 'The device behind $path is not there.', hint: 'Plug it in again.'),
    _ => AppException(FailureKind.unknown, 'Could not open $path (error $errno).'),
  };
}

AppException _ioFailure(int errno, String what, String path) => AppException(
  errno == 25 ? FailureKind.validation : FailureKind.unknown,
  errno == 25 ? '$path is not a serial port.' : 'Could not $what $path (error $errno).',
);

/// An open port: the UI isolate writes, a reader isolate reads.
class _PosixLink implements SerialLink {
  _PosixLink(this._libc, this._fd, this._path);

  final _Libc _libc;
  final int _fd;
  final String _path;
  final _input = StreamController<Uint8List>();
  final _pending = <Uint8List>[];
  Timer? _retry;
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
        case ('lost', final int errno):
          _lost(errno);
        case 'stopped':
          if (!stopped.isCompleted) stopped.complete();
          port.close();
      }
    });
    _reader = await Isolate.spawn(_readLoop, (port.sendPort, _fd, _libc.flavor), debugName: 'serial reader');
    _toReader = await ready.future;
  }

  void _lost(int errno) {
    if (_closed || _input.isClosed) return;
    _input.addError(
      AppException(
        FailureKind.disconnected,
        'The serial port $_path went away.',
        hint: 'Check the cable and the adapter, then reconnect. (error $errno)',
      ),
    );
    unawaited(_input.close());
  }

  @override
  void write(List<int> bytes) {
    if (_closed || bytes.isEmpty) return;
    _pending.add(Uint8List.fromList(bytes));
    _flush();
  }

  void _flush() {
    _retry?.cancel();
    _retry = null;
    while (_pending.isNotEmpty && !_closed) {
      final chunk = _pending.first;
      final buf = malloc<Uint8>(chunk.length);
      final int n;
      try {
        buf.asTypedList(chunk.length).setAll(0, chunk);
        n = _libc.write(_fd, buf.cast(), chunk.length);
      } finally {
        malloc.free(buf);
      }
      if (n == chunk.length) {
        _pending.removeAt(0);
      } else if (n > 0) {
        _pending[0] = Uint8List.sublistView(chunk, n);
      } else {
        final errno = _libc.errno();
        if (errno == _libc.eagain || errno == 4) {
          // The output buffer is full (flow control): try again shortly.
          _retry = Timer(const Duration(milliseconds: 10), _flush);
          return;
        }
        _pending.clear();
        _lost(errno);
        return;
      }
    }
  }

  bool _modem(int bit, bool on, {bool quiet = false}) {
    if (_closed) return false;
    final value = calloc<Int32>()..value = bit;
    try {
      final ok = _libc.ioctlPtr(_fd, on ? _libc.tiocmbis : _libc.tiocmbic, value.cast()) == 0;
      if (!ok && !quiet) {
        throw AppException(FailureKind.unsupported, 'The port $_path does not let the app set its control lines.');
      }
      return ok;
    } finally {
      calloc.free(value);
    }
  }

  @override
  void setDtr(bool on) => _modem(_libc.tiocmDtr, on);

  @override
  void setRts(bool on) => _modem(_libc.tiocmRts, on);

  @override
  Future<void> sendBreak() async {
    if (_closed) return;
    if (_libc.ioctlNoArg(_fd, _libc.tiocsbrk) != 0) {
      throw AppException(FailureKind.unsupported, 'The port $_path cannot send a break.');
    }
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (!_closed) _libc.ioctlNoArg(_fd, _libc.tioccbrk);
  }

  @override
  Future<void> close() async {
    if (_closed) return;
    _closed = true;
    _retry?.cancel();
    _pending.clear();
    // The reader must stop polling before the descriptor is closed, or it
    // could read from whatever opens next under the same number.
    _toReader?.send('stop');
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
    // Give up exclusive use (TIOCNXCL) before closing: a device whose tty
    // outlives this descriptor (a pty, or one another program also holds)
    // would otherwise refuse every later open by a normal user.
    _libc.ioctlNoArg(_fd, _libc.tiocnxcl);
    _libc.close(_fd);
    if (!_input.isClosed) unawaited(_input.close());
  }
}

/// The reader isolate: polls the port every 100 ms at most and sends what
/// it reads, until told to stop or the port goes away.
Future<void> _readLoop((SendPort, int, PosixFlavor) args) async {
  final (out, fd, flavor) = args;
  final libc = _Libc.instance(flavor);
  final control = ReceivePort();
  var stop = false;
  control.listen((_) => stop = true);
  out.send(control.sendPort);
  final pfd = calloc<Uint8>(8);
  final buf = calloc<Uint8>(4096);
  final data = ByteData.sublistView(pfd.asTypedList(8));
  try {
    while (!stop) {
      data.setInt32(0, fd, Endian.host);
      data.setInt16(4, 0x1, Endian.host); // POLLIN
      data.setInt16(6, 0, Endian.host);
      final ready = libc.poll(pfd.cast(), 1, 100);
      if (ready > 0) {
        final revents = data.getInt16(6, Endian.host);
        if (revents & 0x20 != 0) {
          // POLLNVAL: the descriptor is no longer open.
          out.send(('lost', 9));
          break;
        }
        final n = libc.read(fd, buf.cast(), 4096);
        if (n > 0) {
          out.send(TransferableTypedData.fromList([Uint8List.fromList(buf.asTypedList(n))]));
        } else if (n == 0) {
          // End of file on a tty: the line hung up (a pty's other end
          // closed, an adapter unplugged).
          out.send(('lost', 0));
          break;
        } else {
          final errno = libc.errno();
          if (errno != libc.eagain && errno != 4) {
            out.send(('lost', errno));
            break;
          }
        }
      } else if (ready < 0) {
        final errno = libc.errno();
        if (errno != 4) {
          out.send(('lost', errno));
          break;
        }
      }
      // Lets the stop message in.
      await Future<void>.delayed(Duration.zero);
    }
    // Wait for the stop before saying so, so close() never misses it.
    while (!stop) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
  } finally {
    calloc
      ..free(pfd)
      ..free(buf);
    control.close();
    out.send('stopped');
  }
}

typedef _OpenC = Int32 Function(Pointer<Utf8>, Int32);
typedef _OpenD = int Function(Pointer<Utf8>, int);
typedef _IntIntC = Int32 Function(Int32);
typedef _IntIntD = int Function(int);
typedef _RwC = IntPtr Function(Int32, Pointer<Void>, IntPtr);
typedef _RwD = int Function(int, Pointer<Void>, int);
typedef _IoctlPtrC = Int32 Function(Int32, UnsignedLong, VarArgs<(Pointer<Void>,)>);
typedef _IoctlPtrD = int Function(int, int, Pointer<Void>);
typedef _IoctlC = Int32 Function(Int32, UnsignedLong);
typedef _IoctlD = int Function(int, int);
typedef _TcGetC = Int32 Function(Int32, Pointer<Uint8>);
typedef _TcGetD = int Function(int, Pointer<Uint8>);
typedef _TcSetC = Int32 Function(Int32, Int32, Pointer<Uint8>);
typedef _TcSetD = int Function(int, int, Pointer<Uint8>);
typedef _CfSpeedC = Int32 Function(Pointer<Uint8>, UnsignedLong);
typedef _CfSpeedD = int Function(Pointer<Uint8>, int);
typedef _TcFlushC = Int32 Function(Int32, Int32);
typedef _TcFlushD = int Function(int, int);
typedef _PollC = Int32 Function(Pointer<Void>, UnsignedLong, Int32);
typedef _PollD = int Function(Pointer<Void>, int, int);
typedef _ErrnoC = Pointer<Int32> Function();
typedef _ErrnoD = Pointer<Int32> Function();

/// The libc calls and constants used, per system.
class _Libc {
  _Libc._(this.flavor) {
    final lib = DynamicLibrary.process();
    open = lib.lookupFunction<_OpenC, _OpenD>('open');
    close = lib.lookupFunction<_IntIntC, _IntIntD>('close');
    isatty = lib.lookupFunction<_IntIntC, _IntIntD>('isatty');
    read = lib.lookupFunction<_RwC, _RwD>('read');
    write = lib.lookupFunction<_RwC, _RwD>('write');
    ioctlPtr = lib.lookupFunction<_IoctlPtrC, _IoctlPtrD>('ioctl');
    ioctlNoArg = lib.lookupFunction<_IoctlC, _IoctlD>('ioctl');
    tcgetattr = lib.lookupFunction<_TcGetC, _TcGetD>('tcgetattr');
    tcsetattr = lib.lookupFunction<_TcSetC, _TcSetD>('tcsetattr');
    tcflush = lib.lookupFunction<_TcFlushC, _TcFlushD>('tcflush');
    poll = lib.lookupFunction<_PollC, _PollD>('poll');
    if (flavor == PosixFlavor.macos) cfsetspeed = lib.lookupFunction<_CfSpeedC, _CfSpeedD>('cfsetspeed');
    _errno = lib.lookupFunction<_ErrnoC, _ErrnoD>(flavor == PosixFlavor.linux ? '__errno_location' : '__error');
  }

  static final _instances = <PosixFlavor, _Libc>{};
  static _Libc instance(PosixFlavor flavor) => _instances.putIfAbsent(flavor, () => _Libc._(flavor));

  final PosixFlavor flavor;
  late final _OpenD open;
  late final _IntIntD close;
  late final _IntIntD isatty;
  late final _RwD read;
  late final _RwD write;
  late final _IoctlPtrD ioctlPtr;
  late final _IoctlD ioctlNoArg;
  late final _TcGetD tcgetattr;
  late final _TcSetD tcsetattr;
  late final _TcFlushD tcflush;
  late final _PollD poll;
  late final _CfSpeedD cfsetspeed;
  late final _ErrnoD _errno;

  bool get _linux => flavor == PosixFlavor.linux;

  /// errno of the call just made.
  int errno() => _errno().value;

  /// O_RDWR | O_NOCTTY | O_NONBLOCK | O_CLOEXEC.
  int get openFlags => _linux ? 0x2 | 0x100 | 0x800 | 0x80000 : 0x2 | 0x20000 | 0x4 | 0x1000000;
  int get eagain => _linux ? 11 : 35;
  int get tcioflush => _linux ? 2 : 3;
  int get tiocexcl => _linux ? 0x540C : 0x2000740D;
  int get tiocnxcl => _linux ? 0x540D : 0x2000740E;
  int get tiocmbis => _linux ? 0x5416 : 0x8004746C;
  int get tiocmbic => _linux ? 0x5417 : 0x8004746B;
  int get tiocsbrk => _linux ? 0x5427 : 0x2000747B;
  int get tioccbrk => _linux ? 0x5428 : 0x2000747A;
  int get tiocmDtr => 0x002;
  int get tiocmRts => 0x004;

  /// Linux TCGETS2 / TCSETS2 (`struct termios2`, 44 bytes).
  int get tcgets2 => 0x802C542A;
  int get tcsets2 => 0x402C542B;

  /// macOS IOSSIOSPEED (`_IOW('T', 2, speed_t)`).
  int get iossiospeed => 0x80085402;
}

/// The serial driver of this computer, or null where serial ports are not
/// supported (Android, iOS).
SerialDriver? posixSerialDriver() {
  if (Platform.isLinux) return PosixSerialDriver(PosixFlavor.linux);
  if (Platform.isMacOS) return PosixSerialDriver(PosixFlavor.macos);
  return null;
}
