import 'dart:convert';

import '../../core/errors/app_exception.dart';
import '../../core/security/validators.dart';
import 'cloud_models.dart';

/// Reads what aws, doctl and az print, treating all of it as untrusted.
///
/// - Only printable text is kept: control characters (terminal escapes
///   included) and bidirectional overrides are removed, and every field
///   has a length limit.
/// - Addresses must be valid host names or IP addresses (no leading `-`,
///   no spaces, no shell characters); anything else is dropped.
/// - Entries of the wrong shape are skipped, never guessed at.
/// - At most [maxServers] servers are kept.
///
/// Pure functions, run on another isolate by the service.
abstract final class CloudParsers {
  static const maxServers = 5000;
  static const maxNameLength = 128;
  static const maxTagLength = 64;
  static const maxTags = 16;

  // C0 and C1 controls, DEL, zero-width and bidirectional formatting.
  static final _unsafe = RegExp('[\u0000-\u001F\u007F-\u009F\u200B-\u200F\u202A-\u202E\u2066-\u2069\uFEFF]');
  static final _escape = RegExp('\u001B(\\[[0-?]*[ -/]*[@-~]|\\][^\u0007\u001B]*(\u0007|\u001B\\\\)?)');
  static final _id = RegExp(r'^[A-Za-z0-9][A-Za-z0-9._:/-]{0,255}$');

