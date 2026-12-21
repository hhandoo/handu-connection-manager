import 'dart:io';

import '../../../core/errors/app_exception.dart';
import '../../../domain/entities/entities.dart';
import '../../../domain/protocols/protocol.dart';
import '../../ssh/ssh_connection.dart';
import '../../ssh/ssh_connector.dart' show ConnectCancellation, ConnectProgress;
import 'serial/serial_backend.dart';
import 'serial/serial_port.dart';
import 'serial/serial_posix.dart';
import 'serial/serial_windows.dart';
import 'telnet/telnet_backend.dart';
import 'telnet/telnet_route.dart';
import 'terminal_backend.dart';

/// The serial driver of this computer: termios on Linux and macOS, Win32
/// on Windows; null on Android and iOS, where serial ports are not
/// supported.
SerialDriver? platformSerialDriver() {
  if (Platform.isWindows) return const WindowsSerialDriver();
  return posixSerialDriver();
}

/// Connects (or reuses) the saved SSH connection [profileId] for a Telnet
/// line reached through it. Throws [AppException].
typedef SshConnect =
    Future<SshConnection> Function(String profileId, ConnectProgress? onProgress, ConnectCancellation? cancel);

/// Looks up a saved SSH connection's name, for messages; null when it is
/// gone.
typedef SshName = String? Function(String profileId);

/// Makes the terminal backend of a Telnet or serial [Endpoint].
///
/// Returns null for an endpoint this build cannot open: another protocol,
/// or a serial port where there is no [serial] driver.
class EndpointBackends {
  EndpointBackends({required this.serial, required this.sshConnect, required this.sshName});

  final SerialDriver? serial;
  final SshConnect sshConnect;
  final SshName sshName;

  TerminalBackend? call(Endpoint endpoint) {
    if (endpoint.protocol == ProtocolRegistry.telnet.id) {
      return TelnetBackend(route: telnetRoute(endpoint), options: endpoint.telnet);
    }
    if (endpoint.protocol == ProtocolRegistry.serial.id) {
      final driver = serial;
      if (driver == null) return null;
      return SerialBackend(driver: driver, port: endpoint.host, options: endpoint.serial);
    }
    return null;
  }

  /// How a Telnet endpoint is reached. An endpoint meant to go through an
  /// SSH connection never falls back to a direct line: when that
  /// connection was deleted, opening it fails and says so.
  TelnetRoute telnetRoute(Endpoint endpoint) {
    final host = endpoint.host.trim();
    final port = endpoint.effectivePort;
    final via = endpoint.viaConnectionId;
    if (via == null && !endpoint.telnet.throughSsh) return DirectTelnetRoute(host, port);
    if (via == null) return MissingSshTelnetRoute(host, port);
    return SshTelnetRoute(
      host: host,
      port: port,
      viaName: sshName(via) ?? 'SSH connection',
      connect: (onProgress, cancel) => sshConnect(via, onProgress, cancel),
    );
  }
}

/// A Telnet endpoint whose SSH connection was deleted: refused, so the
/// line is never opened directly from this computer instead.
class MissingSshTelnetRoute implements TelnetRoute {
  MissingSshTelnetRoute(this.host, this.port);
  final String host;
  final int port;

  @override
  String get address => host.contains(':') ? '[$host]:$port' : '$host:$port';

  @override
  String? get notice => null;

  @override
  Future<TelnetLink> open({ConnectProgress? onProgress, ConnectCancellation? cancel}) async =>
      throw AppException(
        FailureKind.notFound,
        'The SSH connection this Telnet line goes through no longer exists.',
        hint: 'Edit the endpoint to choose another SSH connection, or to connect directly.',
      );

  @override
  void abort() {}
}
