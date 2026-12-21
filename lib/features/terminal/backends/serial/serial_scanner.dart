import 'dart:io';

import 'serial_port.dart';

/// The few file system reads the port scanners make, so tests can give a
/// fake `/dev` and `/sys`.
abstract class SerialFileSystem {
  /// Names in [dir], or none when it cannot be read.
  List<String> list(String dir);

  /// Where the symbolic link [path] points, made absolute; null when it is
  /// not a link.
  String? resolveLink(String path);

  /// The text of [path], or null.
  String? read(String path);

  bool exists(String path);
}

class RealSerialFileSystem implements SerialFileSystem {
  const RealSerialFileSystem();

  @override
  List<String> list(String dir) {
    try {
      return Directory(dir)
          .listSync(followLinks: false)
          .map((e) => e.uri.pathSegments.where((s) => s.isNotEmpty).last)
          .toList();
    } on Object {
      return <String>[];
    }
  }

  @override
  String? resolveLink(String path) {
    try {
      if (!FileSystemEntity.isLinkSync(path)) return null;
      return File(path).resolveSymbolicLinksSync();
    } on Object {
      return null;
    }
  }

  @override
  String? read(String path) {
    try {
      return File(path).readAsStringSync();
    } on Object {
      return null;
    }
  }

  @override
  bool exists(String path) => FileSystemEntity.typeSync(path, followLinks: false) != FileSystemEntityType.notFound;
}

/// Serial ports on Linux.
///
/// USB adapters are listed by their stable `/dev/serial/by-id/` names
/// (the same adapter keeps its name in any USB port, while `ttyUSB0` can
/// change). Other ports come from `/sys/class/tty`: those with a device
/// behind them, minus the built-in 8250 placeholders the kernel creates
/// with no UART (type 0).
List<SerialPortInfo> scanLinuxSerialPorts(SerialFileSystem fs) {
  final ports = <SerialPortInfo>[];
  final seen = <String>{};
  const byId = '/dev/serial/by-id';
  for (final name in List.of(fs.list(byId))..sort()) {
    final path = '$byId/$name';
    final device = fs.resolveLink(path);
    if (device == null || !seen.add(device)) continue;
    ports.add(SerialPortInfo(path: path, device: device, description: _byIdDescription(name)));
  }
  const sysTty = '/sys/class/tty';
  final names = List.of(fs.list(sysTty))..sort(_naturalOrder);
  for (final name in names) {
    final device = '/dev/$name';
    if (seen.contains(device) || !fs.exists('$sysTty/$name/device')) continue;
    final type = fs.read('$sysTty/$name/type')?.trim();
    if (RegExp(r'^ttyS\d+$').hasMatch(name) && (type == null || type == '0')) continue;
    if (!fs.exists(device)) continue;
    seen.add(device);
    final driver = fs.resolveLink('$sysTty/$name/device/driver')?.split('/').last ?? '';
    ports.add(SerialPortInfo(path: device, device: device, description: _driverDescription(driver)));
  }
  return ports;
}

/// Serial ports on macOS: the call-out devices (`/dev/cu.*`), which open
/// without waiting for a carrier.
List<SerialPortInfo> scanMacosSerialPorts(SerialFileSystem fs) {
  final names = fs.list('/dev').where((n) => n.startsWith('cu.')).toList()..sort();
  return [
    for (final n in names)
      SerialPortInfo(
        path: '/dev/$n',
        device: '/dev/$n',
        description: switch (n) {
          _ when n.contains('usbserial') => 'USB serial adapter',
          _ when n.contains('usbmodem') => 'USB modem (CDC)',
          _ when n.contains('SLAB') => 'Silicon Labs CP210x',
          _ when n.contains('wchusbserial') => 'WCH CH34x',
          _ when n.contains('Bluetooth') => 'Bluetooth',
          _ => '',
        },
      ),
  ];
}

/// `usb-FTDI_FT232R_USB_UART_A50285BI-if00-port0` → `FTDI FT232R USB UART`.
String _byIdDescription(String name) {
  var s = name;
  if (s.startsWith('usb-')) s = s.substring(4);
  s = s.replaceFirst(RegExp(r'-if\d+(-port\d+)?$'), '');
  final parts = s.split('_');
  // The last part is usually the serial number.
  if (parts.length > 2 && RegExp(r'^[0-9A-Za-z]{6,}$').hasMatch(parts.last) && RegExp(r'\d').hasMatch(parts.last)) {
    parts.removeLast();
  }
  return parts.join(' ').trim();
}

String _driverDescription(String driver) => switch (driver) {
  '' => '',
  'ftdi_sio' => 'FTDI USB serial',
  'cp210x' => 'Silicon Labs CP210x',
  'ch341' || 'ch341-uart' => 'WCH CH34x',
  'pl2303' => 'Prolific PL2303',
  'cdc_acm' => 'USB CDC (modem class)',
  'serial8250' || 'dw-apb-uart' => 'Built-in serial port',
  _ => driver,
};

/// `ttyS2` before `ttyS10`.
int _naturalOrder(String a, String b) {
  final ma = RegExp(r'^(.*?)(\d+)$').firstMatch(a);
  final mb = RegExp(r'^(.*?)(\d+)$').firstMatch(b);
  if (ma != null && mb != null && ma.group(1) == mb.group(1)) {
    return int.parse(ma.group(2)!).compareTo(int.parse(mb.group(2)!));
  }
  return a.compareTo(b);
}
