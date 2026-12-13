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

  /// An SSH connection to reach the endpoint through. Not used yet.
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

  /// The full address of an HTTP or HTTPS endpoint.
  Uri get uri {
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
