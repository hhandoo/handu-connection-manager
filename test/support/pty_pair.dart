import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

typedef _IntInt = Int32 Function(Int32);
typedef _DartIntInt = int Function(int);
typedef _PtsName = Pointer<Uint8> Function(Int32);
typedef _DartPtsName = Pointer<Uint8> Function(int);
typedef _Rw = IntPtr Function(Int32, Pointer<Uint8>, IntPtr);
typedef _DartRw = int Function(int, Pointer<Uint8>, int);
typedef _Malloc = Pointer<Uint8> Function(IntPtr);
typedef _DartMalloc = Pointer<Uint8> Function(int);
typedef _Free = Void Function(Pointer<Uint8>);
typedef _DartFree = void Function(Pointer<Uint8>);
typedef _TcGet = Int32 Function(Int32, Pointer<Uint8>);
typedef _DartTcGet = int Function(int, Pointer<Uint8>);
typedef _TcSet = Int32 Function(Int32, Int32, Pointer<Uint8>);
typedef _DartTcSet = int Function(int, int, Pointer<Uint8>);
typedef _MakeRaw = Void Function(Pointer<Uint8>);
typedef _DartMakeRaw = void Function(Pointer<Uint8>);

/// A pseudo-terminal pair standing in for a serial line in tests (Linux).
///
/// The code under test opens [devicePath] as if it were `/dev/ttyUSB0`;
/// the test plays the device on the other end through [write] and [read].
class PtyPair {
  PtyPair._(this.masterFd, this.devicePath);

  /// The device's end, held by the test (non-blocking).
  final int masterFd;

  /// The path the code under test opens, such as `/dev/pts/7`.
  final String devicePath;
  bool _closed = false;

  static bool get available => Platform.isLinux;

  static final _libc = DynamicLibrary.process();
  static final _openpt = _libc.lookupFunction<_IntInt, _DartIntInt>('posix_openpt');
  static final _grantpt = _libc.lookupFunction<_IntInt, _DartIntInt>('grantpt');
  static final _unlockpt = _libc.lookupFunction<_IntInt, _DartIntInt>('unlockpt');
  static final _ptsname = _libc.lookupFunction<_PtsName, _DartPtsName>('ptsname');
  static final _read = _libc.lookupFunction<_Rw, _DartRw>('read');
  static final _write = _libc.lookupFunction<_Rw, _DartRw>('write');
  static final _close = _libc.lookupFunction<_IntInt, _DartIntInt>('close');
  static final _malloc = _libc.lookupFunction<_Malloc, _DartMalloc>('malloc');
  static final _free = _libc.lookupFunction<_Free, _DartFree>('free');
  static final _tcgetattr = _libc.lookupFunction<_TcGet, _DartTcGet>('tcgetattr');
  static final _tcsetattr = _libc.lookupFunction<_TcSet, _DartTcSet>('tcsetattr');
  static final _cfmakeraw = _libc.lookupFunction<_MakeRaw, _DartMakeRaw>('cfmakeraw');

  // Linux values (x86-64 and arm64).
  static const _oRdwr = 2;
  static const _oNoctty = 0x100;
  static const _oNonblock = 0x800;

  /// Opens a new pair. With [raw] the line discipline passes bytes through
  /// unchanged (no echo, no CR/LF translation), as a serial port would.
  static PtyPair open({bool raw = true}) {
    if (!available) throw UnsupportedError('PtyPair needs Linux');
    final fd = _openpt(_oRdwr | _oNoctty | _oNonblock);
    if (fd < 0) throw StateError('posix_openpt failed');
    if (_grantpt(fd) != 0 || _unlockpt(fd) != 0) {
      _close(fd);
      throw StateError('grantpt/unlockpt failed');
    }
    final name = _ptsname(fd);
    if (name.address == 0) {
      _close(fd);
      throw StateError('ptsname failed');
    }
    final bytes = <int>[];
    for (var i = 0; name[i] != 0 && i < 256; i++) {
      bytes.add(name[i]);
    }
    final pair = PtyPair._(fd, String.fromCharCodes(bytes));
    if (raw) pair.makeRaw();
    return pair;
  }

  /// Switches the line discipline to raw mode (cfmakeraw).
  void makeRaw() {
    // struct termios is 60 bytes on Linux; leave room.
    final termios = _malloc(256);
    try {
      if (_tcgetattr(masterFd, termios) != 0) throw StateError('tcgetattr failed');
      _cfmakeraw(termios);
      if (_tcsetattr(masterFd, 0, termios) != 0) throw StateError('tcsetattr failed');
    } finally {
      _free(termios);
    }
  }

  /// Sends [data] as the device, to the code that opened [devicePath].
  void write(List<int> data) {
    if (data.isEmpty) return;
    final buf = _malloc(data.length);
    try {
      buf.asTypedList(data.length).setAll(0, data);
      var sent = 0;
      while (sent < data.length) {
        final n = _write(masterFd, buf + sent, data.length - sent);
        if (n <= 0) throw StateError('write to the pty failed');
        sent += n;
      }
    } finally {
      _free(buf);
    }
  }

  /// What the code under test has sent so far, waiting up to [timeout] for
  /// at least [min] bytes.
  Future<Uint8List> read({int min = 1, Duration timeout = const Duration(seconds: 5)}) async {
    final out = BytesBuilder();
    final buf = _malloc(4096);
    final deadline = DateTime.now().add(timeout);
    try {
      while (true) {
        final n = _read(masterFd, buf, 4096);
        if (n > 0) {
          out.add(Uint8List.fromList(buf.asTypedList(n)));
          continue;
        }
        if (out.length >= min || DateTime.now().isAfter(deadline)) break;
        await Future<void>.delayed(const Duration(milliseconds: 10));
      }
    } finally {
      _free(buf);
    }
    return out.toBytes();
  }

  void close() {
    if (_closed) return;
    _closed = true;
    _close(masterFd);
  }
}
