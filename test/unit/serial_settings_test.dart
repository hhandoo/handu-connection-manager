import 'dart:async';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:handu_link/core/errors/app_exception.dart';
import 'package:handu_link/domain/entities/endpoint.dart';
import 'package:handu_link/features/terminal/backends/serial/serial_backend.dart';
import 'package:handu_link/features/terminal/backends/serial/serial_port.dart';
import 'package:handu_link/features/terminal/backends/serial/serial_scanner.dart';
import 'package:handu_link/features/terminal/backends/serial/serial_settings.dart';
import 'package:handu_link/features/terminal/backends/serial/serial_windows.dart';
import 'package:handu_link/features/terminal/backends/terminal_backend.dart';

/// A `/dev` and `/sys` held in maps.
class _FakeFs implements SerialFileSystem {
  _FakeFs({this.dirs = const {}, this.links = const {}, this.files = const {}, this.existing = const {}});
  final Map<String, List<String>> dirs;
  final Map<String, String> links;
  final Map<String, String> files;
  final Set<String> existing;

  @override
  List<String> list(String dir) => List.of(dirs[dir] ?? const []);
  @override
  String? resolveLink(String path) => links[path];
  @override
  String? read(String path) => files[path];
  @override
  bool exists(String path) => existing.contains(path) || links.containsKey(path) || files.containsKey(path);
}

class _FakeLink implements SerialLink {
  // ignore: close_sinks
  final input0 = StreamController<Uint8List>();
  final written = <int>[];
  final calls = <String>[];
  bool closed = false;
  bool refuseModem = false;

  @override
  Stream<Uint8List> get input => input0.stream;
  @override
  void write(List<int> bytes) => written.addAll(bytes);
  @override
  void setDtr(bool on) {
    if (refuseModem) throw AppException(FailureKind.unsupported, 'no modem lines');
    calls.add('dtr $on');
  }

  @override
  void setRts(bool on) => calls.add('rts $on');
  @override
  Future<void> sendBreak() async => calls.add('break');
  @override
  Future<void> close() async => closed = true;
}

class _FakeDriver implements SerialDriver {
  final link = _FakeLink();
  final opened = <(String, SerialEndpointOptions)>[];
  AppException? failure;

  @override
  bool isPortName(String name) => name.startsWith('/dev/');
  @override
  Future<List<SerialPortInfo>> list() async => const [];
  @override
  Future<SerialLink> open(String name, SerialEndpointOptions options) async {
    final f = failure;
    if (f != null) throw f;
    opened.add((name, options));
    return link;
  }
}

