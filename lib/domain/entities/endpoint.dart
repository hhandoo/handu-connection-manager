import '../../core/errors/app_exception.dart';
import '../../core/security/redaction.dart';
import '../../core/security/validators.dart';
import '../protocols/protocol.dart';

/// A saved service that is not an SSH server, such as the admin page of a
/// router or the health URL of an internal service.
///
/// [options] holds protocol settings as JSON-safe values and never holds a
/// secret: passwords would live in the OS credential store behind
/// [credentialId] (no protocol uses one yet).
class Endpoint {
  const Endpoint({
    required this.id,
    required this.name,
    required this.protocol,
    this.host = '',
    this.port,
    this.username = '',
    this.credentialId,
    this.viaConnectionId,
    this.groupId,
    this.tags = const [],
    this.options = const {},
    this.description = '',
    this.favorite = false,
    required this.createdAt,
    required this.updatedAt,
    this.lastUsedAt,
  });

  final String id;
  final String name;

  /// A [ProtocolDescriptor.id].
  final String protocol;
  final String host;

  /// Null for the protocol's default port.
  final int? port;
  final String username;
  final String? credentialId;

  /// An SSH connection to reach a Telnet endpoint through.
  final String? viaConnectionId;
  final String? groupId;
  final List<String> tags;
  final Map<String, Object?> options;
  final String description;
  final bool favorite;
  final DateTime createdAt;
  final DateTime updatedAt;
  final DateTime? lastUsedAt;

  ProtocolDescriptor? get descriptor => ProtocolRegistry.byId(protocol);
  int get effectivePort => port ?? descriptor?.defaultPort ?? 0;
  bool get isHttp => protocol == ProtocolRegistry.http.id || protocol == ProtocolRegistry.https.id;
  HttpEndpointOptions get http => HttpEndpointOptions.fromJson(options);
  TelnetEndpointOptions get telnet => TelnetEndpointOptions.fromJson(options);
  SerialEndpointOptions get serial => SerialEndpointOptions.fromJson(options);

  /// The full address of an HTTP or HTTPS endpoint; for other protocols
  /// `telnet://host:port` or `serial:<port name>`, for display.
  Uri get uri {
    if (protocol == ProtocolRegistry.serial.id) return Uri(scheme: 'serial', path: host);
    if (!isHttp) return Uri(scheme: protocol, host: host, port: port);
    final h = host.contains(':') ? '[$host]' : host;
    final p = port == null ? '' : ':$port';
    final path = http.path.startsWith('/') ? http.path : '/${http.path}';
    return Uri.parse('$protocol://$h$p$path');
  }

  Endpoint copyWith({
    String? name,
    String? protocol,
    String? host,
    int? Function()? port,
    String? username,
    String? Function()? credentialId,
    String? Function()? viaConnectionId,
    String? Function()? groupId,
    List<String>? tags,
    Map<String, Object?>? options,
    String? description,
    bool? favorite,
    DateTime? updatedAt,
    DateTime? Function()? lastUsedAt,
  }) => Endpoint(
    id: id,
    name: name ?? this.name,
    protocol: protocol ?? this.protocol,
    host: host ?? this.host,
    port: port != null ? port() : this.port,
    username: username ?? this.username,
    credentialId: credentialId != null ? credentialId() : this.credentialId,
    viaConnectionId: viaConnectionId != null ? viaConnectionId() : this.viaConnectionId,
    groupId: groupId != null ? groupId() : this.groupId,
    tags: tags ?? this.tags,
    options: options ?? this.options,
    description: description ?? this.description,
    favorite: favorite ?? this.favorite,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    lastUsedAt: lastUsedAt != null ? lastUsedAt() : this.lastUsedAt,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'protocol': protocol,
    'host': host,
    'port': port,
    'username': username,
    'credentialId': credentialId,
    'viaConnectionId': viaConnectionId,
    'groupId': groupId,
    'tags': tags,
    'options': options,
    'description': description,
    'favorite': favorite,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  static Endpoint fromJson(Map<String, Object?> j) {
    DateTime date(String key) => DateTime.tryParse((j[key] as String?) ?? '') ?? DateTime.now();
    return Endpoint(
      id: j['id']! as String,
      name: j['name']! as String,
      protocol: j['protocol']! as String,
      host: (j['host'] as String?) ?? '',
      port: (j['port'] as num?)?.toInt(),
      username: (j['username'] as String?) ?? '',
      credentialId: j['credentialId'] as String?,
      viaConnectionId: j['viaConnectionId'] as String?,
      groupId: j['groupId'] as String?,
      tags: ((j['tags'] as List<Object?>?) ?? const []).whereType<String>().toList(),
      options: Map<String, Object?>.of((j['options'] as Map<String, Object?>?) ?? const {}),
      description: (j['description'] as String?) ?? '',
      favorite: (j['favorite'] as bool?) ?? false,
      createdAt: date('createdAt'),
      updatedAt: date('updatedAt'),
    );
  }
}

/// Settings of an HTTP or HTTPS endpoint.
class HttpEndpointOptions {
  const HttpEndpointOptions({this.path = '/', this.pinnedCertificate});

