import '../entities/entities.dart';

/// Repository contracts. The data layer implements them with Drift; tests
/// can use the same implementations against an in-memory database.

abstract interface class ConnectionRepository {
  Stream<List<ConnectionProfile>> watchAll();
  Future<List<ConnectionProfile>> getAll();
  Future<ConnectionProfile?> getById(String id);
  Future<void> upsert(ConnectionProfile profile);
  Future<void> delete(String id);
  Future<void> setFavorite(String id, bool favorite);
  Future<void> recordConnected(String id, DateTime at);
}

abstract interface class GroupRepository {
  Stream<List<ConnectionGroup>> watchAll();
  Future<List<ConnectionGroup>> getAll();
  Future<void> upsert(ConnectionGroup group);

  /// Deletes a group. Child groups and connections move to its parent.
  Future<void> delete(String id);
}

abstract interface class CredentialRepository {
  Stream<List<CredentialMetadata>> watchAll();
  Future<List<CredentialMetadata>> getAll();
  Future<CredentialMetadata?> getById(String id);
  Future<void> upsert(CredentialMetadata credential);
  Future<void> delete(String id);
  Future<void> markUsed(String id, DateTime at);
}

abstract interface class SshKeyRepository {
  Stream<List<SshKeyMetadata>> watchAll();
  Future<List<SshKeyMetadata>> getAll();
  Future<SshKeyMetadata?> getById(String id);
  Future<void> upsert(SshKeyMetadata key);
  Future<void> delete(String id);
  Future<void> markUsed(String id, DateTime at);
}

abstract interface class KnownHostRepository {
  Stream<List<KnownHost>> watchAll();
  Future<List<KnownHost>> getAll();
  Future<void> add(KnownHost host);
  Future<void> addAll(List<KnownHost> hosts);
  Future<void> delete(String id);
  Future<void> touch(String id, DateTime at);
}

abstract interface class SessionHistoryRepository {
  Future<void> add(SessionHistoryEntry entry);
  Future<void> finish(String id, DateTime endedAt);
  Stream<List<SessionHistoryEntry>> watchRecent({int limit = 50});
  Future<List<SessionHistoryEntry>> forConnection(String connectionId, {int limit = 50});

  /// Deletes sessions that started before [cutoff]; returns how many.
  Future<int> deleteBefore(DateTime cutoff);
  Future<void> clear();
}

abstract interface class PortForwardRepository {
  Stream<List<PortForwardRule>> watchAll();
  Future<List<PortForwardRule>> getAll();
  Future<void> upsert(PortForwardRule rule);
  Future<void> delete(String id);
}

abstract interface class SnippetRepository {
  Stream<List<CommandSnippet>> watchAll();
  Future<List<CommandSnippet>> getAll();
  Future<void> upsert(CommandSnippet snippet);
  Future<void> delete(String id);
  Future<void> incrementUse(String id);
}

abstract interface class TerminalProfileRepository {
  Stream<List<TerminalProfile>> watchAll();
  Future<List<TerminalProfile>> getAll();
  Future<void> upsert(TerminalProfile profile);
  Future<void> delete(String id);
}

abstract interface class EndpointRepository {
  Stream<List<Endpoint>> watchAll();
  Future<List<Endpoint>> getAll();
  Future<Endpoint?> getById(String id);
  Future<void> upsert(Endpoint endpoint);
  Future<void> delete(String id);
  Future<void> markUsed(String id, DateTime at);
}

/// Saved SFTP servers, kept apart from SSH connections.
abstract interface class SftpProfileRepository {
  Stream<List<SftpProfile>> watchAll();
  Future<List<SftpProfile>> getAll();
  Future<SftpProfile?> getById(String id);
  Future<void> upsert(SftpProfile profile);
  Future<void> delete(String id);
  Future<void> setFavorite(String id, bool favorite);
  Future<void> recordConnected(String id, DateTime at);
}

/// Saved SOCKS5 and HTTP CONNECT proxies.
abstract interface class NetworkProxyRepository {
  Stream<List<NetworkProxy>> watchAll();
  Future<List<NetworkProxy>> getAll();
  Future<NetworkProxy?> getById(String id);
  Future<void> upsert(NetworkProxy proxy);

  /// Deletes a proxy that nothing uses. A proxy still named by a
  /// connection, SFTP server or group is refused (the database restricts
  /// it), so nothing ever goes direct because its proxy disappeared: use
  /// [deleteReassigning] after asking.
  Future<void> delete(String id);

  /// Deletes the proxy [id] after moving every record that names it to
  /// [replacementId], in one transaction. A null [replacementId] makes them
  /// connect directly: only after the user chose that explicitly.
  Future<void> deleteReassigning(String id, {required String? replacementId});

  /// The records that name the proxy.
  Future<ProxyUsage> usage(String id);
}

/// The settings groups give their connections, one record per group.
abstract interface class GroupSettingsRepository {
  Stream<List<GroupDefaults>> watchAll();
  Future<List<GroupDefaults>> getAll();
  Future<GroupDefaults?> get(String groupId);

  /// Saves a group's settings; settings that set nothing remove the record.
  Future<void> save(GroupDefaults defaults);
  Future<void> delete(String groupId);
}

/// Encrypted command history as stored. Encryption, the key and retention
/// rules live in the command history repository above this.
abstract interface class CommandHistoryStore {
  /// Stores a command for a server, or, if one with the same [digest] is
  /// stored, counts one more use and replaces its sealed text.
  Future<void> record(String connectionId, String digest, List<int> sealed, DateTime at);

  /// A server's commands, most recently used first.
  Future<List<SealedCommand>> recent(String connectionId, {int limit = 1000});

  /// How many commands are stored, for one server or for all.
  Future<int> count({String? connectionId});

  /// How many commands each connection holds, for connections with any.
  Future<Map<String, int>> countsByConnection();

  /// Keeps a server's [keep] most recently used commands and deletes the
  /// rest; returns how many went.
  Future<int> trimTo(String connectionId, int keep);

  /// Deletes commands last used before [cutoff]; returns how many.
  Future<int> deleteBefore(DateTime cutoff);
  Future<int> deleteForConnection(String connectionId);
  Future<int> deleteAll();
}

abstract interface class SettingsRepository {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> remove(String key);
}

abstract interface class ActivityRepository {
  /// Stores an event and returns its id.
  Future<int> add(ActivityEvent event);
  Stream<List<ActivityEvent>> watch(ActivityFilter filter);
  Future<List<ActivityEvent>> query(ActivityFilter filter);
  Future<int> count();

  /// Removes events older than [cutoff]; returns how many.
  Future<int> deleteBefore(DateTime cutoff);
  Future<void> clear();
}

/// Jobs saved by versions that had the job engine (0.2.0 to 0.3.0); only
/// retention prunes them now.
abstract interface class JobRepository {
  /// Removes finished jobs (and their logs) that ended before [cutoff].
  Future<int> deleteFinishedBefore(DateTime cutoff);
}

abstract interface class MetricRepository {
  Future<void> add(MetricSample sample);

  /// Samples of one server between [from] and [to], oldest first.
  Future<List<MetricSample>> range(String connectionId, DateTime from, DateTime to);
  Future<int> deleteBefore(DateTime cutoff);
}
