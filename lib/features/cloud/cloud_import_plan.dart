import '../../domain/entities/entities.dart';
import 'cloud_models.dart';

/// Metadata keys saved on imported connections. Provenance only: no
/// account id, ARN or key is ever saved. An Azure subscription is named by
/// [CloudPseudonym] only.
abstract final class CloudMetadata {
  static const provider = 'cloud.provider';
  static const id = 'cloud.id';
  static const region = 'cloud.region';

  /// The profile, context or subscription and the region the server was
  /// listed with (`profile@region`; either may be empty). Only servers from
  /// the same listing are reported as missing from it. A subscription
  /// typed for Azure is saved as its pseudonym.
  static const source = 'cloud.source';

  static String sourceOf(CloudProvider provider, String scope, String region) {
    final s = scope.trim();
    final shown = provider == CloudProvider.azure && s.isNotEmpty ? CloudPseudonym.of(s) : scope;
    return '$shown@$region';
  }

  static bool isCloudKey(String key) => key.startsWith('cloud.');

  static CloudProvider? providerOf(ConnectionProfile c) => CloudProvider.byId(c.metadata[provider]);
}

/// How a listed server relates to the saved connections.
enum CloudRowStatus {
  /// Not imported yet.
  newServer('New'),

  /// Imported, with the same address.
  alreadyImported('Already imported'),

  /// Imported, but the cloud now reports another address.
  addressChanged('Address changed'),

  /// Imported earlier and no longer in the listing. Never deleted.
  notInCloud('Not in cloud'),

  /// Listed without any address the app can use.
  noAddress('No usable address');

  const CloudRowStatus(this.label);
  final String label;
}

/// One row of the preview.
class CloudPlanRow {
  const CloudPlanRow({required this.status, this.server, this.existing, this.address});
  final CloudRowStatus status;

  /// Null for [CloudRowStatus.notInCloud].
  final CloudServer? server;

  /// The saved connection, when there is one.
  final ConnectionProfile? existing;

  /// The address that would be saved.
  final String? address;

  String get name => server?.name ?? existing?.name ?? '';

  /// Whether ticking this row does something: create a connection, or update
  /// an address.
  bool get actionable => status == CloudRowStatus.newServer || status == CloudRowStatus.addressChanged;
}

/// Compares a listing with the saved connections.
abstract final class CloudImportPlanner {
  static List<CloudPlanRow> plan(
    CloudProvider provider,
    List<CloudServer> servers,
    List<ConnectionProfile> saved, {
    required AddressChoice addressChoice,
    required String source,
  }) {
    final byCloudId = <String, ConnectionProfile>{
      for (final c in saved)
        if (c.metadata[CloudMetadata.provider] == provider.id && c.metadata[CloudMetadata.id] != null)
          c.metadata[CloudMetadata.id]!: c,
    };
    final listed = <String>{};
    final rows = <CloudPlanRow>[];
    for (final s in servers) {
      listed.add(s.id);
      final existing = byCloudId[s.id];
      final address = s.addressFor(addressChoice);
      if (existing == null) {
        rows.add(
          CloudPlanRow(
            status: address == null ? CloudRowStatus.noAddress : CloudRowStatus.newServer,
            server: s,
            address: address,
          ),
        );
        continue;
      }
      // An address the cloud no longer reports at all is kept as it is.
      final known = {s.publicIp, s.privateIp, s.publicDns, s.privateDns}.whereType<String>().toSet();
      final same = address == null || existing.host == address || known.contains(existing.host);
      rows.add(
        CloudPlanRow(
          status: same ? CloudRowStatus.alreadyImported : CloudRowStatus.addressChanged,
          server: s,
          existing: existing,
          address: same ? existing.host : address,
        ),
      );
    }
    for (final e in byCloudId.entries) {
      if (!listed.contains(e.key) && e.value.metadata[CloudMetadata.source] == source) {
        rows.add(CloudPlanRow(status: CloudRowStatus.notInCloud, existing: e.value, address: e.value.host));
      }
    }
    return rows;
  }
}
