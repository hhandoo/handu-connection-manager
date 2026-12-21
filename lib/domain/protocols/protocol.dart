import 'package:collection/collection.dart';

/// What the app can do over a protocol.
enum ProtocolFeature {
  /// An interactive terminal.
  terminal('Terminal'),

  /// Browsing and transferring files.
  files('Files'),

  /// Port forwarding through the connection.
  tunnel('Port forwarding'),

  /// An on-demand check that the service answers.
  check('Check'),

  /// Opening the address in another application, such as the browser.
  openExternally('Open in browser');

  const ProtocolFeature(this.label);
  final String label;
}

/// Where connections of a protocol are saved.
enum ProtocolStore {
  /// The `connections` table (SSH servers).
  connections,

  /// The `endpoints` table (everything else).
  endpoints,
}

/// A protocol the app knows: its name, default port, whether it is
/// encrypted, and what the app does over it.
///
/// Descriptors are data. The code that speaks a protocol lives in
/// `features/` (SSH in `features/ssh`, checks in `features/protocols`).
class ProtocolDescriptor {
  const ProtocolDescriptor({
    required this.id,
    required this.label,
    required this.defaultPort,
    required this.encrypted,
    required this.features,
    required this.store,
    this.securityNote,
  });

  /// Stable id, stored in the database: never rename one.
  final String id;
  final String label;
  final int defaultPort;

  /// Whether traffic is encrypted in transit.
  final bool encrypted;
  final Set<ProtocolFeature> features;
  final ProtocolStore store;

  /// Shown wherever the protocol is chosen or used, for unencrypted
  /// protocols in particular.
  final String? securityNote;

  bool supports(ProtocolFeature feature) => features.contains(feature);

  @override
  String toString() => 'ProtocolDescriptor($id)';
}

/// The protocols the app supports. New protocols are added here and to
/// docs/PROTOCOL_ARCHITECTURE.md; ids are stored and must never change.
abstract final class ProtocolRegistry {
  static const ssh = ProtocolDescriptor(
    id: 'ssh',
    label: 'SSH',
    defaultPort: 22,
    encrypted: true,
    store: ProtocolStore.connections,
    // SFTP runs over the same SSH connection: it is the files feature.
    features: {ProtocolFeature.terminal, ProtocolFeature.files, ProtocolFeature.tunnel, ProtocolFeature.check},
  );

  static const https = ProtocolDescriptor(
    id: 'https',
    label: 'HTTPS',
    defaultPort: 443,
    encrypted: true,
    store: ProtocolStore.endpoints,
    features: {ProtocolFeature.check, ProtocolFeature.openExternally},
  );

  static const http = ProtocolDescriptor(
    id: 'http',
    label: 'HTTP',
    defaultPort: 80,
    encrypted: false,
    store: ProtocolStore.endpoints,
    features: {ProtocolFeature.check, ProtocolFeature.openExternally},
    securityNote:
        'HTTP is not encrypted: anyone on the network path can read and change the traffic. '
        'Use HTTPS where the service offers it.',
  );

  /// A Telnet session, saved as an endpoint. Its options are
  /// `TelnetEndpointOptions`; [Endpoint.viaConnectionId] may name an SSH
  /// connection to reach it through. Never stores a password.
  static const telnet = ProtocolDescriptor(
    id: 'telnet',
    label: 'Telnet',
    defaultPort: 23,
    encrypted: false,
    store: ProtocolStore.endpoints,
    features: {ProtocolFeature.terminal, ProtocolFeature.check},
    securityNote:
        'Telnet is not encrypted: anyone on the network path can read everything typed, passwords included. '
        'Use SSH where the device offers it, or reach it through an SSH connection.',
  );

  /// A serial line on this computer, saved as an endpoint: [Endpoint.host]
  /// holds the port name (COM3, /dev/ttyUSB0) and the options are
  /// `SerialEndpointOptions`.
  static const serial = ProtocolDescriptor(
    id: 'serial',
    label: 'Serial',
    defaultPort: 0,
    encrypted: false,
    store: ProtocolStore.endpoints,
    features: {ProtocolFeature.terminal},
    securityNote: 'A serial line is not encrypted: anyone with access to the cable or adapter can read it.',
  );

  static const all = <ProtocolDescriptor>[ssh, https, http, telnet, serial];

  /// Protocols saved in the endpoints table.
  static List<ProtocolDescriptor> get endpointProtocols =>
      all.where((p) => p.store == ProtocolStore.endpoints).toList(growable: false);

  static ProtocolDescriptor? byId(String id) => all.firstWhereOrNull((p) => p.id == id);
}
