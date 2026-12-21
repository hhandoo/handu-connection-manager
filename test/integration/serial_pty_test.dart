@Tags(['integration'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/domain/entities/endpoint.dart';
import 'package:handu_link/features/terminal/backends/serial/serial_backend.dart';
import 'package:handu_link/features/terminal/backends/serial/serial_posix.dart';
import 'package:handu_link/features/terminal/backends/serial/serial_settings.dart';
import 'package:handu_link/features/terminal/backends/terminal_backend.dart';

import '../support/pty_pair.dart';

/// The POSIX serial driver against a pseudo-terminal pair: the test plays
/// the device on the master side, the driver opens the slave as it would
/// /dev/ttyUSB0.
void main() {
  if (!PtyPair.available) {
    test('serial port over a pty pair', () {}, skip: 'needs Linux');
    return;
  }

  late PtyPair pty;
  final driver = PosixSerialDriver(PosixFlavor.linux);

  setUp(() => pty = PtyPair.open());
  tearDown(() => pty.close());

  Future<String> collect(Stream<Uint8List> input, String until) async {
    final out = StringBuffer();
    await for (final chunk in input.timeout(const Duration(seconds: 5))) {
      out.write(latin1.decode(chunk));
      if (out.toString().contains(until)) break;
    }
    return out.toString();
  }

  test('opens the port raw at the saved speed, reads and writes bytes unchanged', () async {
    final link = await driver.open(pty.devicePath, const SerialEndpointOptions(baudRate: 115200));
    addTearDown(link.close);
    final input = link.input.asBroadcastStream();

    // What the line is set to, as the system reports it. The test may read
    // it although the port is held exclusively only because it runs as
    // root; otherwise TIOCEXCL keeps stty out, which is checked instead.
    final stty = await Process.run('stty', ['-F', pty.devicePath, '-a']);
    if (stty.exitCode == 0) {
      final settings = stty.stdout as String;
      expect(settings, contains('speed 115200 baud'));
      expect(settings, contains('cs8'));
      for (final flag in [
        '-parenb',
        '-cstopb',
        '-crtscts',
        '-icanon',
        '-echo',
        '-isig',
        '-icrnl',
        '-opost',
        'clocal',
      ]) {
        expect(settings.split(RegExp(r'\s+')), contains(flag), reason: flag);
      }
    } else {
      expect(stty.stderr, contains('busy'));
    }

    // Raw: no CR/LF translation, no echo, 0xFF and NUL pass through.
    link.write([0x41, 0x0d, 0x00, 0xff, 0x42]);
    final sent = await pty.read(min: 5);
    expect(sent, [0x41, 0x0d, 0x00, 0xff, 0x42]);

    pty.write(latin1.encode('READY\r\n'));
    expect(await collect(input, 'READY\r\n'), 'READY\r\n');

    // A big write goes out whole.
    final big = List<int>.generate(20000, (i) => 0x30 + i % 10);
    link.write(big);
    final got = await pty.read(min: big.length, timeout: const Duration(seconds: 10));
    expect(got.length, big.length);
    expect(got, big);
  });

  test('a break succeeds on a pty; modem lines it does not have are refused with a message', () async {
    final link = await driver.open(pty.devicePath, const SerialEndpointOptions());
    addTearDown(link.close);
    await link.sendBreak();
    expect(
      () => link.setDtr(true),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.unsupported)),
    );
  });

  test('the backend shows the device, maps Enter and ends as lost when the device goes away', () async {
    final backend = SerialBackend(
      driver: driver,
      port: pty.devicePath,
      options: const SerialEndpointOptions(baudRate: 9600, enterKey: EnterKey.crlf),
    );
    await backend.open(size: () => (80, 24));
    final out = StringBuffer();
    backend.output.listen(out.write);
    backend.write('show version\r');
    expect(utf8.decode(await pty.read(min: 14)), 'show version\r\n');
    pty.write(utf8.encode('Router v1 — ok\r\n'));
    final deadline = DateTime.now().add(const Duration(seconds: 5));
    while (!out.toString().contains('ok') && DateTime.now().isBefore(deadline)) {
      await Future<void>.delayed(const Duration(milliseconds: 20));
    }
    expect(out.toString(), 'Router v1 — ok\r\n');

    pty.close();
    final end = await backend.done.timeout(const Duration(seconds: 5));
    expect(end, isA<Lost>());
    await backend.close();
  });

  test('any rate and 2 stop bits with software flow control reach the line', () async {
    final link = await driver.open(
      pty.devicePath,
      const SerialEndpointOptions(
        baudRate: 250000,
        stopBits: SerialStopBits.two,
        flowControl: SerialFlowControl.xonXoff,
      ),
    );
    addTearDown(link.close);
    // A rate with no Bxxx code: BOTHER with the number itself (termios2).
    final speed = _ospeed(pty.devicePath);
    if (speed != null) expect(speed, 250000);
    final stty = await Process.run('stty', ['-F', pty.devicePath, '-a']);
    if (stty.exitCode != 0) return;
    final flags = (stty.stdout as String).split(RegExp(r'\s+'));
    // A pty forces 8 data bits and no parity, so those are checked in the
    // unit tests of the flag mapping instead.
    expect(flags, containsAll(['cstopb', 'ixon', 'ixoff', '-crtscts', 'clocal', 'cread']));
  });

  test('closing stops the reader and frees the port for the next open', () async {
    for (var i = 0; i < 3; i++) {
      final link = await driver.open(pty.devicePath, const SerialEndpointOptions(baudRate: 57600));
      link.write([0x31 + i]);
      expect(await pty.read(min: 1), [0x31 + i]);
      await link.close();
      await link.close();
    }
  });

  test('the port is exclusive while open and released on close', () async {
    final link = await driver.open(pty.devicePath, const SerialEndpointOptions(baudRate: 9600));
    final before = _exclusive(pty.devicePath);
    await link.close();
    final after = _exclusive(pty.devicePath);
    // Without root a second open of an exclusive port is refused, which is
    // what the driver wants while it holds the port.
    if (before != null) expect(before, isTrue);
    // After close a normal user must be able to open it again: a pty's tty
    // outlives the descriptor, so the flag must be cleared, not left set.
    expect(after, isFalse);
  });

  test('wrong names, missing ports and settings the system lacks are refused', () async {
    await expectLater(
      driver.open('/etc/passwd', const SerialEndpointOptions()),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.validation)),
    );
    await expectLater(
      driver.open('/dev/null', const SerialEndpointOptions()),
      throwsA(isA<AppException>().having((e) => e.message, 'message', contains('not a serial port'))),
    );
    await expectLater(
      driver.open('/dev/ttyDOESNOTEXIST9', const SerialEndpointOptions()),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.notFound)),
    );
    await expectLater(
      driver.open(pty.devicePath, const SerialEndpointOptions(stopBits: SerialStopBits.onePointFive)),
      throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.validation)),
    );
  });

  test('the port list of this machine can be read', () async {
    final ports = await driver.list();
    expect(ports.every((p) => p.path.startsWith('/dev/')), isTrue);
  });
}

