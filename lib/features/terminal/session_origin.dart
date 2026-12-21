import '../../domain/entities/endpoint.dart';
import '../../domain/protocols/protocol.dart';
import '../ssh/ssh_target.dart';
import 'workspace_model.dart';

/// What a split pane (or "New tab on this connection") of a session opens.
enum SplitStrategy {
  /// A second shell on the same SSH connection: no second login.
  shareConnection,

  /// A new session to the same place, with its own connection (Telnet).
  newSession,

  /// Nothing: the place takes one session at a time (a serial port).
  none,
}

/// Where a terminal session goes: what the tab, the status bar and the saved
/// layout say about it, and how it splits.
sealed class SessionOrigin {
  const SessionOrigin();

  /// The tab title before the remote program sets one.
  String get label;

  /// Shown while connecting ("Connecting to …") and to snippets.
  String get address;

  /// The status bar's segments, after the status itself.
  List<String> get statusParts;

  SplitStrategy get splitStrategy;

  /// Whether typed text travels encrypted. The UI warns when it does not.
  bool get encrypted;

  /// A short warning for the tab and the status bar ("Not encrypted"), or
  /// null when there is nothing to warn about. A serial cable on this
  /// computer is not a network, so it gets none.
  String? get securityWarning => null;

  /// The warning written as the terminal's first line, or null.
  String? get securityNote => null;

  /// Whether a pane restored from the saved layout waits for the user to
  /// press Connect rather than connecting by itself. A serial port may now
  /// be another device, or in use.
  bool get connectsOnRestore => true;

  /// The terminal profile (font, colours, scrollback) to use; null for the
  /// default.
  String? get terminalProfileId => null;

  /// Typed into the shell once it opens; empty for none.
  String get startupCommand => '';

  /// The host named in the error log when the session fails.
  String get logHost;

  /// The saved connection or endpoint the layout restores this pane from;
  /// null when the pane is not restored (quick connect).
  String? get savedId;

  /// The pane that shows this session in the saved layout.
  PaneLeaf leaf(String id, String sessionId);
}

/// A shell on an SSH server.
final class SshOrigin extends SessionOrigin {
  const SshOrigin(this.target);
  final SshTarget target;

  @override
  String get label => target.label;
  @override
  String get address => target.address;
  @override
  List<String> get statusParts => [
    '${target.username}@${target.host}',
    if (target.port != 22) 'port ${target.port}',
    if (target.jumpChain.isNotEmpty) 'via ${target.jumpChain.map((j) => j.host).join(' → ')}',
  ];
  @override
  SplitStrategy get splitStrategy => SplitStrategy.shareConnection;
  @override
  bool get encrypted => true;
  @override
  String? get terminalProfileId => target.terminalProfileId;
  @override
  String get startupCommand => target.startupCommand;
  @override
  String get logHost => target.host;
  @override
  String? get savedId => target.profileId;
  @override
  PaneLeaf leaf(String id, String sessionId) => PaneLeaf(id, sessionId, profileId: target.profileId);
}

/// A Telnet line or a serial port saved as an [Endpoint].
final class EndpointOrigin extends SessionOrigin {
  const EndpointOrigin(this.endpoint);
  final Endpoint endpoint;

  bool get isSerial => endpoint.protocol == ProtocolRegistry.serial.id;

  /// Whether a Telnet line goes through a saved SSH connection.
  bool get throughSsh => !isSerial && (endpoint.viaConnectionId != null || endpoint.telnet.throughSsh);

  @override
  String get label => endpoint.name;
  @override
  String get address => isSerial ? endpoint.host : '${endpoint.host}:${endpoint.effectivePort}';
  @override
  List<String> get statusParts => isSerial
      ? ['Serial', endpoint.host, endpoint.serial.summary]
      : ['Telnet', '${endpoint.host}:${endpoint.effectivePort}', 'Not encrypted'];
  @override
  SplitStrategy get splitStrategy => isSerial ? SplitStrategy.none : SplitStrategy.newSession;
  @override
  bool get encrypted => false;
  @override
  String? get securityWarning => isSerial ? null : 'Not encrypted';
  @override
  String? get securityNote {
    if (isSerial) return null;
    if (throughSsh) {
      return 'Telnet is not encrypted. This line goes through an SSH connection, so only the hop from that '
          'server to the device can be read by others.';
    }
    return 'Telnet is not encrypted: anyone on the network path can read everything typed here, passwords '
        'included.';
  }

  @override
  bool get connectsOnRestore => !isSerial;
  @override
  String get logHost => endpoint.host;
  @override
  String? get savedId => endpoint.id;
  @override
  PaneLeaf leaf(String id, String sessionId) =>
      PaneLeaf(id, sessionId, kind: PaneKind.endpoint, endpointId: endpoint.id);
}