  /// Path and query, starting with `/`, percent-encoded as typed.
  final String path;

  /// SHA-256 of the certificate (DER) the user chose to trust, as lowercase
  /// hex. Lets a service with a self-signed or private certificate be
  /// checked without turning certificate verification off.
  final String? pinnedCertificate;

  static HttpEndpointOptions fromJson(Map<String, Object?> j) =>
      HttpEndpointOptions(path: (j['path'] as String?) ?? '/', pinnedCertificate: j['pinnedCertificate'] as String?);

  Map<String, Object?> toJson() => {'path': path, 'pinnedCertificate': ?pinnedCertificate};

  HttpEndpointOptions copyWith({String? path, String? Function()? pinnedCertificate}) => HttpEndpointOptions(
    path: path ?? this.path,
    pinnedCertificate: pinnedCertificate != null ? pinnedCertificate() : this.pinnedCertificate,
  );
}

T _option<T extends Enum>(List<T> values, Object? v, T fallback) =>
    values.firstWhere((e) => e.name == v, orElse: () => fallback);

/// What the Enter key sends on a Telnet or serial line.
enum EnterKey {
  cr('CR'),
  lf('LF'),
  crlf('CR LF');

  const EnterKey(this.label);
  final String label;
}

/// Whether typed characters are shown locally as well as sent.
enum LocalEcho {
  /// As the other end negotiates (Telnet ECHO); off on a serial line.
  auto('Automatic'),
  on('On'),
  off('Off');

  const LocalEcho(this.label);
  final String label;
}

/// Settings of a Telnet endpoint. Telnet endpoints never store a password
/// and never log in by themselves.
class TelnetEndpointOptions {
  const TelnetEndpointOptions({
    this.encoding = 'utf-8',
    this.enterKey = EnterKey.crlf,
    this.localEcho = LocalEcho.auto,
    this.throughSsh = false,
  });

  /// The character sets a Telnet session can use.
  static const encodings = ['utf-8', 'iso-8859-1', 'us-ascii'];

  final String encoding;
  final EnterKey enterKey;
  final LocalEcho localEcho;

  /// Whether the user chose to reach the device through an SSH connection
  /// ([Endpoint.viaConnectionId]). Kept apart from that id so that, when
  /// the SSH connection is deleted and the id cleared, the line is refused
  /// rather than opened directly from this computer.
  final bool throughSsh;

  static TelnetEndpointOptions fromJson(Map<String, Object?> j) => TelnetEndpointOptions(
    encoding: encodings.contains(j['encoding']) ? j['encoding']! as String : 'utf-8',
    enterKey: _option(EnterKey.values, j['enterKey'], EnterKey.crlf),
    localEcho: _option(LocalEcho.values, j['localEcho'], LocalEcho.auto),
    throughSsh: j['throughSsh'] == true,
  );

  Map<String, Object?> toJson() => {
    'encoding': encoding,
    'enterKey': enterKey.name,
    'localEcho': localEcho.name,
    if (throughSsh) 'throughSsh': true,
  };
}

enum SerialParity { none, odd, even, mark, space }

enum SerialStopBits {
  one('1'),
  onePointFive('1.5'),
  two('2');

  const SerialStopBits(this.label);
  final String label;
}

enum SerialFlowControl {
  none('None'),
  xonXoff('XON/XOFF (software)'),
  rtsCts('RTS/CTS (hardware)');

  const SerialFlowControl(this.label);
  final String label;
}

/// Line settings of a serial endpoint. The port name (COM3, /dev/ttyUSB0)
/// is the endpoint's host.
class SerialEndpointOptions {
  const SerialEndpointOptions({
    this.baudRate = 9600,
    this.dataBits = 8,
    this.parity = SerialParity.none,
    this.stopBits = SerialStopBits.one,
    this.flowControl = SerialFlowControl.none,
    this.dtr = true,
    this.rts = true,
    this.enterKey = EnterKey.cr,
    this.localEcho = LocalEcho.off,
  });

  /// Rates offered in the editor; others between [minBaudRate] and
  /// [maxBaudRate] can be typed.
  static const commonBaudRates = [1200, 2400, 4800, 9600, 19200, 38400, 57600, 115200, 230400, 460800, 921600];
  static const minBaudRate = 50;
  static const maxBaudRate = 4000000;

  final int baudRate;

  /// 5 to 8.
  final int dataBits;
  final SerialParity parity;
  final SerialStopBits stopBits;
  final SerialFlowControl flowControl;

