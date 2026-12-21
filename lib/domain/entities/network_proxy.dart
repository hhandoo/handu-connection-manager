import 'package:collection/collection.dart';

/// The kind of proxy a [NetworkProxy] is.
enum ProxyType {
  socks5('SOCKS5', 1080),
  http('HTTP CONNECT', 8080);

  const ProxyType(this.label, this.defaultPort);
  final String label;
  final int defaultPort;

  /// Unknown values read as SOCKS5, the type that never sends a password in
  /// clear text.
  static ProxyType parse(String? v) => values.firstWhereOrNull((e) => e.name == v) ?? ProxyType.socks5;
}

/// A saved SOCKS5 or HTTP CONNECT proxy that SSH and SFTP connections can
/// reach their server (or first jump host) through.
///
/// Contains no secrets: the password, when the proxy needs one, is an
/// ordinary saved password behind [credentialId].
class NetworkProxy {
  const NetworkProxy({
    required this.id,
    required this.name,
    this.type = ProxyType.socks5,
    required this.host,
    required this.port,
    this.username = '',
    this.credentialId,
    this.remoteDns = true,
    required this.createdAt,
    required this.updatedAt,
  });

  final String id;
  final String name;
  final ProxyType type;
  final String host;
  final int port;

  /// Empty when the proxy needs no login.
  final String username;

  /// A saved password for the proxy login.
  final String? credentialId;

  /// SOCKS5: let the proxy look up the server's name, so this computer's
  /// DNS never sees it. HTTP CONNECT always sends the name.
  final bool remoteDns;
  final DateTime createdAt;
  final DateTime updatedAt;

  /// `socks5://host:port`, for headers and lists. Never carries a login.
  String get address {
    final h = host.contains(':') ? '[$host]' : host;
    return '${type == ProxyType.socks5 ? 'socks5' : 'http'}://$h:$port';
  }

  NetworkProxy copyWith({
    String? name,
    ProxyType? type,
    String? host,
    int? port,
    String? username,
    String? Function()? credentialId,
    bool? remoteDns,
    DateTime? updatedAt,
  }) => NetworkProxy(
    id: id,
    name: name ?? this.name,
    type: type ?? this.type,
    host: host ?? this.host,
    port: port ?? this.port,
    username: username ?? this.username,
    credentialId: credentialId != null ? credentialId() : this.credentialId,
    remoteDns: remoteDns ?? this.remoteDns,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  Map<String, Object?> toJson() => {
    'id': id,
    'name': name,
    'type': type.name,
    'host': host,
    'port': port,
    'username': username,
    'credentialId': credentialId,
    'remoteDns': remoteDns,
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
  };

  static NetworkProxy fromJson(Map<String, Object?> j) {
    DateTime date(String k) => DateTime.tryParse((j[k] as String?) ?? '')?.toLocal() ?? DateTime.now();
    final type = ProxyType.parse(j['type'] as String?);
    return NetworkProxy(
      id: j['id']! as String,
      name: (j['name'] as String?) ?? 'Proxy',
      type: type,
      host: (j['host'] as String?) ?? '',
      port: ((j['port'] as num?)?.toInt() ?? type.defaultPort).clamp(1, 65535),
      username: (j['username'] as String?) ?? '',
      credentialId: j['credentialId'] as String?,
      remoteDns: (j['remoteDns'] as bool?) ?? true,
      createdAt: date('createdAt'),
      updatedAt: date('updatedAt'),
    );
  }
}

/// The saved records that use a proxy, listed before it is deleted.
class ProxyUsage {
  const ProxyUsage({this.connections = const [], this.sftpServers = const [], this.groups = const []});

  /// Names of SSH connections that use the proxy.
  final List<String> connections;

  /// Names of SFTP servers that use the proxy.
  final List<String> sftpServers;

  /// Names of groups whose settings name the proxy.
  final List<String> groups;

  int get total => connections.length + sftpServers.length + groups.length;
  bool get isEmpty => total == 0;
}