  /// [value] as one line of printable text of at most [max] characters, or
  /// null when it is not a string or nothing printable is left.
  static String? text(Object? value, {int max = maxNameLength}) {
    if (value is! String) return null;
    // Escape sequences go whole, so their printable tails do not remain.
    var v = value.replaceAll(_escape, '').replaceAll(_unsafe, ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
    if (v.isEmpty) return null;
    if (v.length > max) v = v.substring(0, max);
    return v;
  }

  /// [value] if it is an address the app can save: a host name or an IP
  /// address that passes [Validators.sshHost]. Anything else is null.
  static String? address(Object? value) {
    if (value is! String) return null;
    final v = value.trim();
    if (v.isEmpty || v.length > 253 || v.startsWith('-') || v != value) return null;
    return Validators.sshHost(v) == null ? v : null;
  }

  static String? _identifier(Object? value, {bool allowNumber = false}) {
    if (allowNumber && value is int && value >= 0) return '$value';
    if (value is! String) return null;
    return _id.hasMatch(value) ? value : null;
  }

  static Object? _decode(String json) {
    try {
      return jsonDecode(json);
    } on FormatException catch (e) {
      throw AppException(FailureKind.validation, 'The tool printed something that is not JSON.', cause: e);
    }
  }

  static Map<String, Object?>? _map(Object? v) => v is Map<String, Object?> ? v : null;
  static List<Object?> _list(Object? v) => v is List<Object?> ? v : const [];

  // ------------------------------------------------------------- identity

  /// Who the tool is signed in as, from its JSON answer.
  static CloudAccount account(CloudProvider provider, String json) {
    final m = _map(_decode(json));
    if (m == null) {
      throw AppException(FailureKind.validation, 'The tool\'s answer about the account was not understood.');
    }
    String? t(Object? v) => text(v, max: 256);
    final rows = <(String, String)>[
      ...switch (provider) {
        CloudProvider.aws => [
          if (t(m['Arn']) case final v?) ('Identity', v),
          if (t(m['Account']) case final v?) ('Account', v),
          if (t(m['UserId']) case final v?) ('User id', v),
        ],
        CloudProvider.digitalOcean => [
          if (t(m['email']) case final v?) ('Email', v),
          if (t(m['uuid']) case final v?) ('Account', v),
          if (t(m['status']) case final v?) ('Status', v),
        ],
        CloudProvider.azure => [
          if (t(_map(m['user'])?['name']) case final v?) ('Signed in as', v),
          if (t(m['name']) case final v?) ('Subscription', v),
          if (t(m['id']) case final v?) ('Subscription id', v),
          if (t(m['tenantId']) case final v?) ('Tenant', v),
        ],
      },
    ];
    if (rows.isEmpty) {
      throw AppException(FailureKind.validation, 'The tool did not say which account it is signed in to.');
    }
    return CloudAccount(provider: provider, rows: rows);
  }

  // -------------------------------------------------------------- servers

  /// The servers in a listing.
  static CloudListing servers(CloudProvider provider, String json) {
    final decoded = _decode(json);
    final raw = switch (provider) {
      CloudProvider.aws => [for (final r in _list(_map(decoded)?['Reservations'])) ..._list(_map(r)?['Instances'])],
      CloudProvider.digitalOcean || CloudProvider.azure => _list(decoded),
    };
    if (decoded is! List && provider != CloudProvider.aws) {
      throw AppException(FailureKind.validation, 'The tool\'s list of servers was not understood.');
    }
    if (provider == CloudProvider.aws && _map(decoded)?['Reservations'] is! List) {
      throw AppException(FailureKind.validation, 'The tool\'s list of servers was not understood.');
    }
    final out = <CloudServer>[];
    final seen = <String>{};
    var skipped = 0;
    for (final entry in raw) {
      final m = _map(entry);
      final server = m == null
          ? null
          : switch (provider) {
              CloudProvider.aws => _aws(m),
              CloudProvider.digitalOcean => _droplet(m),
              CloudProvider.azure => _azure(m),
            };
      if (server == null || !seen.add(server.id)) {
        skipped++;
        continue;
      }
      if (out.length >= maxServers) return CloudListing(out, skipped: skipped, truncated: true);
      out.add(server);
    }
    return CloudListing(out, skipped: skipped);
  }

  static List<String> _tags(Iterable<String?> values) => [for (final v in values.whereType<String>().take(maxTags)) v];

  static CloudServer? _aws(Map<String, Object?> m) {
    final id = _identifier(m['InstanceId']);
    if (id == null) return null;
    final tags = <String, String>{};
    for (final t in _list(m['Tags'])) {
      final tm = _map(t);
      final k = text(tm?['Key'], max: maxTagLength);
      final v = text(tm?['Value'], max: maxNameLength);
      if (k != null && v != null) tags[k] = v;
    }
    final name = tags['Name'] ?? id;
    return CloudServer(
      provider: CloudProvider.aws,
      id: id,
      name: name,
      region: text(_map(m['Placement'])?['AvailabilityZone'], max: 64) ?? '',
      state: text(_map(m['State'])?['Name'], max: 32) ?? '',
      publicIp: address(m['PublicIpAddress']),
      privateIp: address(m['PrivateIpAddress']),
      publicDns: address(m['PublicDnsName']),
      privateDns: address(m['PrivateDnsName']),
      tags: _tags([
        for (final e in tags.entries)
          if (e.key != 'Name') text('${e.key}=${e.value}', max: maxTagLength),
      ]),
    );
  }

  static CloudServer? _droplet(Map<String, Object?> m) {
    final id = _identifier(m['id'], allowNumber: true);
    if (id == null) return null;
    String? public4, private4, public6;
    final networks = _map(m['networks']);
    for (final n in _list(networks?['v4'])) {
      final nm = _map(n);
      final type = nm?['type'];
      final ip = address(nm?['ip_address']);
      if (ip == null) continue;
      if (type == 'public') public4 ??= ip;
      if (type == 'private') private4 ??= ip;
    }
    for (final n in _list(networks?['v6'])) {
      final nm = _map(n);
      if (nm?['type'] == 'public') public6 ??= address(nm?['ip_address']);
    }
    return CloudServer(
      provider: CloudProvider.digitalOcean,
      id: id,
      name: text(m['name']) ?? id,
      region: text(_map(m['region'])?['slug'], max: 64) ?? '',
      state: text(m['status'], max: 32) ?? '',
      publicIp: public4 ?? public6,
      privateIp: private4,
      defaultUser: 'root',
      tags: _tags([for (final t in _list(m['tags'])) text(t, max: maxTagLength)]),
    );
  }

  static CloudServer? _azure(Map<String, Object?> m) {
    // A resource id: /subscriptions/…/resourceGroups/rg/providers/…/virtualMachines/name.
    // The subscription id in it is never kept: the saved id names it by a
    // pseudonym only.
    final rawId = m['id'];
    if (rawId is! String || rawId.length > 512 || !RegExp(r'^/[A-Za-z0-9._/()-]+$').hasMatch(rawId)) return null;
    final parts = rawId.split('/').where((p) => p.isNotEmpty).toList();
    String? after(String key) {
      final i = parts.indexWhere((p) => p.toLowerCase() == key);
      return i >= 0 && i + 1 < parts.length ? parts[i + 1] : null;
    }

    final subscription = after('subscriptions');
    final group = after('resourcegroups');
    final vmName = parts.isEmpty ? null : parts.last;
    if (subscription == null || group == null || vmName == null) return null;
    final shown = '$group/$vmName';
    String? first(Object? v) => v is String ? address(v.split(',').first.trim()) : null;
    final user = text(_map(m['osProfile'])?['adminUsername'], max: 64);
    final tagMap = _map(m['tags']);
    return CloudServer(
      provider: CloudProvider.azure,
      id: '${CloudPseudonym.of(subscription)}/${shown.toLowerCase()}',
      shownId: shown,
      name: text(m['name']) ?? vmName,
      region: text(m['location'], max: 64) ?? '',
      state: text(m['powerState'], max: 32) ?? '',
      publicIp: first(m['publicIps']),
      privateIp: first(m['privateIps']),
      publicDns: first(m['fqdns']),
      defaultUser: user != null && RegExp(r'^[A-Za-z0-9._][A-Za-z0-9._-]{0,63}$').hasMatch(user) ? user : null,
      tags: _tags([
        if (tagMap != null)
          for (final e in tagMap.entries) text('${e.key}=${e.value is String ? e.value : ''}', max: maxTagLength),
      ]),
    );
  }

  /// The first lines of what a tool printed on failure, cleaned, for an
  /// error message.
  static String errorSummary(String stderr) {
    final lines = [for (final line in stderr.split('\n')) ?text(line, max: 300)];
    final joined = lines.take(3).join(' ');
    return joined.length > 400 ? '${joined.substring(0, 400)}…' : joined;
  }
}
