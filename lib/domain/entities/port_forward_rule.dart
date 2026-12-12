import 'package:collection/collection.dart';

enum ForwardType {
  local('Local', 'L'),
  remote('Remote', 'R'),
  dynamic('Dynamic (SOCKS5)', 'D');

  const ForwardType(this.label, this.flag);
  final String label;
  final String flag;

  static ForwardType parse(String? v) => ForwardType.values.firstWhereOrNull((e) => e.name == v) ?? ForwardType.local;
}

/// A saved port forwarding rule attached to a connection profile.
///
/// * local:   listen on [bindHost]:[bindPort] here, connect to
///            [targetHost]:[targetPort] from the server.
/// * remote:  ask the server to listen on [bindHost]:[bindPort], connect to
///            [targetHost]:[targetPort] from this machine.
/// * dynamic: SOCKS5 proxy on [bindHost]:[bindPort] here.
class PortForwardRule {
  const PortForwardRule({
    required this.id,
    required this.connectionId,
    this.name = '',
    required this.type,
    this.bindHost = '127.0.0.1',
    required this.bindPort,
    this.targetHost = '',
    this.targetPort = 0,
    this.autoStart = false,
    required this.createdAt,
  });

  final String id;
  final String connectionId;
  final String name;
  final ForwardType type;
  final String bindHost;
  final int bindPort;
  final String targetHost;
  final int targetPort;
  final bool autoStart;
  final DateTime createdAt;

  String get summary => switch (type) {
    ForwardType.local => '$bindHost:$bindPort → $targetHost:$targetPort',
    ForwardType.remote => 'remote $bindHost:$bindPort → $targetHost:$targetPort',
    ForwardType.dynamic => 'SOCKS5 $bindHost:$bindPort',
  };

  String get displayName => name.isEmpty ? summary : name;

  PortForwardRule copyWith({
    String? connectionId,
    String? name,
    ForwardType? type,
    String? bindHost,
    int? bindPort,
    String? targetHost,
    int? targetPort,
    bool? autoStart,
  }) => PortForwardRule(
    id: id,
    connectionId: connectionId ?? this.connectionId,
    name: name ?? this.name,
    type: type ?? this.type,
    bindHost: bindHost ?? this.bindHost,
    bindPort: bindPort ?? this.bindPort,
    targetHost: targetHost ?? this.targetHost,
    targetPort: targetPort ?? this.targetPort,
    autoStart: autoStart ?? this.autoStart,
    createdAt: createdAt,
  );

  /// Returns a list of validation problems; empty when the rule is usable.
  List<String> validate() {
    final problems = <String>[];
    bool validPort(int p) => p > 0 && p < 65536;
    if (bindHost.trim().isEmpty) problems.add('Bind address is required.');
    if (!(validPort(bindPort) || (type == ForwardType.remote && bindPort == 0))) {
      problems.add('Listen port must be between 1 and 65535.');
    }
    if (type != ForwardType.dynamic) {
      if (targetHost.trim().isEmpty) problems.add('Destination host is required.');
      if (!validPort(targetPort)) problems.add('Destination port must be between 1 and 65535.');
    }
    return problems;
  }

  Map<String, Object?> toJson() => {
    'id': id,
    'connectionId': connectionId,
    'name': name,
    'type': type.name,
    'bindHost': bindHost,
    'bindPort': bindPort,
    'targetHost': targetHost,
    'targetPort': targetPort,
    'autoStart': autoStart,
    'createdAt': createdAt.toUtc().toIso8601String(),
  };

  static PortForwardRule fromJson(Map<String, Object?> j) => PortForwardRule(
    id: j['id']! as String,
    connectionId: j['connectionId']! as String,
    name: (j['name'] as String?) ?? '',
    type: ForwardType.parse(j['type'] as String?),
    bindHost: (j['bindHost'] as String?) ?? '127.0.0.1',
    bindPort: (j['bindPort'] as num).toInt(),
    targetHost: (j['targetHost'] as String?) ?? '',
    targetPort: (j['targetPort'] as num?)?.toInt() ?? 0,
    autoStart: (j['autoStart'] as bool?) ?? false,
    createdAt: DateTime.tryParse((j['createdAt'] as String?) ?? '') ?? DateTime.now(),
  );
}