  /// Whether DTR and RTS are raised when the port opens.
  final bool dtr;
  final bool rts;
  final EnterKey enterKey;
  final LocalEcho localEcho;

  /// `9600 8N1`.
  String get summary => '$baudRate $dataBits${parity.name[0].toUpperCase()}${stopBits.label}';

  static SerialEndpointOptions fromJson(Map<String, Object?> j) => SerialEndpointOptions(
    baudRate: ((j['baudRate'] as num?)?.toInt() ?? 9600).clamp(minBaudRate, maxBaudRate),
    dataBits: ((j['dataBits'] as num?)?.toInt() ?? 8).clamp(5, 8),
    parity: _option(SerialParity.values, j['parity'], SerialParity.none),
    stopBits: _option(SerialStopBits.values, j['stopBits'], SerialStopBits.one),
    flowControl: _option(SerialFlowControl.values, j['flowControl'], SerialFlowControl.none),
    dtr: (j['dtr'] as bool?) ?? true,
    rts: (j['rts'] as bool?) ?? true,
    enterKey: _option(EnterKey.values, j['enterKey'], EnterKey.cr),
    localEcho: _option(LocalEcho.values, j['localEcho'], LocalEcho.off),
  );

  Map<String, Object?> toJson() => {
    'baudRate': baudRate,
    'dataBits': dataBits,
    'parity': parity.name,
    'stopBits': stopBits.name,
    'flowControl': flowControl.name,
    'dtr': dtr,
    'rts': rts,
    'enterKey': enterKey.name,
    'localEcho': localEcho.name,
  };
}

/// An HTTP or HTTPS address as typed by the user, split into the parts an
/// [Endpoint] stores.
class HttpAddress {
  const HttpAddress({required this.protocol, required this.host, this.port, this.path = '/'});

  final String protocol;
  final String host;
  final int? port;
  final String path;

  /// Query parameters that usually carry a secret.
  static final _secretParameter = RegExp(
    r'(pass|pwd|secret|token|auth|signature|credential|session|api[_-]?key|private)',
    caseSensitive: false,
  );
  static const _secretParameterNames = {'key', 'sig', 'code', 'jwt', 'sid'};

  /// Parses [input]. An address without a scheme is taken as HTTPS.
  ///
  /// Throws an [AppException] of kind validation that says what to fix.
  /// Addresses that carry a user name, password or token are refused:
  /// endpoints are stored unencrypted, so secrets must not be part of them.
  static HttpAddress parse(String input) {
    var text = input.trim();
    if (text.isEmpty) {
      throw AppException(FailureKind.validation, 'Enter an address, for example https://grafana.example.com:3000.');
    }
    if (!text.contains('://')) text = 'https://$text';
    final uri = Uri.tryParse(text);
    if (uri == null || !uri.hasAuthority) {
      throw AppException(FailureKind.validation, '"${input.trim()}" is not a valid address.');
    }
    final scheme = uri.scheme.toLowerCase();
    if (scheme != 'http' && scheme != 'https') {
      throw AppException(FailureKind.validation, 'Only http:// and https:// addresses can be saved here.');
    }
    if (uri.userInfo.isNotEmpty) {
      throw AppException(
        FailureKind.validation,
        'Remove the user name and password from the address.',
        hint: 'Endpoint addresses are stored unencrypted, so they must not contain passwords.',
      );
    }
    if (uri.hasFragment) {
      throw AppException(FailureKind.validation, 'Remove the part after "#": it is never sent to the server.');
    }
    final hostError = Validators.host(uri.host);
    if (hostError != null) throw AppException(FailureKind.validation, hostError);
    if (uri.hasPort) {
      final portError = Validators.port(uri.port);
      if (portError != null) throw AppException(FailureKind.validation, portError);
    }
    for (final name in uri.queryParametersAll.keys) {
      if (_secretParameter.hasMatch(name) || _secretParameterNames.contains(name.toLowerCase())) {
        throw AppException(
          FailureKind.validation,
          'The address contains a "$name" parameter, which usually holds a secret.',
          hint: 'Endpoint addresses are stored unencrypted. Remove the parameter, or use an address without it.',
        );
      }
    }
    if (redact(uri.toString()) != uri.toString()) {
      throw AppException(
        FailureKind.validation,
        'The address seems to contain a token or password.',
        hint: 'Endpoint addresses are stored unencrypted. Remove the secret from the address.',
      );
    }
    final defaultPort = scheme == 'https' ? 443 : 80;
    return HttpAddress(
      protocol: scheme,
      host: uri.host,
      port: uri.hasPort && uri.port != defaultPort ? uri.port : null,
      path: '${uri.path.isEmpty ? '/' : uri.path}${uri.hasQuery ? '?${uri.query}' : ''}',
    );
  }
}
