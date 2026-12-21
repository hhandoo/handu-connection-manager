import 'dart:async';
import 'dart:typed_data';

import '../../../../domain/entities/endpoint.dart';

/// A serial port found on this computer.
class SerialPortInfo {
  const SerialPortInfo({required this.path, required this.device, this.description = ''});

  /// What is saved and opened. On Linux a stable `/dev/serial/by-id/…`
  /// name where the adapter has one, so the same adapter is found after it
  /// is plugged into another USB port.
  final String path;

  /// The device it is now: `/dev/ttyUSB0`, `COM3`.
  final String device;

  /// What it is, when the system says: `FTDI FT232R USB UART`, `cdc_acm`.
  final String description;

  /// For pickers: `COM3 — USB serial (FTDI)`.
  String get label {
    final parts = [if (device != path) device, if (description.isNotEmpty) description];
    return parts.isEmpty ? path : '$path — ${parts.join(', ')}';
  }

  @override
  bool operator ==(Object other) => other is SerialPortInfo && other.path == path;

  @override
  int get hashCode => path.hashCode;
}

/// An open serial port.
abstract class SerialLink {
  /// Bytes received. Listen once. An error or the end means the port went
  /// away (an adapter unplugged).
  Stream<Uint8List> get input;

  /// Queues [bytes] for sending. Never blocks.
  void write(List<int> bytes);

  /// Raises or lowers DTR. Throws an AppException when the device refuses.
  void setDtr(bool on);

  /// Raises or lowers RTS. Throws an AppException when the device refuses.
  void setRts(bool on);

  /// Holds the line in the break state for about a quarter second.
  Future<void> sendBreak();

  /// Closes the port. Safe to call more than once.
  Future<void> close();
}

/// Opens and lists the serial ports of one operating system.
abstract class SerialDriver {
  /// Opens [name] with [options]. Throws AppException, with a hint when the
  /// cause is known (no such port, permission, in use).
  Future<SerialLink> open(String name, SerialEndpointOptions options);

  /// The ports there are now.
  Future<List<SerialPortInfo>> list();

  /// Whether [name] is a port name this system can open.
  bool isPortName(String name);
}

/// The buttons a serial terminal has besides typing.
abstract class SerialControls {
  bool get dtr;
  bool get rts;

  /// RTS is driven by the port itself under RTS/CTS flow control.
  bool get rtsControllable;
  void setDtr(bool on);
  void setRts(bool on);
  Future<void> sendBreak();
}