typedef _OpenC = Int32 Function(Pointer<Utf8>, Int32);
typedef _OpenD = int Function(Pointer<Utf8>, int);
typedef _IoctlC = Int32 Function(Int32, UnsignedLong, VarArgs<(Pointer<Uint8>,)>);
typedef _IoctlD = int Function(int, int, Pointer<Uint8>);
typedef _CloseC = Int32 Function(Int32);
typedef _CloseD = int Function(int);

/// c_ospeed of [path] as Linux's TCGETS2 reports it, or null when the port
/// cannot be opened a second time (TIOCEXCL holds unless the test runs as
/// root).
int? _ospeed(String path) {
  final libc = DynamicLibrary.process();
  final open = libc.lookupFunction<_OpenC, _OpenD>('open');
  final ioctl = libc.lookupFunction<_IoctlC, _IoctlD>('ioctl');
  final close = libc.lookupFunction<_CloseC, _CloseD>('close');
  final name = path.toNativeUtf8();
  final t = calloc<Uint8>(64);
  try {
    final fd = open(name, 0x2 | 0x100 | 0x800);
    if (fd < 0) return null;
    try {
      if (ioctl(fd, 0x802C542A, t) != 0) return null;
      return ByteData.sublistView(t.asTypedList(44)).getUint32(40, Endian.host);
    } finally {
      close(fd);
    }
  } finally {
    calloc.free(name);
    calloc.free(t);
  }
}

/// Whether [path] is in exclusive mode (Linux TIOCGEXCL), or null when it
/// cannot be opened to ask (exclusive, and the test is not root).
bool? _exclusive(String path) {
  final libc = DynamicLibrary.process();
  final open = libc.lookupFunction<_OpenC, _OpenD>('open');
  final ioctl = libc.lookupFunction<_IoctlC, _IoctlD>('ioctl');
  final close = libc.lookupFunction<_CloseC, _CloseD>('close');
  final name = path.toNativeUtf8();
  final value = calloc<Uint8>(4);
  try {
    final fd = open(name, 0x2 | 0x100 | 0x800);
    if (fd < 0) return null;
    try {
      if (ioctl(fd, 0x80045440, value) != 0) return null;
      return ByteData.sublistView(value.asTypedList(4)).getInt32(0, Endian.host) != 0;
    } finally {
      close(fd);
    }
  } finally {
    calloc.free(name);
    calloc.free(value);
  }
}