void main() {
  group('termios', () {
    const linuxRaw = (iflag: 0x500, oflag: 0x5, cflag: 0xbf, lflag: 0x8a3b);

    test('8N1 at any baud rate on Linux: raw, receiver on, BOTHER', () {
      final f = TermiosFlags.linux;
      final w = termiosFor(linuxRaw, const SerialEndpointOptions(baudRate: 250000), PosixFlavor.linux);
      expect(w.cflag & f.csize, f.cs8);
      expect(w.cflag & f.parenb, 0);
      expect(w.cflag & f.cstopb, 0);
      expect(w.cflag & f.crtscts, 0);
      expect(w.cflag & (f.cread | f.clocal), f.cread | f.clocal);
      expect(w.cflag & 0x100F, f.bother, reason: 'the speed is in c_ispeed/c_ospeed');
      expect(w.cflag & 0x100F0000, 0, reason: 'the input speed follows the output speed');
      final std = termiosFor(linuxRaw, const SerialEndpointOptions(baudRate: 115200), PosixFlavor.linux);
      expect(std.cflag & 0x100F, 0x1002, reason: 'B115200, so older termios readers see the rate');
      expect(
        termiosFor(linuxRaw, const SerialEndpointOptions(), PosixFlavor.linux).cflag & 0x100F,
        0xd,
        reason: 'B9600',
      );
      expect(w.lflag & (f.icanon | f.echo | f.isig | f.iexten), 0);
      expect(w.iflag & (f.icrnl | f.ixon | f.ixoff), 0);
      expect(w.oflag & f.opost, 0);
    });

    test('parity, data bits, stop bits and flow control map to their flags', () {
      final f = TermiosFlags.linux;
      TermiosWords of(SerialEndpointOptions o) => termiosFor(linuxRaw, o, PosixFlavor.linux);
      final e71 = of(const SerialEndpointOptions(dataBits: 7, parity: SerialParity.even));
      expect(e71.cflag & f.csize, f.cs7);
      expect(e71.cflag & (f.parenb | f.parodd), f.parenb);
      final o52 = of(const SerialEndpointOptions(dataBits: 5, parity: SerialParity.odd, stopBits: SerialStopBits.two));
      expect(o52.cflag & f.csize, f.cs5);
      expect(o52.cflag & (f.parenb | f.parodd), f.parenb | f.parodd);
      expect(o52.cflag & f.cstopb, f.cstopb);
      final mark = of(const SerialEndpointOptions(parity: SerialParity.mark));
      expect(mark.cflag & (f.parenb | f.parodd | f.cmspar), f.parenb | f.parodd | f.cmspar);
      final space = of(const SerialEndpointOptions(parity: SerialParity.space));
      expect(space.cflag & (f.parenb | f.parodd | f.cmspar), f.parenb | f.cmspar);
      final hw = of(const SerialEndpointOptions(flowControl: SerialFlowControl.rtsCts));
      expect(hw.cflag & f.crtscts, f.crtscts);
      final sw = of(const SerialEndpointOptions(flowControl: SerialFlowControl.xonXoff));
      expect(sw.iflag & (f.ixon | f.ixoff), f.ixon | f.ixoff);
      expect(sw.cflag & f.crtscts, 0);
    });

    test('macOS uses its own flag values and RTS/CTS in both directions', () {
      final f = TermiosFlags.macos;
      final w = termiosFor(
        (iflag: 0, oflag: 0, cflag: 0, lflag: 0),
        const SerialEndpointOptions(dataBits: 7, flowControl: SerialFlowControl.rtsCts),
        PosixFlavor.macos,
      );
      expect(w.cflag & f.csize, 0x200);
      expect(w.cflag & 0x30000, 0x30000);
      expect(w.cflag & f.cread, 0x800);
    });

    test('the struct layouts match the system headers', () {
      // struct termios2 on Linux: 4 x u32, c_line, c_cc[19], 2 x u32.
      expect(TermiosLayout.linux.size, 4 * 4 + 1 + 19 + 2 * 4);
      expect(TermiosLayout.linux.ispeed, TermiosLayout.linux.cc + 19);
      // struct termios on 64-bit macOS: 4 x unsigned long, c_cc[20], padding, 2 x unsigned long.
      expect(TermiosLayout.macos.size, 4 * 8 + 20 + 4 + 2 * 8);
      expect(TermiosLayout.macos.ispeed % 8, 0);
      expect(TermiosLayout.of(PosixFlavor.linux), same(TermiosLayout.linux));
    });

    test('lines a system cannot set up are refused before opening', () {
      void bad(SerialEndpointOptions o, {bool windows = false, PosixFlavor? flavor}) => expect(
        () => checkSerialOptions(o, windows: windows, flavor: flavor),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.validation)),
      );
      bad(const SerialEndpointOptions(stopBits: SerialStopBits.onePointFive), flavor: PosixFlavor.linux);
      bad(const SerialEndpointOptions(parity: SerialParity.mark), flavor: PosixFlavor.macos);
      bad(const SerialEndpointOptions(stopBits: SerialStopBits.onePointFive), windows: true);
      bad(const SerialEndpointOptions(baudRate: 10), flavor: PosixFlavor.linux);
      checkSerialOptions(
        const SerialEndpointOptions(dataBits: 5, stopBits: SerialStopBits.onePointFive),
        windows: true,
      );
      checkSerialOptions(const SerialEndpointOptions(parity: SerialParity.space), windows: false);
    });
  });

  group('Windows DCB', () {
    test('7E1 with RTS/CTS: handshake RTS, CTS out flow, DTR as asked', () {
      final d = dcbFor(
        const SerialEndpointOptions(
          baudRate: 19200,
          dataBits: 7,
          parity: SerialParity.even,
          flowControl: SerialFlowControl.rtsCts,
          dtr: false,
        ),
      );
      expect(d.baudRate, 19200);
      expect(d.byteSize, 7);
      expect(d.parity, 2);
      expect(d.stopBits, 0);
      expect(d.fParity, 1);
      expect(d.fOutxCtsFlow, 1);
      expect(d.fRtsControl, 2);
      expect(d.fDtrControl, 0);
      expect([d.fOutX, d.fInX], [0, 0]);
      expect(d.fBinary, 1);
    });

    test('XON/XOFF, mark parity and 1.5 stop bits', () {
      final d = dcbFor(
        const SerialEndpointOptions(
          dataBits: 5,
          parity: SerialParity.mark,
          stopBits: SerialStopBits.onePointFive,
          flowControl: SerialFlowControl.xonXoff,
          rts: false,
        ),
      );
      expect(d.parity, 3);
      expect(d.stopBits, 1);
      expect([d.fOutX, d.fInX], [1, 1]);
      expect([d.xonChar, d.xoffChar], [0x11, 0x13]);
      expect(d.fRtsControl, 0);
      expect(dcbFor(const SerialEndpointOptions(stopBits: SerialStopBits.two)).stopBits, 2);
      expect(dcbFor(const SerialEndpointOptions(parity: SerialParity.space)).parity, 4);
    });

    test('registry device names say what the port is', () {
      expect(windowsPortDescription(r'\Device\VCP0'), 'FTDI USB serial');
      expect(windowsPortDescription(r'\Device\Silabser0'), 'Silicon Labs CP210x');
      expect(windowsPortDescription(r'\Device\USBSER000'), 'USB CDC (modem class)');
      expect(windowsPortDescription(r'\Device\Serial0'), 'Built-in serial port');
      expect(windowsPortDescription(r'\Device\Unknown7'), '');
    });
  });

  group('port names', () {
    test('only COM ports on Windows, only /dev paths elsewhere', () {
      expect(isSerialPortName('COM3', windows: true), isTrue);
      expect(isSerialPortName(r'\\.\COM12', windows: true), isTrue);
      expect(isSerialPortName('com1', windows: true), isTrue);
      expect(isSerialPortName('COM0', windows: true), isFalse);
      expect(isSerialPortName(r'C:\file.txt', windows: true), isFalse);
      expect(isSerialPortName('/dev/ttyUSB0', windows: false), isTrue);
      expect(isSerialPortName('/dev/../etc/passwd', windows: false), isFalse);
      expect(isSerialPortName('/etc/passwd', windows: false), isFalse);
      expect(isSerialPortName('/dev/tty\x00', windows: false), isFalse);
      expect(serialOpenPath('com10', windows: true), r'\\.\COM10');
      expect(serialOpenPath(r'\\.\COM3', windows: true), r'\\.\COM3');
      expect(serialOpenPath('/dev/ttyS0', windows: false), '/dev/ttyS0');
    });
  });

  group('scanner', () {
    test('Linux: stable by-id names first, then real UARTs; placeholders are skipped', () {
      final fs = _FakeFs(
        dirs: {
          '/dev/serial/by-id': ['usb-FTDI_FT232R_USB_UART_A50285BI-if00-port0'],
          '/sys/class/tty': ['ttyS10', 'ttyS2', 'ttyUSB0', 'ttyACM0', 'tty1', 'ttyS3'],
        },
        links: {
          '/dev/serial/by-id/usb-FTDI_FT232R_USB_UART_A50285BI-if00-port0': '/dev/ttyUSB0',
          '/sys/class/tty/ttyACM0/device/driver': '/sys/bus/usb/drivers/cdc_acm',
          '/sys/class/tty/ttyS2/device/driver': '/sys/bus/platform/drivers/serial8250',
        },
        files: {
          '/sys/class/tty/ttyS2/type': '4\n',
          '/sys/class/tty/ttyS3/type': '0\n',
          '/sys/class/tty/ttyS10/type': '4',
        },
        existing: {
          '/sys/class/tty/ttyS2/device',
          '/sys/class/tty/ttyS3/device',
          '/sys/class/tty/ttyS10/device',
          '/sys/class/tty/ttyUSB0/device',
          '/sys/class/tty/ttyACM0/device',
          '/dev/ttyS2',
          '/dev/ttyS3',
          '/dev/ttyS10',
          '/dev/ttyUSB0',
          '/dev/ttyACM0',
        },
      );
      final ports = scanLinuxSerialPorts(fs);
      expect(ports.map((p) => p.path), [
        '/dev/serial/by-id/usb-FTDI_FT232R_USB_UART_A50285BI-if00-port0',
        '/dev/ttyACM0',
        '/dev/ttyS2',
        '/dev/ttyS10',
      ]);
      expect(ports.first.device, '/dev/ttyUSB0');
      expect(ports.first.description, 'FTDI FT232R USB UART');
      expect(ports.first.label, contains('/dev/ttyUSB0'));
      expect(ports[1].description, 'USB CDC (modem class)');
      expect(ports[2].description, 'Built-in serial port');
    });

    test('macOS: call-out devices only, described', () {
      final fs = _FakeFs(
        dirs: {
          '/dev': ['tty.usbserial-1410', 'cu.usbserial-1410', 'cu.Bluetooth-Incoming-Port', 'null', 'cu.usbmodem14201'],
        },
      );
      final ports = scanMacosSerialPorts(fs);
      expect(ports.map((p) => p.path), [
        '/dev/cu.Bluetooth-Incoming-Port',
        '/dev/cu.usbmodem14201',
        '/dev/cu.usbserial-1410',
      ]);
      expect(ports.last.description, 'USB serial adapter');
      expect(ports[1].description, 'USB modem (CDC)');
    });

    test('an empty system lists nothing', () {
      expect(scanLinuxSerialPorts(_FakeFs()), isEmpty);
      expect(scanMacosSerialPorts(_FakeFs()), isEmpty);
    });
  });

  group('serial backend', () {
    test('opens with the saved settings, maps Enter, echoes when asked, and drives the lines', () async {
      final driver = _FakeDriver();
      final backend = SerialBackend(
        driver: driver,
        port: '/dev/ttyUSB0',
        options: const SerialEndpointOptions(
          baudRate: 115200,
          enterKey: EnterKey.crlf,
          localEcho: LocalEcho.on,
          flowControl: SerialFlowControl.rtsCts,
        ),
      );
      expect([backend.encrypted, backend.supportsSplit, backend.supportsFiles], [false, false, false]);
      final progress = <String>[];
      await backend.open(size: () => (80, 24), onProgress: progress.add);
      expect(progress.single, contains('115200 8N1'));
      expect(driver.opened.single.$1, '/dev/ttyUSB0');
      final out = <String>[];
      final sub = backend.output.listen(out.add);
      backend.write('AT\r');
      expect(driver.link.written, 'AT\r\n'.codeUnits);
      driver.link.input0.add(Uint8List.fromList('OK\r\n'.codeUnits));
      await Future<void>.delayed(Duration.zero);
      expect(out.join(), 'AT\r\nOK\r\n');

      backend.setDtr(false);
      expect(backend.dtr, isFalse);
      await backend.sendBreak();
      expect(driver.link.calls, ['dtr false', 'break']);
      expect(backend.rtsControllable, isFalse);
      expect(() => backend.setRts(false), throwsA(isA<AppException>()));
      driver.link.refuseModem = true;
      expect(() => backend.setDtr(true), throwsA(isA<AppException>()));
      expect(backend.dtr, isFalse, reason: 'a refused change is not shown as made');

      await sub.cancel();
      await backend.close();
      expect(driver.link.closed, isTrue);
      backend.write('more');
      expect(driver.link.written, 'AT\r\n'.codeUnits);
    });

    test('an unplugged adapter ends the session as lost', () async {
      final driver = _FakeDriver();
      final backend = SerialBackend(driver: driver, port: '/dev/ttyACM0', options: const SerialEndpointOptions());
      await backend.open(size: () => (80, 24));
      backend.output.listen((_) {});
      driver.link.input0.addError(AppException(FailureKind.disconnected, 'The serial port went away.'));
      final end = await backend.done;
      expect(end, isA<Lost>().having((l) => l.failure.kind, 'kind', FailureKind.disconnected));
      expect(driver.link.closed, isTrue);
    });

    test('a port that cannot be opened fails with the driver\'s reason', () async {
      final driver = _FakeDriver()..failure = AppException(FailureKind.portInUse, '/dev/ttyUSB0 is in use.');
      final backend = SerialBackend(driver: driver, port: '/dev/ttyUSB0', options: const SerialEndpointOptions());
      await expectLater(
        backend.open(size: () => (80, 24)),
        throwsA(isA<AppException>().having((e) => e.kind, 'kind', FailureKind.portInUse)),
      );
      expect(() => backend.setDtr(true), throwsA(isA<AppException>()));
    });
  });
}
